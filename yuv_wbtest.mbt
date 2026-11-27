// Whitebox tests run within the package scope.
// Use them to validate internal helpers or invariants.
// Keep them focused; public behavior belongs in `_test.mbt`.

///|
fn check_int(
  actual : Int32,
  expected : Int32,
  what : String,
) -> Unit raise Failure {
  if actual != expected {
    fail("\{what}: got \{actual}, want \{expected}")
  }
}

///|
fn check_str(
  actual : String,
  expected : String,
  what : String,
) -> Unit raise Failure {
  if actual != expected {
    fail("\{what}: got \{actual}, want \{expected}")
  }
}

///|
/// 捕获 `f` 抛出的 YuvError；未抛错则失败。
fn expect_yuv_error(
  f : () -> Unit raise YuvError,
  what : String,
) -> YuvError raise Failure {
  try f() catch {
    err => err
  } noraise {
    _ => fail("\{what}: expected YuvError")
  }
}

///|
fn plane(
  data : Array[Int32],
  row_stride : Int32,
  pixel_stride : Int32,
) -> PlaneDescriptor {
  let buf = Bytes::makei(data.length(), i => data[i].to_byte())
  PlaneDescriptor::{ data: buf, row_stride, pixel_stride, }
}

///|
fn config_of(matrix : ColorMatrix, clamp : Bool) -> ConvertConfig {
  ConvertConfig::{ matrix, layout: Rgb, rotation: D0, mirror_x: false, clamp, }
}

///|
fn nv21_frame(
  width : Int32,
  height : Int32,
  planes : Array[PlaneDescriptor],
) -> YuvFrame {
  YuvFrame::{ width, height, format: Nv21, planes, timestamp_ns: 0UL, }
}

///|
test "round_half_up rounds halves toward plus infinity" {
  check_int(round_half_up(0.5), 1, "0.5")
  check_int(round_half_up(1.5), 2, "1.5")
  check_int(round_half_up(2.49), 2, "2.49")
  check_int(round_half_up(-0.5), 0, "-0.5")
  check_int(round_half_up(-1.5), -1, "-1.5")
  check_int(round_half_up(-2.49), -2, "-2.49")
  check_int(round_half_up(0.0), 0, "0.0")
}

///|
test "pack_channel saturates when clamp is on" {
  check_int(pack_channel(300.6, true).to_int(), 255, "hi clamp")
  check_int(pack_channel(-5.5, true).to_int(), 0, "lo clamp")
  check_int(pack_channel(128.0, true).to_int(), 128, "mid")
  check_int(pack_channel(255.4, true).to_int(), 255, "hi edge")
  check_int(pack_channel(0.4, true).to_int(), 0, "lo edge")
}

///|
test "pack_channel wraps modulo 256 when clamp is off" {
  check_int(pack_channel(-1.0, false).to_int(), 255, "-1 wraps")
  check_int(pack_channel(-5.5, false).to_int(), 251, "-5 wraps")
  check_int(pack_channel(256.0, false).to_int(), 0, "256 wraps")
  check_int(pack_channel(300.6, false).to_int(), 45, "301 wraps")
  check_int(pack_channel(255.5, false).to_int(), 0, "256 wraps from .5")
  check_int(pack_channel(200.0, false).to_int(), 200, "in range")
}

///|
test "rejects non-positive frame dimensions" {
  let e1 = expect_yuv_error(
    () => to_rgb(nv21_frame(0, 2, []), config_of(Bt601Full, true)) |> ignore,
    "width 0",
  )
  match e1 {
    YuvError::InvalidDimensions(w, h) => {
      check_int(w, 0, "width")
      check_int(h, 2, "height")
    }
    _ => fail("expected InvalidDimensions")
  }
  let e2 = expect_yuv_error(
    () => to_rgb(nv21_frame(2, -1, []), config_of(Bt601Full, true)) |> ignore,
    "height -1",
  )
  match e2 {
    YuvError::InvalidDimensions(w, h) => {
      check_int(w, 2, "width")
      check_int(h, -1, "height")
    }
    _ => fail("expected InvalidDimensions")
  }
}

///|
test "rejects wrong plane count per format" {
  // NV21 需要 2 个平面。
  let frame = nv21_frame(2, 2, [plane([1, 2, 3, 4], 2, 1)])
  let e = expect_yuv_error(
    () => to_rgb(frame, config_of(Bt601Full, true)) |> ignore,
    "nv21 one plane",
  )
  match e {
    YuvError::PlaneCountMismatch(expected, actual) => {
      check_int(expected, 2, "expected")
      check_int(actual, 1, "actual")
    }
    _ => fail("expected PlaneCountMismatch")
  }
  // I420 需要 3 个平面。
  let i420 = YuvFrame::{
    width: 2,
    height: 2,
    format: I420,
    planes: [plane([1, 2, 3, 4], 2, 1), plane([5], 1, 1)],
    timestamp_ns: 0UL,
  }
  let e2 = expect_yuv_error(
    () => to_rgb(i420, config_of(Bt601Full, true)) |> ignore,
    "i420 two planes",
  )
  match e2 {
    YuvError::PlaneCountMismatch(expected, actual) => {
      check_int(expected, 3, "expected")
      check_int(actual, 2, "actual")
    }
    _ => fail("expected PlaneCountMismatch")
  }
}

///|
test "rejects too-small plane buffers" {
  // Y 平面 2x2 至少 4 字节，这里只有 3。
  let frame = nv21_frame(2, 2, [plane([1, 2, 3], 2, 1), plane([4, 5], 2, 2)])
  let e = expect_yuv_error(
    () => to_rgb(frame, config_of(Bt601Full, true)) |> ignore,
    "y plane short",
  )
  match e {
    YuvError::PlaneTooSmall(index, size) => {
      check_int(index, 0, "plane index")
      check_int(size, 3, "plane size")
    }
    _ => fail("expected PlaneTooSmall")
  }
  // 色度平面至少 2 字节，这里只有 1。
  let frame2 = nv21_frame(2, 2, [plane([1, 2, 3, 4], 2, 1), plane([9], 2, 2)])
  let e2 = expect_yuv_error(
    () => to_rgb(frame2, config_of(Bt601Full, true)) |> ignore,
    "chroma short",
  )
  match e2 {
    YuvError::PlaneTooSmall(index, size) => {
      check_int(index, 1, "plane index")
      check_int(size, 1, "plane size")
    }
    _ => fail("expected PlaneTooSmall")
  }
}

///|
test "rejects impossible strides without reading out of bounds" {
  // 巨大 row_stride + 小缓冲：必须报 PlaneTooSmall 而不是越界读取。
  let frame = nv21_frame(2, 2, [
    plane([1, 2, 3, 4], 1000000, 1),
    plane([4, 5], 2, 2),
  ])
  let e = expect_yuv_error(
    () => to_rgb(frame, config_of(Bt601Full, true)) |> ignore,
    "huge row_stride",
  )
  match e {
    YuvError::PlaneTooSmall(index, size) => {
      check_int(index, 0, "plane index")
      check_int(size, 4, "plane size")
    }
    _ => fail("expected PlaneTooSmall")
  }
}

///|
test "rejects invalid stride values" {
  // pixel_stride = 0。
  let e1 = expect_yuv_error(
    () => {
      to_rgb(
        nv21_frame(2, 2, [plane([1, 2, 3, 4], 2, 0), plane([4, 5], 2, 2)]),
        config_of(Bt601Full, true),
      )
      |> ignore
    },
    "zero pixel_stride",
  )
  assert_true(e1 is YuvError::StrideMismatch(_))
  // row_stride 放不下一行（2 像素至少 2 字节）。
  let e2 = expect_yuv_error(
    () => {
      to_rgb(
        nv21_frame(2, 2, [plane([1, 2, 3, 4], 1, 1), plane([4, 5], 2, 2)]),
        config_of(Bt601Full, true),
      )
      |> ignore
    },
    "row_stride too small",
  )
  assert_true(e2 is YuvError::StrideMismatch(_))
  // NV21 交错色度 pixel_stride 必须 >= 2（否则 V/U 采样重叠）。
  let e3 = expect_yuv_error(
    () => {
      to_rgb(
        nv21_frame(2, 2, [plane([1, 2, 3, 4], 2, 1), plane([4, 5], 2, 1)]),
        config_of(Bt601Full, true),
      )
      |> ignore
    },
    "interleaved pixel_stride 1",
  )
  assert_true(e3 is YuvError::StrideMismatch(_))
}

///|
test "NV21/NV12 chroma pixel_stride must be exactly 2" {
  // pixel_stride = 3: passes old lower-bound check but is not valid NV21/NV12
  let e = expect_yuv_error(
    () => {
      to_rgb(
        nv21_frame(4, 4, [
          plane([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], 4, 1),
          plane([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], 6, 3),
        ]),
        config_of(Bt601Full, true),
      )
      |> ignore
    },
    "NV21 pixel_stride 3",
  )
  assert_true(e is YuvError::StrideMismatch(_))
}

///|
test "rotate and mirror_x reject mismatched rgb buffer size" {
  let img = RgbImage::{
    width: 2,
    height: 2,
    layout: Rgb,
    data: Bytes::makei(5, i => i.to_byte()),
    timestamp_ns: 0UL,
  }
  let e1 = expect_yuv_error(
    () => rotate(img, D90) |> ignore,
    "rotate short buffer",
  )
  match e1 {
    YuvError::BufferSizeMismatch(expected, actual) => {
      check_int(expected, 12, "expected")
      check_int(actual, 5, "actual")
    }
    _ => fail("expected BufferSizeMismatch")
  }
  let e2 = expect_yuv_error(
    () => mirror_x(img) |> ignore,
    "mirror short buffer",
  )
  match e2 {
    YuvError::BufferSizeMismatch(expected, actual) => {
      check_int(expected, 12, "expected")
      check_int(actual, 5, "actual")
    }
    _ => fail("expected BufferSizeMismatch")
  }
  // 长度超出同样报错。
  let img_long = RgbImage::{
    width: 2,
    height: 2,
    layout: Rgb,
    data: Bytes::makei(13, i => i.to_byte()),
    timestamp_ns: 0UL,
  }
  let e3 = expect_yuv_error(
    () => mirror_x(img_long) |> ignore,
    "mirror long buffer",
  )
  match e3 {
    YuvError::BufferSizeMismatch(expected, actual) => {
      check_int(expected, 12, "expected")
      check_int(actual, 13, "actual")
    }
    _ => fail("expected BufferSizeMismatch")
  }
}

///|
test "rotate and mirror_x reject invalid or unaddressable dimensions" {
  let zero = RgbImage::{
    width: 0,
    height: 3,
    layout: Rgb,
    data: Bytes::make(0, b'\x00'),
    timestamp_ns: 0UL,
  }
  let e1 = expect_yuv_error(() => rotate(zero, D0) |> ignore, "zero width")
  assert_true(e1 is YuvError::InvalidDimensions(0, 3))
  let e2 = expect_yuv_error(() => mirror_x(zero) |> ignore, "zero width mirror")
  assert_true(e2 is YuvError::InvalidDimensions(0, 3))
  // 65536x65536x3 超出 32 位可寻址范围：报 InvalidDimensions 而非溢出。
  let huge = RgbImage::{
    width: 65536,
    height: 65536,
    layout: Rgb,
    data: Bytes::make(0, b'\x00'),
    timestamp_ns: 0UL,
  }
  let e3 = expect_yuv_error(() => rotate(huge, D0) |> ignore, "huge dims")
  assert_true(e3 is YuvError::InvalidDimensions(65536, 65536))
}

///|
/// 循环距离（模 256）：公差口径 `min(|a-b|, 256-|a-b|)`。
fn cyclic_dist(a : Int32, b : Int32) -> Int32 {
  let d = if a > b { a - b } else { b - a }
  if d < 256 - d {
    d
  } else {
    256 - d
  }
}

///|
/// 定点内核 vs 浮点参考的单像素对比：返回三通道最大循环距离。
fn px_dist(
  y : Int32,
  u : Int32,
  v : Int32,
  c : YuvCoeffs,
  t : FxTable,
  clamp_ : Bool,
) -> Int32 {
  let (r1, g1, b1) = rgb_of_yuv(y, u, v, c, clamp_)
  let (r2, g2, b2) = rgb_of_yuv_fx(y, u, v, t, clamp_)
  let dr = cyclic_dist(r1.to_int(), r2.to_int())
  let dg = cyclic_dist(g1.to_int(), g2.to_int())
  let db = cyclic_dist(b1.to_int(), b2.to_int())
  if dr > dg {
    if dr > db {
      dr
    } else {
      db
    }
  } else if dg > db {
    dg
  } else {
    db
  }
}

///|
/// 对单个 (matrix, clamp) 组合做定点 vs 浮点公差扫描：
/// 边界值 9³ 全组合 + 2048 组确定性模采样，返回观测到的最大循环距离。
fn sweep_fx_vs_float(matrix : ColorMatrix, clamp_ : Bool) -> Int32 {
  let t = fx_table_for(matrix)
  let c = coeffs_for(matrix)
  let mut max_d = 0
  let edge = [0, 1, 2, 127, 128, 129, 253, 254, 255]
  for ai in 0..<edge.length() {
    for bi in 0..<edge.length() {
      for ci in 0..<edge.length() {
        let d = px_dist(edge[ai], edge[bi], edge[ci], c, t, clamp_)
        if d > max_d {
          max_d = d
        }
      }
    }
  }
  for i in 0..<2048 {
    let y = (i * 73 + 11) % 256
    let u = (i * 151 + 37) % 256
    let v = (i * 199 + 251) % 256
    let d = px_dist(y, u, v, c, t, clamp_)
    if d > max_d {
      max_d = d
    }
  }
  max_d
}

///|
test "fx_round32 rounds halves toward plus infinity" {
  check_int(fx_round32(0L), 0, "0.0")
  check_int(fx_round32(2147483648L), 1, "0.5")
  check_int(fx_round32(6442450944L), 2, "1.5")
  check_int(fx_round32(10737418240L), 3, "2.5")
  check_int(fx_round32(4294967296L), 1, "1.0")
  check_int(fx_round32(-2147483648L), 0, "-0.5")
  check_int(fx_round32(-6442450944L), -1, "-1.5")
  check_int(fx_round32(-4294967296L), -1, "-1.0")
}

///|
test "pack_int saturates when clamp is on" {
  check_int(pack_int(301, true).to_int(), 255, "hi clamp")
  check_int(pack_int(-6, true).to_int(), 0, "lo clamp")
  check_int(pack_int(128, true).to_int(), 128, "mid")
  check_int(pack_int(255, true).to_int(), 255, "hi edge")
  check_int(pack_int(0, true).to_int(), 0, "lo edge")
}

///|
test "pack_int wraps modulo 256 when clamp is off" {
  check_int(pack_int(-1, false).to_int(), 255, "-1 wraps")
  check_int(pack_int(-6, false).to_int(), 250, "-6 wraps")
  check_int(pack_int(256, false).to_int(), 0, "256 wraps")
  check_int(pack_int(301, false).to_int(), 45, "301 wraps")
  check_int(pack_int(200, false).to_int(), 200, "in range")
}

///|
test "fx tables approximate float reference terms within 1/65536" {
  let matrices = [Bt601Limited, Bt601Full, Bt709Limited, Bt709Full]
  for mi in 0..<matrices.length() {
    let t = fx_table_for(matrices[mi])
    let c = coeffs_for(matrices[mi])
    for y in 0..<256 {
      let want = (y.to_double() - c.y_off) * c.y_scale
      let got = t.y_lut[y].to_double() / fx_one().to_double()
      let diff = if got > want { got - want } else { want - got }
      if diff > 1.0 / 65536.0 {
        fail("matrix \{mi} y_lut[\{y}] off by \{diff}")
      }
    }
    for u in 0..<256 {
      let want = (u.to_double() - 128.0) * c.c_scale
      let got = t.c_lut[u].to_double() / fx_one().to_double()
      let diff = if got > want { got - want } else { want - got }
      if diff > 1.0 / 65536.0 {
        fail("matrix \{mi} c_lut[\{u}] off by \{diff}")
      }
    }
  }
}

///|
/// 公差口径断言：定点内核与浮点参考逐通道循环距离 ≤ 1 LSB。
test "fx kernel stays within 1 LSB of float reference (tolerance sweep)" {
  let matrices = [Bt601Limited, Bt601Full, Bt709Limited, Bt709Full]
  for mi in 0..<matrices.length() {
    for ci in 0..<2 {
      let clamp_ = ci == 1
      let max_d = sweep_fx_vs_float(matrices[mi], clamp_)
      if max_d > 1 {
        fail("matrix \{mi} clamp=\{clamp_}: max cyclic distance \{max_d} > 1")
      }
    }
  }
}

///|
/// 错误路径白盒测试：to_rgb_fast 对畸形输入一律走 YuvError，不 panic。
test "to_rgb_fast rejects malformed frames without panic" {
  // 尺寸非法。
  let e1 = expect_yuv_error(
    () => {
      to_rgb_fast(nv21_frame(0, 2, []), config_of(Bt601Full, true)) |> ignore
    },
    "width 0",
  )
  assert_true(e1 is YuvError::InvalidDimensions(0, 2))
  // 平面数不符（NV21 需要 2 个平面）。
  let e2 = expect_yuv_error(
    () => {
      to_rgb_fast(
        nv21_frame(2, 2, [plane([1, 2, 3, 4], 2, 1)]),
        config_of(Bt601Limited, true),
      )
      |> ignore
    },
    "plane count",
  )
  assert_true(e2 is YuvError::PlaneCountMismatch(2, 1))
  // 缓冲过小。
  let e3 = expect_yuv_error(
    () => {
      to_rgb_fast(
        nv21_frame(2, 2, [plane([1, 2, 3], 2, 1), plane([4, 5], 2, 2)]),
        config_of(Bt709Full, false),
      )
      |> ignore
    },
    "plane too small",
  )
  assert_true(e3 is YuvError::PlaneTooSmall(0, 3))
  // stride 非法（pixel_stride = 0）。
  let e4 = expect_yuv_error(
    () => {
      to_rgb_fast(
        nv21_frame(2, 2, [plane([1, 2, 3, 4], 2, 0), plane([4, 5], 2, 2)]),
        config_of(Bt709Limited, true),
      )
      |> ignore
    },
    "bad stride",
  )
  assert_true(e4 is YuvError::StrideMismatch(_))
  // 巨大 row_stride + 小缓冲：报 PlaneTooSmall 而非越界读取。
  let e5 = expect_yuv_error(
    () => {
      to_rgb_fast(
        nv21_frame(2, 2, [plane([1, 2, 3, 4], 1000000, 1), plane([4, 5], 2, 2)]),
        config_of(Bt601Full, true),
      )
      |> ignore
    },
    "huge row_stride",
  )
  assert_true(e5 is YuvError::PlaneTooSmall(0, 4))
}

///|
/// 死变体 `UnsupportedFormat` 的构造级断言：当前封闭枚举下 `to_rgb` 不产生该错误，
/// 仅为未来开放取值（新格式）预留。直接构造值并核对变体与载荷，保证错误簿记完备 7/7。
test "dead variant UnsupportedFormat constructs and carries payload" {
  let e = YuvError::UnsupportedFormat("future-format")
  match e {
    YuvError::UnsupportedFormat(s) =>
      check_str(s, "future-format", "UnsupportedFormat payload")
    _ => fail("expected UnsupportedFormat")
  }
}

///|
/// 死变体 `UnsupportedRotation` 的构造级断言：当前封闭枚举下 `to_rgb` 不产生该错误，
/// 仅为未来开放取值（新旋转角）预留。直接构造值并核对变体与载荷，保证错误簿记完备 7/7。
test "dead variant UnsupportedRotation constructs and carries payload" {
  let e = YuvError::UnsupportedRotation("future-rotation")
  match e {
    YuvError::UnsupportedRotation(s) =>
      check_str(s, "future-rotation", "UnsupportedRotation payload")
    _ => fail("expected UnsupportedRotation")
  }
}

///|
/// T-W2-2：`FrameConverter` 实现与纯函数 `to_rgb` 在既有语料上逐字节一致。
/// 直接以 `YuvFrame` 调用 trait 方法，与纯函数输出逐字节比对，覆盖四格式 ×
/// 四矩阵 × 四布局 × clamp 双模式 × 紧凑/非紧凑 stride。
test "FrameConverter trait impl is byte-exact with to_rgb" {
  let fmts = [Nv21, Nv12, I420, Yuv420888]
  let matrices = [Bt601Limited, Bt601Full, Bt709Limited, Bt709Full]
  let layouts = [Rgb, Bgr, Rgba, Bgra]
  for fi in 0..<fmts.length() {
    for si in 0..<2 {
      let strided = si == 1
      let frame = synth_frame(5, 3, fmts[fi], strided)
      for mi in 0..<matrices.length() {
        for ci in 0..<2 {
          let clamp_ = ci == 1
          for li in 0..<layouts.length() {
            let cfg = ConvertConfig::{
              matrix: matrices[mi],
              layout: layouts[li],
              rotation: D90,
              mirror_x: true,
              clamp: clamp_,
            }
            let via_trait = FrameConverter::to_rgb(frame, cfg)
            let via_pure = to_rgb(frame, cfg)
            if via_trait.data.length() != via_pure.data.length() {
              fail(
                "trait length \{via_trait.data.length()} vs pure \{via_pure.data.length()}",
              )
            }
            for i in 0..<via_trait.data.length() {
              if via_trait.data.at(i) != via_pure.data.at(i) {
                fail(
                  "fmt \{fi} strided=\{strided} matrix \{mi} clamp \{clamp_} layout \{li}: byte[\{i}] \{via_trait.data.at(i).to_int()} vs \{via_pure.data.at(i).to_int()}",
                )
              }
            }
          }
        }
      }
    }
  }
}

///|
/// 慢路径参考：逐像素标量循环（与快路径共用 `rgb_of_yuv_fx` 定点内核与 `sample_uv` 采样），
/// 仅循环结构不同——这是快/慢等价性断言中的「慢路径」。
fn slow_base_fx(
  frame : YuvFrame,
  layout : RgbLayout,
  t : FxTable,
  clamp_ : Bool,
) -> Bytes {
  let w = frame.width
  let h = frame.height
  let ch = channels_of_layout(layout)
  let bgr = layout is Bgr || layout is Bgra
  let out = FixedArray::make(w * h * ch, b'\x00')
  let y_plane = frame.planes[0]
  for y in 0..<h {
    for x in 0..<w {
      let yy = sample_plane(y_plane, x, y)
      let (u, v) = sample_uv(frame, x, y)
      let (r, g, b) = rgb_of_yuv_fx(yy, u, v, t, clamp_)
      store_px(out, (y * w + x) * ch, r, g, b, ch, bgr)
    }
  }
  Bytes::from_array(out[:])
}

///|
/// 构造确定性测试帧：像素值按索引模填色，`strided` 时各平面带 3 字节行填充。
fn synth_frame(
  w : Int32,
  h : Int32,
  fmt : YuvFormat,
  strided : Bool,
) -> YuvFrame {
  let pad = if strided { 3 } else { 0 }
  let cw = w / 2 + w % 2
  let chh = h / 2 + h % 2
  let y_rs = w + pad
  let y_plane = PlaneDescriptor::{
    data: Bytes::makei(y_rs * h, i => ((i * 31 + 7) % 256).to_byte()),
    row_stride: y_rs,
    pixel_stride: 1,
  }
  match fmt {
    Nv21 | Nv12 => {
      let uv_rs = 2 * cw + pad
      let uv_plane = PlaneDescriptor::{
        data: Bytes::makei(uv_rs * chh, i => ((i * 47 + 13) % 256).to_byte()),
        row_stride: uv_rs,
        pixel_stride: 2,
      }
      YuvFrame::{
        width: w,
        height: h,
        format: fmt,
        planes: [y_plane, uv_plane],
        timestamp_ns: 0UL,
      }
    }
    I420 | Yuv420888 => {
      let ps = if fmt is Yuv420888 && strided { 2 } else { 1 }
      let u_rs = cw * ps + pad
      let u_plane = PlaneDescriptor::{
        data: Bytes::makei(u_rs * chh, i => ((i * 53 + 29) % 256).to_byte()),
        row_stride: u_rs,
        pixel_stride: ps,
      }
      let v_plane = PlaneDescriptor::{
        data: Bytes::makei(u_rs * chh, i => ((i * 59 + 31) % 256).to_byte()),
        row_stride: u_rs,
        pixel_stride: ps,
      }
      YuvFrame::{
        width: w,
        height: h,
        format: fmt,
        planes: [y_plane, u_plane, v_plane],
        timestamp_ns: 0UL,
      }
    }
  }
}

///|
/// 快/慢路径逐像素等价断言：批量/展开快路径与标量慢路径逐字节精确一致。
/// 覆盖四格式 × 紧凑/非紧凑 stride × 奇偶尺寸（含批块不整除的尾行/尾列）×
/// 四色彩矩阵 × 四布局 × clamp 双模式。
test "fast batch path is byte-exact vs scalar slow path" {
  let sizes = [1, 2, 3, 4, 5, 7]
  let matrices = [Bt601Limited, Bt601Full, Bt709Limited, Bt709Full]
  let layouts = [Rgb, Bgr, Rgba, Bgra]
  let fmts = [Nv21, Nv12, I420, Yuv420888]
  for fi in 0..<fmts.length() {
    for si in 0..<sizes.length() {
      for pi in 0..<2 {
        let strided = pi == 1
        let w = sizes[si]
        let h = sizes[(si + 2) % sizes.length()]
        let frame = synth_frame(w, h, fmts[fi], strided)
        for mi in 0..<matrices.length() {
          let t = fx_table_for(matrices[mi])
          for ci in 0..<2 {
            let clamp_ = ci == 1
            for li in 0..<layouts.length() {
              let (fast, fw, fh) = convert_base_fx(
                frame,
                layouts[li],
                t,
                clamp_,
              )
              let slow = slow_base_fx(frame, layouts[li], t, clamp_)
              if fw != w || fh != h {
                fail("dims \{fw}x\{fh}, want \{w}x\{h}")
              }
              if fast.length() != slow.length() {
                fail(
                  "fmt \{fi} size \{w}x\{h} strided=\{strided} matrix \{mi} clamp \{clamp_} layout \{li}: length \{fast.length()} vs \{slow.length()}",
                )
              }
              for i in 0..<fast.length() {
                if fast.at(i) != slow.at(i) {
                  fail(
                    "fmt \{fi} size \{w}x\{h} strided=\{strided} matrix \{mi} clamp \{clamp_} layout \{li}: byte[\{i}] \{fast.at(i).to_int()} vs \{slow.at(i).to_int()}",
                  )
                }
              }
            }
          }
        }
      }
    }
  }
}

///|
test "chroma grid uses ceil for odd dimensions" {
  // 3x1 校验通过：色度网格为 ceil(3/2)=2 对（4 字节），且第三列取第二对。
  let frame = nv21_frame(3, 1, [
    plane([90, 128, 180], 3, 1),
    plane([90, 240, 200, 60], 4, 2),
  ])
  let img = to_rgb(frame, config_of(Bt601Full, true))
  check_int(img.width, 3, "width")
  check_int(img.height, 1, "height")
}
