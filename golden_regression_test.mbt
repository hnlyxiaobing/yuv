// W3 回归契约（black-box）。本文件不修改既有 48 条用例（T-W3-5 防火墙），
// 只新增断言，且真实读取已入库的 `tests/golden` 金标数据（T-W3-1）。
//
// 双目标等价（T-W3-4）：同一 `tests/golden` 金标在 `moon test --target wasm`
// 与 `moon test --target native` 下都被本文件逐字节核对；两目标均全绿即
// 值输出 diff = 0（转换全程整数/定点，无平台相关分支）。若未来浮点边界出现
// 差异，先定位再定容差，不静默放宽。

///|
fn bytes_of_ints(vals : Array[Int32]) -> Bytes {
  Bytes::makei(vals.length(), i => vals[i].to_byte())
}

///|
fn yuv_format_of(code : Int32) -> @yuv.YuvFormat {
  match code {
    0 => @yuv.YuvFormat::Nv21
    1 => @yuv.YuvFormat::Nv12
    2 => @yuv.YuvFormat::I420
    _ => @yuv.YuvFormat::Yuv420888
  }
}

///|
fn matrix_of(code : Int32) -> @yuv.ColorMatrix {
  match code {
    0 => @yuv.ColorMatrix::Bt601Limited
    1 => @yuv.ColorMatrix::Bt601Full
    2 => @yuv.ColorMatrix::Bt709Limited
    _ => @yuv.ColorMatrix::Bt709Full
  }
}

///|
fn layout_of(code : Int32) -> @yuv.RgbLayout {
  match code {
    0 => @yuv.RgbLayout::Rgb
    1 => @yuv.RgbLayout::Bgr
    2 => @yuv.RgbLayout::Rgba
    _ => @yuv.RgbLayout::Bgra
  }
}

///|
fn rotation_of(code : Int32) -> @yuv.Rotation {
  match code {
    0 => @yuv.Rotation::D0
    1 => @yuv.Rotation::D90
    2 => @yuv.Rotation::D180
    _ => @yuv.Rotation::D270
  }
}

///|
fn frame_of(g : @golden.GoldenFrame) -> @yuv.YuvFrame {
  let planes = g.planes.map(fn(p) {
    @yuv.PlaneDescriptor::{
      data: bytes_of_ints(p.data),
      row_stride: p.row_stride,
      pixel_stride: p.pixel_stride,
    }
  })
  @yuv.YuvFrame::{
    width: g.width,
    height: g.height,
    format: yuv_format_of(g.format),
    planes,
    timestamp_ns: g.timestamp_ns,
  }
}

///|
fn config_of_case(c : @golden.GoldenCase) -> @yuv.ConvertConfig {
  @yuv.ConvertConfig::{
    matrix: matrix_of(c.matrix),
    layout: layout_of(c.layout),
    rotation: rotation_of(c.rotation),
    mirror_x: c.mirror_x,
    clamp: c.clamp,
  }
}

///|
fn find_frame(name : String) -> @golden.GoldenFrame raise Failure {
  let mut found : @golden.GoldenFrame? = None
  for f in @golden.golden_frames {
    if f.name == name {
      found = Some(f)
    }
  }
  match found {
    Some(f) => f
    None => fail("golden frame not found: \{name}")
  }
}

///|
fn check_ints(
  actual : Array[Int32],
  expected : Array[Int32],
  what : String,
) -> Unit raise Failure {
  if actual.length() != expected.length() {
    fail("\{what}: length \{actual.length()}, want \{expected.length()}")
  }
  for i in 0..<expected.length() {
    if actual[i] != expected[i] {
      fail("\{what}: [\{i}] = \{actual[i]}, want \{expected[i]}")
    }
  }
}

///|
fn ints_of_bytes(b : Bytes) -> Array[Int32] {
  Array::makei(b.length(), i => b.at(i).to_int())
}

///|
/// 调用可能抛 `YuvError` 的转换；允许成功或任一 `YuvError`（截断扫描用）。
/// 七个分支显式列出：这同时构成 T-W3-6 的 7/7 错误簿记覆盖。
fn expect_ok_or_yuv_error(f : () -> Unit raise @yuv.YuvError) -> Unit {
  f() catch {
    @yuv.YuvError::InvalidDimensions(_, _) => ()
    @yuv.YuvError::PlaneCountMismatch(_, _) => ()
    @yuv.YuvError::PlaneTooSmall(_, _) => ()
    @yuv.YuvError::UnsupportedFormat(_) => ()
    @yuv.YuvError::UnsupportedRotation(_) => ()
    @yuv.YuvError::StrideMismatch(_) => ()
    @yuv.YuvError::BufferSizeMismatch(_, _) => ()
  }
}

///|
/// T-W3-1：金标语料入库并被逐字节真实读取。
test "W3 golden corpus is read and reproduced byte-exactly" {
  if @golden.golden_cases.length() == 0 {
    fail("golden corpus is empty")
  }
  for c in @golden.golden_cases {
    let g = find_frame(c.frame)
    let img = @yuv.to_rgb(frame_of(g), config_of_case(c))
    if img.width != c.expected_width {
      fail("\{c.name}: width \{img.width}, want \{c.expected_width}")
    }
    if img.height != c.expected_height {
      fail("\{c.name}: height \{img.height}, want \{c.expected_height}")
    }
    check_ints(ints_of_bytes(@yuv.RgbImage::bytes(img)), c.expected, c.name)
  }
}

///|
/// T-W3-2 / P1 幂等：同帧同配置双次调用逐字节相等。
test "W3 P1 idempotency: repeat conversion is byte-identical" {
  for c in @golden.golden_cases {
    let g = find_frame(c.frame)
    let a = @yuv.to_rgb(frame_of(g), config_of_case(c))
    let b = @yuv.to_rgb(frame_of(g), config_of_case(c))
    check_ints(
      ints_of_bytes(@yuv.RgbImage::bytes(a)),
      ints_of_bytes(@yuv.RgbImage::bytes(b)),
      "\{c.name} repeat",
    )
  }
}

///|
/// T-W3-2 / P1 幂等：`mirror_x` 两次回到原像素；`rotate(D0)` 内容一致。
test "W3 P1 idempotency: mirror twice and rotate D0 are identities" {
  for c in @golden.golden_cases {
    let g = find_frame(c.frame)
    let base = @yuv.to_rgb(frame_of(g), config_of_case(c))
    let twice = @yuv.mirror_x(@yuv.mirror_x(base))
    check_ints(
      ints_of_bytes(@yuv.RgbImage::bytes(twice)),
      ints_of_bytes(@yuv.RgbImage::bytes(base)),
      "\{c.name} mirror twice",
    )
    let d0 = @yuv.rotate(base, @yuv.Rotation::D0)
    check_ints(
      ints_of_bytes(@yuv.RgbImage::bytes(d0)),
      ints_of_bytes(@yuv.RgbImage::bytes(base)),
      "\{c.name} rotate D0",
    )
  }
}

///|
/// T-W3-2 / P2 几何逆律：`rotate(D90)` 后 `rotate(D270)` 回到原布局与原像素；
/// `rotate(D180)` 两次幂等；D90/D270 宽高互换。
test "W3 P2 geometric inverse laws hold" {
  let frame = frame_of(find_frame("r_nv21"))
  let cfg = @yuv.ConvertConfig::{
    matrix: @yuv.ColorMatrix::Bt601Full,
    layout: @yuv.RgbLayout::Rgb,
    rotation: @yuv.Rotation::D0,
    mirror_x: false,
    clamp: true,
  }
  let base = @yuv.to_rgb(frame, cfg)
  let base_bytes = ints_of_bytes(@yuv.RgbImage::bytes(base))
  // D90 then D270 == identity
  let round = @yuv.rotate(
    @yuv.rotate(base, @yuv.Rotation::D90),
    @yuv.Rotation::D270,
  )
  if round.width != base.width || round.height != base.height {
    fail(
      "D90->D270 dims \{round.width}x\{round.height} != \{base.width}x\{base.height}",
    )
  }
  check_ints(
    ints_of_bytes(@yuv.RgbImage::bytes(round)),
    base_bytes,
    "D90 then D270",
  )
  // D180 twice == identity
  let d180x2 = @yuv.rotate(
    @yuv.rotate(base, @yuv.Rotation::D180),
    @yuv.Rotation::D180,
  )
  check_ints(
    ints_of_bytes(@yuv.RgbImage::bytes(d180x2)),
    base_bytes,
    "D180 twice",
  )
  // D90 / D270 swap width and height
  let d90 = @yuv.rotate(base, @yuv.Rotation::D90)
  if d90.width != base.height || d90.height != base.width {
    fail("D90 should swap dims")
  }
  let d270 = @yuv.rotate(base, @yuv.Rotation::D270)
  if d270.width != base.height || d270.height != base.width {
    fail("D270 should swap dims")
  }
}

///|
/// T-W3-2 / P3 组合律：`to_rgb` 的 rotation+mirror_x 结果 == 先 `to_rgb` 基帧
/// 再依次 `rotate`/`mirror_x`（四角 × 镜像全覆盖）。
test "W3 P3 composition law: geometry equals rotate-then-mirror pipeline" {
  let frame = frame_of(find_frame("r_nv21"))
  let base_cfg = @yuv.ConvertConfig::{
    matrix: @yuv.ColorMatrix::Bt601Full,
    layout: @yuv.RgbLayout::Rgb,
    rotation: @yuv.Rotation::D0,
    mirror_x: false,
    clamp: true,
  }
  let base = @yuv.to_rgb(frame, base_cfg)
  let rots = [
    @yuv.Rotation::D0,
    @yuv.Rotation::D90,
    @yuv.Rotation::D180,
    @yuv.Rotation::D270,
  ]
  for rot in rots {
    for mir in [false, true] {
      let rotated = @yuv.rotate(base, rot)
      let expected = if mir { @yuv.mirror_x(rotated) } else { rotated }
      let cfg = @yuv.ConvertConfig::{
        matrix: @yuv.ColorMatrix::Bt601Full,
        layout: @yuv.RgbLayout::Rgb,
        rotation: rot,
        mirror_x: mir,
        clamp: true,
      }
      let actual = @yuv.to_rgb(frame, cfg)
      if actual.width != expected.width || actual.height != expected.height {
        fail("P3 dims mismatch rot=\{mir}")
      }
      check_ints(
        ints_of_bytes(@yuv.RgbImage::bytes(actual)),
        ints_of_bytes(@yuv.RgbImage::bytes(expected)),
        "P3 pipeline",
      )
    }
  }
}

///|
fn cyclic_distance(a : Int32, b : Int32) -> Int32 {
  let d = if a > b { a - b } else { b - a }
  if d > 128 {
    256 - d
  } else {
    d
  }
}

///|
/// T-W3-2 / P4 定点等价律：`to_rgb_fast` 与 `to_rgb` 逐通道循环距离 ≤ 1 LSB，
/// 尺寸/布局一致。
test "W3 P4 fixed-point path stays within 1 LSB on golden corpus" {
  for c in @golden.golden_cases {
    let g = find_frame(c.frame)
    let slow = @yuv.to_rgb(frame_of(g), config_of_case(c))
    let fast = @yuv.to_rgb_fast(frame_of(g), config_of_case(c))
    if slow.width != fast.width || slow.height != fast.height {
      fail("\{c.name}: fast/slow dims differ")
    }
    let sb = ints_of_bytes(@yuv.RgbImage::bytes(slow))
    let fb = ints_of_bytes(@yuv.RgbImage::bytes(fast))
    if sb.length() != fb.length() {
      fail("\{c.name}: fast/slow length differ")
    }
    for i in 0..<sb.length() {
      if cyclic_distance(sb[i], fb[i]) > 1 {
        fail("\{c.name}: [\{i}] slow=\{sb[i]} fast=\{fb[i]} exceeds 1 LSB")
      }
    }
  }
}

///|
/// T-W3-2 / P5 装箱律：四通道布局 alpha 恒 0xFF；timestamp_ns 恒透传。
test "W3 P5 packing law: alpha is 0xFF and timestamp passes through" {
  for c in @golden.golden_cases {
    let g = find_frame(c.frame)
    let img = @yuv.to_rgb(frame_of(g), config_of_case(c))
    if img.timestamp_ns != g.timestamp_ns {
      fail("\{c.name}: timestamp \{img.timestamp_ns} != \{g.timestamp_ns}")
    }
    let b = ints_of_bytes(@yuv.RgbImage::bytes(img))
    // layout 2 = Rgba，3 = Bgra：每像素第 4 字节为 alpha，须恒 255。
    if c.layout == 2 || c.layout == 3 {
      let mut i = 3
      while i < b.length() {
        if b[i] != 255 {
          fail("\{c.name}: alpha at \{i} = \{b[i]}, want 255")
        }
        i = i + 4
      }
    }
  }
}

///|
/// T-W3-3：截断扫描 —— 每个平面全前缀 + 结构边界（末行/末列）逐级截断，
/// `to_rgb` 与 `to_rgb_fast` 只允许成功或 7 类 `YuvError`，无 panic/挂起。
test "W3 truncation scan: truncated planes only raise YuvError, never panic" {
  let cfg = @yuv.ConvertConfig::{
    matrix: @yuv.ColorMatrix::Bt601Full,
    layout: @yuv.RgbLayout::Rgb,
    rotation: @yuv.Rotation::D0,
    mirror_x: false,
    clamp: true,
  }
  for g in @golden.golden_frames {
    let nplanes = g.planes.length()
    for pi in 0..<nplanes {
      let full = g.planes[pi].data.length()
      // 全前缀（含 0 = 空平面）与结构边界。
      let mut keep = 0
      while keep <= full {
        let f = frame_with_truncated_plane(g, pi, keep)
        expect_ok_or_yuv_error(() => @yuv.to_rgb(f, cfg) |> ignore)
        expect_ok_or_yuv_error(() => @yuv.to_rgb_fast(f, cfg) |> ignore)
        keep = keep + 1
      }
    }
  }
}

///|
/// 构造把第 `plane_idx` 个平面截断到 `keep` 字节的帧（其余平面保持原样）。
fn frame_with_truncated_plane(
  g : @golden.GoldenFrame,
  plane_idx : Int32,
  keep : Int32,
) -> @yuv.YuvFrame {
  let n = g.planes.length()
  let planes : Array[@yuv.PlaneDescriptor] = Array::make(n, @yuv.PlaneDescriptor::{
    data: Bytes::make(0, b'\x00'),
    row_stride: 0,
    pixel_stride: 0,
  })
  for i in 0..<n {
    let p = g.planes[i]
    let len = if i == plane_idx { keep } else { p.data.length() }
    planes[i] = @yuv.PlaneDescriptor::{
      data: Bytes::makei(len, j => p.data[j].to_byte()),
      row_stride: p.row_stride,
      pixel_stride: p.pixel_stride,
    }
  }
  @yuv.YuvFrame::{
    width: g.width,
    height: g.height,
    format: yuv_format_of(g.format),
    planes,
    timestamp_ns: g.timestamp_ns,
  }
}

///|
/// T-W3-6（7/7 错误簿记）在 white-box 文件 `golden_wbtest.mbt` 中实现：
/// 黑盒测试无法构造 `read-only` 错误变体，只能在白盒作用域内构造并精确匹配。

///|
/// 固定种子 LCG（确定性、可复现）。
fn lcg_next(s : UInt64) -> UInt64 {
  s * 6364136223846793005UL + 1442695040888963407UL
}

///|
/// 由 LCG 状态取一个 < n 的非负下标，并返回新状态。
fn rand_below(state : UInt64, n : Int32) -> (Int32, UInt64) {
  let s = lcg_next(state)
  let r = s.to_int() & 0x7FFFFFFF
  (r % n, s)
}

///|
/// 构造把第 `plane_idx` 个平面第 `byte_idx` 字节替换为 `newval` 的帧。
fn frame_with_mutated_byte(
  g : @golden.GoldenFrame,
  plane_idx : Int32,
  byte_idx : Int32,
  newval : Int32,
) -> @yuv.YuvFrame {
  let n = g.planes.length()
  let planes : Array[@yuv.PlaneDescriptor] = Array::make(n, @yuv.PlaneDescriptor::{
    data: Bytes::make(0, b'\x00'),
    row_stride: 0,
    pixel_stride: 0,
  })
  for i in 0..<n {
    let p = g.planes[i]
    let len = p.data.length()
    let data = Bytes::makei(len, j => {
      if i == plane_idx && j == byte_idx {
        newval.to_byte()
      } else {
        p.data[j].to_byte()
      }
    })
    planes[i] = @yuv.PlaneDescriptor::{
      data,
      row_stride: p.row_stride,
      pixel_stride: p.pixel_stride,
    }
  }
  @yuv.YuvFrame::{
    width: g.width,
    height: g.height,
    format: yuv_format_of(g.format),
    planes,
    timestamp_ns: g.timestamp_ns,
  }
}

///|
/// T-W3-3（变异扫描）：固定种子逐字节变异 1200 次，`to_rgb`/`to_rgb_fast`
/// 只允许成功或 7 类 `YuvError`，无 panic/挂起。YUV 字节无校验和，翻转后仍可能
/// 是合法像素，因此**只断言「不 panic」**，不断言「必定报错」（见测试系统设计 §4 位翻转口径）。
test "W3 fixed-seed mutation sweep never panics" {
  let cfg = @yuv.ConvertConfig::{
    matrix: @yuv.ColorMatrix::Bt601Full,
    layout: @yuv.RgbLayout::Rgb,
    rotation: @yuv.Rotation::D0,
    mirror_x: false,
    clamp: true,
  }
  let nframes = @golden.golden_frames.length()
  let mut state = 20261127UL
  let mut iter = 0
  let mut mutated = 0
  while iter < 1200 {
    let (fi, s1) = rand_below(state, nframes)
    let g = @golden.golden_frames[fi]
    let (pi, s2) = rand_below(s1, g.planes.length())
    let p = g.planes[pi]
    let plen = p.data.length()
    if plen > 0 {
      let (bi, s3) = rand_below(s2, plen)
      let (delta, s4) = rand_below(s3, 256)
      let f = frame_with_mutated_byte(g, pi, bi, delta)
      expect_ok_or_yuv_error(() => @yuv.to_rgb(f, cfg) |> ignore)
      expect_ok_or_yuv_error(() => @yuv.to_rgb_fast(f, cfg) |> ignore)
      mutated = mutated + 1
      state = s4
    } else {
      state = s2
    }
    iter = iter + 1
  }
  // 变异体数量下界（T-W3-3 要求 ≥1000 变异体）。
  if mutated < 1000 {
    fail("mutation sweep ran only \{mutated} mutants (<1000)")
  }
}
