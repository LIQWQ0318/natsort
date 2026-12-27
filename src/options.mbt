///|
/// 比较选项。
///
/// 默认值就是最常用的自然排序：
/// - 大小写敏感（按 Unicode 码点比较）；
/// - 连续 ASCII 数字作为一个整数比较（`file2` < `file10`）；
/// - 数值相等时字面量位数更多的在前（`001` < `01` < `1`）；
/// - 不做路径拆分。
///
/// 与 Python natsort / GNU sort -V 的异同见 `docs/DIVERGENCES.md`。

///|
/// 数值相等时，按原始字面量的位数打破平局：整数看数字位数（前导零），
/// 小数看整个字面量的位数（整数 + 小数点 + 小数）。
#derive(Eq, Debug)
pub(all) enum LeadingZeros {
  /// 字面量位数更多的在前：`001` < `01` < `1`。（默认）
  LongFirst
  /// 字面量位数更少的在前：`1` < `01` < `001`。
  ShortFirst
  /// 数值相等就视为相等（稳定排序保留输入顺序）。
  Equal
}

///|
/// 一组比较选项。用 `{ ..Options::default(), ignore_case: true }` 派生新选项。
#derive(Eq, Debug)
pub(all) struct Options {
  /// `true` 时文本按 ASCII 大小写不敏感比较（`A`–`Z` 折叠到 `a`–`z`）；
  /// 折叠后仍相等时，再用大小写敏感比较决定先后（`A1` 在 `a1` 前）。
  ignore_case : Bool
  /// `true` 时 `1.50` 这种「数字 + `.` + 数字」作为一个精确小数比较
  /// （任意长度，不经过浮点）；`false` 时 `.` 只是普通文本分隔符。
  decimal : Bool
  /// `true` 时 `/` 和 `\` 都是路径分隔符：逐段自然比较，重复 / 首尾分隔符忽略。
  path : Bool
  /// 数值相等时原始字面量位数的排序规则（见 `LeadingZeros`）。
  leading_zeros : LeadingZeros
}

///|
/// 默认选项：大小写敏感、整数模式、非路径模式、`LeadingZeros::LongFirst`。
pub fn Options::default() -> Options {
  Options::{
    ignore_case: false,
    decimal: false,
    path: false,
    leading_zeros: LeadingZeros::LongFirst,
  }
}
