///|
/// `natsort` CLI 的纯逻辑：参数解析、输入读取、命令执行、输出格式化与退出码判定。
///
/// `run_cli` 不调用 `@sys.exit`、不直接打印：它通过 `out` / `err` 回调输出，
/// 返回退出码，这样所有退出码与文本都能在包内测试里直接断言。
///
/// 退出码：0 成功（`check` 表示已排序）/ 1 数据错误（`check` 表示未排序）/
/// 2 用法错误。未知选项、重复选项、位置参数、选项与值的组合错误一律判用法错误。

///|
pub enum CliError {
  /// 用法错误（退出码 2）
  Usage(String)
  /// 数据错误（退出码 1）
  Data(String)
}

///|
pub struct Args {
  map : Map[String, String]
  valued : Map[String, Bool]
  order : Array[String]
  positional : Array[String]
  item_values : Array[String]
}

///|
pub struct Outcome {
  lines : Array[String]
  code : Int32
}

///|
/// 不带值的布尔开关。
pub fn is_flag_key(key : String) -> Bool {
  key == "ignore-case" ||
  key == "decimal" ||
  key == "path" ||
  key == "reverse" ||
  key == "nul"
}

///|
/// 解析子命令之后的参数：`--key value`、`--key=value`、布尔开关 `--flag`。
/// 值以 `--` 开头的下一个 token 不会被吞掉，而是记作「缺少值」。
/// `--item` 可以重复出现：每次出现把值原样追加到 `item_values`；只要有一次
/// 缺少值，`valued["item"]` 就保持 `false`（不会被后续出现掩盖）。
pub fn parse_args(tokens : Array[String]) -> Args {
  let map : Map[String, String] = Map([])
  let valued : Map[String, Bool] = Map([])
  let order : Array[String] = []
  let positional : Array[String] = []
  let item_values : Array[String] = []
  let mut i = 0
  while i < tokens.length() {
    let t = tokens[i]
    if t.has_prefix("--") && t.length() > 2 {
      let body = t.clamped_view(start=2, end=t.length()).to_owned()
      match body.find("=") {
        Some(eq) => {
          let k = body.clamped_view(start=0, end=eq).to_owned()
          let v = body.clamped_view(start=eq + 1, end=body.length()).to_owned()
          let prev_missing = match valued.get(k) {
            Some(false) => k == "item"
            _ => false
          }
          map[k] = v
          valued[k] = !prev_missing
          order.push(k)
          if k == "item" {
            item_values.push(v)
          }
        }
        None =>
          if is_flag_key(body) {
            map[body] = ""
            valued[body] = false
            order.push(body)
          } else if body == "item" {
            order.push("item")
            let prev_missing = match valued.get("item") {
              Some(false) => true
              _ => false
            }
            if i + 1 < tokens.length() && !tokens[i + 1].has_prefix("--") {
              let v = tokens[i + 1]
              item_values.push(v)
              map["item"] = v
              valued["item"] = !prev_missing
              i = i + 1
            } else {
              map["item"] = ""
              valued["item"] = false
            }
          } else if i + 1 < tokens.length() && !tokens[i + 1].has_prefix("--") {
            map[body] = tokens[i + 1]
            valued[body] = true
            order.push(body)
            i = i + 1
          } else {
            map[body] = ""
            valued[body] = false
            order.push(body)
          }
      }
    } else {
      positional.push(t)
    }
    i = i + 1
  }
  Args::{ map, valued, order, positional, item_values, }
}

///|
pub fn normalize_command(cmd : String) -> String {
  match cmd {
    "help" | "--help" | "-h" => "help"
    _ => cmd
  }
}

///|
/// 每个子命令接受的选项白名单；未知命令返回空数组。
pub fn accepted_keys(cmd : String) -> Array[String] {
  match cmd {
    "compare" =>
      [
        "items", "item", "file", "ignore-case", "decimal", "path", "leading-zeros",
        "nul",
      ]
    "sort" | "unique" | "check" =>
      [
        "items", "item", "file", "ignore-case", "decimal", "path", "leading-zeros",
        "reverse", "nul",
      ]
    "key" => ["items", "item", "file", "decimal", "nul"]
    _ => []
  }
}

///|
/// 重复选项检查：除 `--item`（唯一允许重复的选项）外，任何选项出现两次都报错。
fn duplicate_arg_error(args : Args) -> String {
  let counts : Map[String, Int32] = Map([])
  let mut i = 0
  while i < args.order.length() {
    let k = args.order[i]
    if k != "item" {
      let n = match counts.get(k) {
        None => 1
        Some(v) => v + 1
      }
      if n >= 2 {
        return "--\{k} was given more than once on the command line; specify it once"
      }
      counts[k] = n
    }
    i = i + 1
  }
  ""
}

///|
fn flag_value_error(args : Args) -> String {
  let mut i = 0
  while i < args.order.length() {
    let k = args.order[i]
    if is_flag_key(k) {
      match args.valued.get(k) {
        Some(true) => return "option --\{k} is a flag and does not take a value"
        _ => ()
      }
    }
    i = i + 1
  }
  ""
}

///|
fn unknown_arg_error(args : Args, cmd : String) -> String {
  let allowed = accepted_keys(cmd)
  let mut i = 0
  while i < args.order.length() {
    let k = args.order[i]
    if !allowed.contains(k) {
      return "unknown option '--\{k}' for \{cmd}; run 'natsort help' for the accepted options"
    }
    i = i + 1
  }
  if args.positional.length() > 0 {
    let tok = args.positional[0]
    return "unexpected positional argument '\{tok}'; every argument to \{cmd} must be a named --option"
  }
  ""
}

///|
fn first_arg_error(args : Args, cmd : String) -> String {
  let d = duplicate_arg_error(args)
  if d != "" {
    return d
  }
  let f = flag_value_error(args)
  if f != "" {
    return f
  }
  // 任一 `--item` 出现缺少值都优先报缺值，而不是让被吞掉的 `--x` 报未知选项。
  if has(args, "item") && !has_value(args, "item") {
    return "option --item requires a value"
  }
  unknown_arg_error(args, cmd)
}

///|
fn has(args : Args, key : String) -> Bool {
  args.map.contains(key)
}

///|
fn raw_value(args : Args, key : String) -> String {
  match args.map.get(key) {
    Some(v) => v
    None => ""
  }
}

///|
fn has_value(args : Args, key : String) -> Bool {
  match args.valued.get(key) {
    Some(true) => true
    _ => false
  }
}

///|
fn build_options(args : Args) -> Result[@lib.Options, CliError] {
  let mut leading_zeros = @lib.LeadingZeros::LongFirst
  if has(args, "leading-zeros") {
    if !has_value(args, "leading-zeros") {
      return Err(
        Usage(
          "option --leading-zeros requires a value (long-first, short-first or equal)",
        ),
      )
    }
    let v = raw_value(args, "leading-zeros")
    leading_zeros = match v {
      "long-first" => @lib.LeadingZeros::LongFirst
      "short-first" => @lib.LeadingZeros::ShortFirst
      "equal" => @lib.LeadingZeros::Equal
      _ =>
        return Err(
          Usage(
            "invalid value '\{v}' for --leading-zeros (expected long-first, short-first or equal)",
          ),
        )
    }
  }
  Ok(@lib.Options::{
    ignore_case: has(args, "ignore-case"),
    decimal: has(args, "decimal"),
    path: has(args, "path"),
    leading_zeros,
  })
}

///|
fn chars_slice(chars : Array[Char], start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  let mut i = start
  while i < end {
    sb.write_char(chars[i])
    i = i + 1
  }
  sb.to_string()
}

///|
/// 按逗号切分 `--items`，**保留空 token**（`--items ""` 是 1 个空字符串项）。
pub fn split_items(raw : String) -> Array[String] {
  let chars = raw.to_array()
  let n = chars.length()
  let out : Array[String] = []
  let mut start = 0
  let mut i = 0
  while i < n {
    if chars[i] == ',' {
      out.push(chars_slice(chars, start, i))
      start = i + 1
    }
    i = i + 1
  }
  out.push(chars_slice(chars, start, n))
  out
}

///|
/// 按行切分 `--file` 的文本：
/// - `\n` 分行，每行去掉一个行尾 `\r`（CRLF 与 LF 都接受）；
/// - 末尾的换行不产生额外空行；中间的空行是合法的空字符串项；
/// - 空文件 → 0 项；
/// - 开头的一个 UTF-8 BOM（U+FEFF）被忽略。
pub fn split_lines(text : String) -> Array[String] {
  let chars = text.to_array()
  let n = chars.length()
  let out : Array[String] = []
  let mut start = 0
  if n > 0 && chars[0].to_int() == 0xFEFF {
    start = 1
  }
  if start >= n {
    return out
  }
  let mut i = start
  while i < n {
    if chars[i] == '\n' {
      let mut end = i
      if end > start && chars[end - 1] == '\r' {
        end = end - 1
      }
      out.push(chars_slice(chars, start, end))
      start = i + 1
    }
    i = i + 1
  }
  if start < n {
    let mut end = n
    if end > start && chars[end - 1] == '\r' {
      end = end - 1
    }
    out.push(chars_slice(chars, start, end))
  }
  out
}

///|
/// 按 NUL 字符（`U+0000`）切分 `--file` 的文本（`--nul` 模式）：
/// - `a\0b\0c` → `a`、`b`、`c`；末尾的 NUL 不产生额外空项（`a\0` → 1 项）；
/// - 空文本 → 0 项；`\0` → 1 个空字符串项；中间连续 NUL 产生空字符串项（`a\0\0b` → `a`、`""`、`b`）；
/// - 不做 `\r` 剥离，也不剥离开头 BOM：每个字段原样使用。
pub fn split_nul(text : String) -> Array[String] {
  let chars = text.to_array()
  let n = chars.length()
  let out : Array[String] = []
  if n == 0 {
    return out
  }
  let mut start = 0
  let mut i = 0
  while i < n {
    if chars[i].to_int() == 0 {
      out.push(chars_slice(chars, start, i))
      start = i + 1
    }
    i = i + 1
  }
  if start < n {
    out.push(chars_slice(chars, start, n))
  }
  out
}

///|
fn read_items_file(
  path : String,
  nul~ : Bool = false,
) -> Result[Array[String], CliError] {
  let bytes : Bytes? = Some(@fs.read_file_to_bytes(path)) catch { _ => None }
  let b = match bytes {
    None => return Err(Data("cannot read file '\{path}'"))
    Some(b) => b
  }
  let decoded : String? = Some(@encoding.decoder(@encoding.UTF8).decode(b)) catch {
    _ => None
  }
  match decoded {
    None => Err(Data("file '\{path}' is not valid UTF-8"))
    Some(text) => Ok(if nul { split_nul(text) } else { split_lines(text) })
  }
}

///|
fn load_items(args : Args, cmd : String) -> Result[Array[String], CliError] {
  let hi = has(args, "items")
  let hm = has(args, "item")
  let hf = has(args, "file")
  let sources = (if hi { 1 } else { 0 }) +
    (if hm { 1 } else { 0 }) +
    (if hf { 1 } else { 0 })
  if sources > 1 {
    return Err(
      Usage(
        "--items, --item and --file are mutually exclusive (choose exactly one)",
      ),
    )
  }
  if has(args, "nul") && !hf {
    return Err(Usage("option --nul can only be used with --file"))
  }
  if sources == 0 {
    return Err(
      Usage(
        "\{cmd} requires --items <a,b,...>, --item <value> (repeatable) or --file <path>",
      ),
    )
  }
  if hm {
    if !has_value(args, "item") {
      return Err(Usage("option --item requires a value"))
    }
    Ok(args.item_values)
  } else if hi {
    if !has_value(args, "items") {
      return Err(Usage("option --items requires a value"))
    }
    Ok(split_items(raw_value(args, "items")))
  } else {
    let path = raw_value(args, "file")
    if !has_value(args, "file") || path.is_empty() {
      return Err(Usage("option --file requires a non-empty path"))
    }
    read_items_file(path, nul=has(args, "nul"))
  }
}

///|
fn render_tokens(tokens : Array[@lib.Token]) -> String {
  let sb = StringBuilder()
  for i, t in tokens {
    if i > 0 {
      sb.write_char(' ')
    }
    sb.write_string(t.to_string())
  }
  sb.to_string()
}

///|
fn render_key_line(idx : Int32, item : String, decimal : Bool) -> String {
  let tokens = @lib.tokenize(item, decimal~)
  if tokens.length() == 0 {
    "#\{idx}: (empty)"
  } else {
    "#\{idx}: \{render_tokens(tokens)}"
  }
}

///|
fn cmd_compare(
  items : Array[String],
  opts : @lib.Options,
) -> Result[Outcome, CliError] {
  if items.length() != 2 {
    return Err(Usage("compare needs exactly 2 items (got \{items.length()})"))
  }
  let c = @lib.compare(items[0], items[1], options=opts)
  Ok(Outcome::{ lines: ["\{c}"], code: 0, })
}

///|
/// 稳定降序排序：先做稳定升序（`@lib.sort`），再按 `@lib.equal` 切成极大的
/// 等价类连续段，从后往前按段输出，段内保持升序结果里的输入顺序。
/// 等价于用反向比较器做稳定排序，但只依赖库的公开 API。
fn sort_reverse(items : Array[String], opts : @lib.Options) -> Array[String] {
  let asc = @lib.sort(items, options=opts)
  let n = asc.length()
  let out : Array[String] = []
  if n == 0 {
    return out
  }
  let starts : Array[Int32] = [0]
  let mut i = 1
  while i < n {
    if !@lib.equal(asc[i - 1], asc[i], options=opts) {
      starts.push(i)
    }
    i = i + 1
  }
  let mut g = starts.length() - 1
  while g >= 0 {
    let start = starts[g]
    let end = if g + 1 < starts.length() { starts[g + 1] } else { n }
    let mut j = start
    while j < end {
      out.push(asc[j])
      j = j + 1
    }
    g = g - 1
  }
  out
}

///|
/// 返回倒序的新数组（不修改输入）。
fn reversed(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  let mut i = items.length() - 1
  while i >= 0 {
    out.push(items[i])
    i = i - 1
  }
  out
}

///|
fn check_reverse(items : Array[String], opts : @lib.Options) -> Bool {
  let n = items.length()
  let mut i = 1
  while i < n {
    if @lib.compare(items[i - 1], items[i], options=opts) < 0 {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn cmd_check(
  items : Array[String],
  opts : @lib.Options,
  reverse~ : Bool = false,
) -> Outcome {
  let ok = if reverse {
    check_reverse(items, opts)
  } else {
    @lib.is_sorted(items, options=opts)
  }
  if ok {
    Outcome::{ lines: ["sorted"], code: 0, }
  } else {
    Outcome::{ lines: ["not sorted"], code: 1, }
  }
}

///|
fn cmd_key(items : Array[String], opts : @lib.Options) -> Outcome {
  let lines : Array[String] = []
  for i, s in items {
    lines.push(render_key_line(i, s, opts.decimal))
  }
  Outcome::{ lines, code: 0, }
}

///|
fn finish_error(e : CliError, err : (String) -> Unit) -> Int32 {
  match e {
    Usage(msg) => {
      err("natsort: \{msg}")
      err("run 'natsort help' for usage")
      2
    }
    Data(msg) => {
      err("error: \{msg}")
      1
    }
  }
}

///|
/// 用法文本（按行）。`natsort help` 逐行打印到 stdout。
pub fn usage_lines() -> Array[String] {
  [
    "natsort — natural (human-friendly) string ordering", "", "  natsort compare --items <a,b> | --file <path> [options]     print -1, 0 or 1",
    "  natsort sort    --items <a,b,c> | --file <path> [options]   print items in natural order, one per line",
    "  natsort unique  --items <a,b,c> | --file <path> [options]   print sorted items with equivalent duplicates removed",
    "  natsort check   --items <a,b,c> | --file <path> [options]   print 'sorted' or 'not sorted'; exit 1 when not sorted",
    "  natsort key     --items <a,b,c> | --file <path> [--decimal] print the token breakdown of each item",
    "  natsort help | --help | -h", "", "  input (exactly one of --items / --item / --file):",
    "    --items <a,b,c>   comma-separated items; empty tokens are kept (--items \"\" is one empty item)",
    "    --item <value>    one item used verbatim (no comma or newline splitting; --item \"\" is one empty item);",
    "                      repeatable: each occurrence adds one item; the only option that may repeat",
    "    --file <path>     UTF-8 text file, one item per line (LF or CRLF; a trailing newline adds no item;",
    "                      a leading UTF-8 BOM is ignored; interior blank lines are empty items);",
    "                      with --nul: split on NUL (U+0000) instead, every field verbatim",
    "", "  options:", "    --ignore-case     ASCII case-insensitive text comparison; original case breaks ties (A1 before a1)",
    "    --decimal         compare `integer.frac` as an exact decimal (1.10 < 1.2); no exponents or signs",
    "    --path            split on '/' and '\\' and compare path components; empty components are ignored",
    "    --leading-zeros <long-first|short-first|equal>", "                      how numerically equal literals with different digit counts order",
    "                      (default: long-first, so 001 < 01 < 1)", "    --reverse         sort / unique / check only: descending natural order; sort --reverse is stable",
    "                      (equivalent items keep their input order; check --reverse expects non-increasing)",
    "    --nul             --file only: split the decoded UTF-8 text on NUL (U+0000) instead of lines;",
    "                      fields are verbatim (no CR or BOM stripping); a trailing NUL adds no item",
    "", "  key prints one line per item:  #<i>: Text(\"img\") Number(\"12\") Text(\".png\")",
    "  (an item with no tokens prints (empty))", "", "  exit 0 = ok (check: sorted), 1 = data error (check: not sorted), 2 = usage error",
  ]
}

///|
/// 用法文本（单个字符串，行间以 `\n` 连接）。
pub fn usage_text() -> String {
  let sb = StringBuilder()
  let lines = usage_lines()
  for i, line in lines {
    if i > 0 {
      sb.write_char('\n')
    }
    sb.write_string(line)
  }
  sb.to_string()
}

///|
/// CLI 入口：argv[0] 是程序名，argv[1] 是子命令。返回退出码。
pub fn run_cli(
  argv : Array[String],
  out : (String) -> Unit,
  err : (String) -> Unit,
) -> Int32 {
  if argv.length() < 2 {
    err(usage_text())
    return 2
  }
  let raw_cmd = argv[1]
  let cmd = normalize_command(raw_cmd)
  let tokens : Array[String] = []
  let mut i = 2
  while i < argv.length() {
    tokens.push(argv[i])
    i = i + 1
  }
  let args = parse_args(tokens)
  if cmd == "help" {
    if args.order.length() > 0 || args.positional.length() > 0 {
      return finish_error(Usage("help takes no arguments"), err)
    }
    for line in usage_lines() {
      out(line)
    }
    return 0
  }
  if accepted_keys(cmd).length() == 0 {
    err("natsort: unknown command '\{raw_cmd}'")
    err("run 'natsort help' for usage")
    return 2
  }
  let arg_err = first_arg_error(args, cmd)
  if arg_err != "" {
    return finish_error(Usage(arg_err), err)
  }
  let opts = match build_options(args) {
    Ok(o) => o
    Err(e) => return finish_error(e, err)
  }
  let items = match load_items(args, cmd) {
    Ok(xs) => xs
    Err(e) => return finish_error(e, err)
  }
  let reverse = has(args, "reverse")
  let outcome : Result[Outcome, CliError] = match cmd {
    "compare" => cmd_compare(items, opts)
    "sort" => {
      let lines = if reverse {
        sort_reverse(items, opts)
      } else {
        @lib.sort(items, options=opts)
      }
      Ok(Outcome::{ lines, code: 0, })
    }
    "unique" => {
      let lines = if reverse {
        reversed(@lib.sort_unique(items, options=opts))
      } else {
        @lib.sort_unique(items, options=opts)
      }
      Ok(Outcome::{ lines, code: 0, })
    }
    "check" => Ok(cmd_check(items, opts, reverse~))
    "key" => Ok(cmd_key(items, opts))
    _ => Err(Usage("unknown command '\{raw_cmd}'"))
  }
  match outcome {
    Ok(o) => {
      for line in o.lines {
        out(line)
      }
      o.code
    }
    Err(e) => finish_error(e, err)
  }
}
