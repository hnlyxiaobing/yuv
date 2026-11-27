// W3 white-box 补充（T-W3-6 7/7 错误簿记门禁）。
//
// 为什么放在白盒：`pub suberror YuvError` 的变体对其它包是 read-only，
// 黑盒测试无法「构造」错误值，只能匹配；构造级断言必须在白盒作用域内。
// 本文件只新增断言，不改动 `yuv_wbtest.mbt` 里既有用例（T-W3-5 防火墙）。

///|
/// T-W3-6：七个错误变体各自可构造且可被精确匹配（少一个即红）。
/// 同时做一次交叉否定，避免「恒真」的自我印证。
test "W3 7/7 error variant ledger is complete" {
  let e0 = YuvError::InvalidDimensions(0, 0)
  let e1 = YuvError::PlaneCountMismatch(2, 1)
  let e2 = YuvError::PlaneTooSmall(0, 4)
  let e3 = YuvError::UnsupportedFormat("future")
  let e4 = YuvError::UnsupportedRotation("future")
  let e5 = YuvError::StrideMismatch("bad")
  let e6 = YuvError::BufferSizeMismatch(2, 4)
  assert_true(e0 is YuvError::InvalidDimensions(_, _))
  assert_true(e1 is YuvError::PlaneCountMismatch(_, _))
  assert_true(e2 is YuvError::PlaneTooSmall(_, _))
  assert_true(e3 is YuvError::UnsupportedFormat(_))
  assert_true(e4 is YuvError::UnsupportedRotation(_))
  assert_true(e5 is YuvError::StrideMismatch(_))
  assert_true(e6 is YuvError::BufferSizeMismatch(_, _))
  // 交叉否定：变体之间不得互相误匹配。
  assert_true(!(e0 is YuvError::PlaneTooSmall(_, _)))
  assert_true(!(e3 is YuvError::UnsupportedRotation(_)))
  assert_true(!(e5 is YuvError::BufferSizeMismatch(_, _)))
}
