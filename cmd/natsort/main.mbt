///|
/// `natsort` CLI 入口：把 argv 交给 `run_cli`，按返回的退出码退出。
/// 参数解析、输出与退出码判定都在 `cli.mbt` 里，便于包内测试。

///|
/// `@env.args()` 前面有几个元素不属于本程序（js 后端前面多一个 `node`）。
#cfg(not(target="js"))
let argv_prefix : Int32 = 1

///|
#cfg(target="js")
let argv_prefix : Int32 = 2

///|
fn main {
  let all = @env.args()
  let argv : Array[String] = Array(capacity=all.length())
  for i = argv_prefix - 1; i < all.length(); i = i + 1 {
    argv.push(all[i])
  }
  let code = run_cli(argv, fn(msg) { println(msg) }, fn(msg) { eprintln(msg) })
  if code != 0 {
    @sys.exit(code)
  }
}
