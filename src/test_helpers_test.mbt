///|
/// 测试共享的小工具。同包顶层函数只能定义一次，所以集中放在这里，
/// 供手写测试与 `scripts/gen_golden.py` 生成的黄金测试共用。

///|
fn mkopts(
  ignore_case : Bool,
  decimal : Bool,
  path : Bool,
  leading_zeros : LeadingZeros,
) -> Options {
  Options::{ ignore_case, decimal, path, leading_zeros, }
}
