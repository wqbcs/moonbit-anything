///|
/// 真实 `moon` 输出夹具（docs/02-architecture/testing-strategy.md TS-13）。
/// 抓取方式：本机 `moon 0.1.20260703`
/// - `moon build --target js`（成功）
/// - 故意写错类型后的 `moon build --target js`（失败）
/// - `moon test --target js` 汇总行（成功）
/// 注意：夹具只保存**输出文本**，不含任何用户代码。

///|
pub fn fixture_build_ok() -> String {
  "Finished. moon: ran 1 task, now up to date\n"
}

///|
pub fn fixture_build_fail() -> String {
  "Failed with 2 warnings, 2 errors.\nError: failed to run build for target Js\n\nCaused by:\n    failed when building project\n"
}

///|
pub fn fixture_test_ok() -> String {
  "Total tests: 127, passed: 127, failed: 0.\n"
}

///|
pub fn fixture_test_fail() -> String {
  "Total tests: 127, passed: 126, failed: 1.\n"
}
