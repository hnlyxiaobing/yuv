// Golden regression corpus（W3 / T-W3-1）。
//
// 本包只含确定性数据：自产帧的原始平面字节 + 手工核算的期望 RGB 字节。
// 刻意不 import `@yuv`，因此 `hnlyxiaobing/yuv` 的 test 目标可以依赖本包
// 而不产生「包循环」。
//
// 期望字节全部为手工核算，并与既有 48 条用例交叉一致（并非由当前实现回填），
// 因此可作为回归契约的独立金标：实现一旦漂移，本包断言即红。
// 登记见 docs/fixture-registry.md（§1 的 FX-11 起的金标条目）。

///|
/// 平面整数数据 + 步长（与 `@yuv.PlaneDescriptor` 同构，但不依赖它）。
pub(all) struct GoldenPlane {
  data : Array[Int32]
  row_stride : Int32
  pixel_stride : Int32
}

///|
/// 确定性自产帧。`format` 用整数编码，避免依赖 `@yuv` 枚举：
/// 0 = Nv21，1 = Nv12，2 = I420，3 = Yuv420888。
pub(all) struct GoldenFrame {
  name : String
  width : Int32
  height : Int32
  format : Int32
  planes : Array[GoldenPlane]
  timestamp_ns : UInt64
}

///|
/// 金标用例：帧名 + 配置 + 期望输出。
/// 配置整数编码：
///   `matrix`   0 = Bt601Limited，1 = Bt601Full，2 = Bt709Limited，3 = Bt709Full；
///   `layout`   0 = Rgb，1 = Bgr，2 = Rgba，3 = Bgra；
///   `rotation` 0 = D0，1 = D90，2 = D180，3 = D270。
pub(all) struct GoldenCase {
  name : String
  frame : String
  matrix : Int32
  layout : Int32
  rotation : Int32
  mirror_x : Bool
  clamp : Bool
  expected_width : Int32
  expected_height : Int32
  expected : Array[Int32]
}

///|
/// 确定性自产帧集：覆盖四格式、紧凑/非紧凑 stride、奇偶与极值尺寸。
/// 取值来自 docs/fixture-registry.md §2 的生成器常量与既有 fixture（FX-01..FX-08）。
pub let golden_frames : Array[GoldenFrame] = [
  // 样本 S：2x2 单对色度，四格式同值（NV21 VU 序 / NV12 UV 序 / I420 / YUV_420_888）。
  {
    name: "s_nv21",
    width: 2,
    height: 2,
    format: 0,
    planes: [
      { data: [180, 200, 220, 240], row_stride: 2, pixel_stride: 1, },
      { data: [150, 100], row_stride: 2, pixel_stride: 2, },
    ],
    timestamp_ns: 42UL,
  },
  {
    name: "s_nv12",
    width: 2,
    height: 2,
    format: 1,
    planes: [
      { data: [180, 200, 220, 240], row_stride: 2, pixel_stride: 1, },
      { data: [100, 150], row_stride: 2, pixel_stride: 2, },
    ],
    timestamp_ns: 42UL,
  },
  {
    name: "s_i420",
    width: 2,
    height: 2,
    format: 2,
    planes: [
      { data: [180, 200, 220, 240], row_stride: 2, pixel_stride: 1, },
      { data: [100], row_stride: 1, pixel_stride: 1, },
      { data: [150], row_stride: 1, pixel_stride: 1, },
    ],
    timestamp_ns: 42UL,
  },
  {
    name: "s_888",
    width: 2,
    height: 2,
    format: 3,
    planes: [
      { data: [180, 200, 220, 240], row_stride: 2, pixel_stride: 1, },
      { data: [100], row_stride: 1, pixel_stride: 1, },
      { data: [150], row_stride: 1, pixel_stride: 1, },
    ],
    timestamp_ns: 42UL,
  },
  // 样本 R：4x2，Y=[10..80]，左半 U=110/V=100、右半 U=140/V=130。
  {
    name: "r_nv21",
    width: 4,
    height: 2,
    format: 0,
    planes: [
      {
        data: [10, 20, 30, 40, 50, 60, 70, 80],
        row_stride: 4,
        pixel_stride: 1,
      },
      { data: [100, 110, 130, 140], row_stride: 4, pixel_stride: 2, },
    ],
    timestamp_ns: 7UL,
  },
  // 样本 R 非紧凑：Y 与色度行跨距 6，填充字节 99 不得被采样读到。
  {
    name: "r_nv21_strided",
    width: 4,
    height: 2,
    format: 0,
    planes: [
      {
        data: [10, 20, 30, 40, 99, 99, 50, 60, 70, 80, 99, 99],
        row_stride: 6,
        pixel_stride: 1,
      },
      { data: [100, 110, 130, 140, 99, 99], row_stride: 6, pixel_stride: 2, },
    ],
    timestamp_ns: 7UL,
  },
  // 样本 R 的 YUV_420_888 非紧凑：U/V 各自 pixel_stride=2、row_stride=6。
  {
    name: "r_888_strided",
    width: 4,
    height: 2,
    format: 3,
    planes: [
      {
        data: [10, 20, 30, 40, 99, 99, 50, 60, 70, 80, 99, 99],
        row_stride: 6,
        pixel_stride: 1,
      },
      { data: [110, 99, 140, 99, 99, 99], row_stride: 6, pixel_stride: 2, },
      { data: [100, 99, 130, 99, 99, 99], row_stride: 6, pixel_stride: 2, },
    ],
    timestamp_ns: 7UL,
  },
  // 饱和/环绕极值帧：Y 全 255 / 全 0，色度极值。
  {
    name: "clamp_hi",
    width: 2,
    height: 2,
    format: 0,
    planes: [
      { data: [255, 255, 255, 255], row_stride: 2, pixel_stride: 1, },
      { data: [255, 0], row_stride: 2, pixel_stride: 2, },
    ],
    timestamp_ns: 0UL,
  },
  {
    name: "clamp_lo",
    width: 2,
    height: 2,
    format: 0,
    planes: [
      { data: [0, 0, 0, 0], row_stride: 2, pixel_stride: 1, },
      { data: [0, 255], row_stride: 2, pixel_stride: 2, },
    ],
    timestamp_ns: 0UL,
  },
  // 奇数尺寸：3x1，色度网格 ceil(3/2)=2 对。
  {
    name: "odd_3x1",
    width: 3,
    height: 1,
    format: 0,
    planes: [
      { data: [90, 128, 180], row_stride: 3, pixel_stride: 1, },
      { data: [90, 240, 200, 60], row_stride: 4, pixel_stride: 2, },
    ],
    timestamp_ns: 0UL,
  },
  // 最小尺寸：1x1。
  {
    name: "one_1x1",
    width: 1,
    height: 1,
    format: 0,
    planes: [
      { data: [200], row_stride: 1, pixel_stride: 1, },
      { data: [150, 100], row_stride: 2, pixel_stride: 2, },
    ],
    timestamp_ns: 5UL,
  },
]

///|
/// 金标用例集：期望字节逐条手工核算（与既有 48 条用例交叉一致）。
pub let golden_cases : Array[GoldenCase] = [
  // —— 四矩阵基准（样本 S，2x2，RGB 布局）——
  {
    name: "s_nv21__bt601full__rgb",
    frame: "s_nv21",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [211, 174, 130, 231, 194, 150, 251, 214, 170, 255, 234, 190],
  },
  {
    name: "s_nv21__bt709full__rgb",
    frame: "s_nv21",
    matrix: 3,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [215, 175, 128, 235, 195, 148, 255, 215, 168, 255, 235, 188],
  },
  {
    name: "s_nv21__bt601limited__rgb",
    frame: "s_nv21",
    matrix: 0,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [226, 184, 134, 249, 207, 158, 255, 231, 181, 255, 254, 204],
  },
  {
    name: "s_nv21__bt709limited__rgb",
    frame: "s_nv21",
    matrix: 2,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [230, 185, 132, 254, 208, 155, 255, 232, 178, 255, 255, 202],
  },
  // —— 四格式同值（同一逻辑帧在 NV21/NV12/I420/YUV_420_888 下输出一致）——
  {
    name: "s_nv12__bt601full__rgb",
    frame: "s_nv12",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [211, 174, 130, 231, 194, 150, 251, 214, 170, 255, 234, 190],
  },
  {
    name: "s_i420__bt601full__rgb",
    frame: "s_i420",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [211, 174, 130, 231, 194, 150, 251, 214, 170, 255, 234, 190],
  },
  {
    name: "s_888__bt601full__rgb",
    frame: "s_888",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [211, 174, 130, 231, 194, 150, 251, 214, 170, 255, 234, 190],
  },
  // —— 非紧凑 stride 与紧凑等价（样本 R）——
  {
    name: "r_nv21__bt601full__rgb",
    frame: "r_nv21",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 4,
    expected_height: 2,
    expected: [
      0, 36, 0, 0, 46, 0, 33, 24, 51, 43, 34, 61, 11, 76, 18, 21, 86, 28, 73, 64,
      91, 83, 74, 101,
    ],
  },
  {
    name: "r_nv21_strided__bt601full__rgb",
    frame: "r_nv21_strided",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 4,
    expected_height: 2,
    expected: [
      0, 36, 0, 0, 46, 0, 33, 24, 51, 43, 34, 61, 11, 76, 18, 21, 86, 28, 73, 64,
      91, 83, 74, 101,
    ],
  },
  {
    name: "r_888_strided__bt601full__rgb",
    frame: "r_888_strided",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 4,
    expected_height: 2,
    expected: [
      0, 36, 0, 0, 46, 0, 33, 24, 51, 43, 34, 61, 11, 76, 18, 21, 86, 28, 73, 64,
      91, 83, 74, 101,
    ],
  },
  // —— clamp 饱和（true）与环绕（false）——
  {
    name: "clamp_hi__bt601limited__clamp",
    frame: "clamp_hi",
    matrix: 0,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [255, 225, 20, 255, 225, 20, 255, 225, 20, 255, 225, 20],
  },
  {
    name: "clamp_lo__bt601limited__clamp",
    frame: "clamp_lo",
    matrix: 0,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [0, 36, 238, 0, 36, 238, 0, 36, 238, 0, 36, 238],
  },
  {
    name: "clamp_hi__bt601limited__wrap",
    frame: "clamp_hi",
    matrix: 0,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: false,
    expected_width: 2,
    expected_height: 2,
    expected: [225, 225, 20, 225, 225, 20, 225, 225, 20, 225, 225, 20],
  },
  {
    name: "clamp_lo__bt601limited__wrap",
    frame: "clamp_lo",
    matrix: 0,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: false,
    expected_width: 2,
    expected_height: 2,
    expected: [33, 36, 238, 33, 36, 238, 33, 36, 238, 33, 36, 238],
  },
  // —— 四布局装箱（样本 S，BT.601 全幅度）——
  {
    name: "s_nv21__bt601full__bgr",
    frame: "s_nv21",
    matrix: 1,
    layout: 1,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [130, 174, 211, 150, 194, 231, 170, 214, 251, 190, 234, 255],
  },
  {
    name: "s_nv21__bt601full__rgba",
    frame: "s_nv21",
    matrix: 1,
    layout: 2,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [
      211, 174, 130, 255, 231, 194, 150, 255, 251, 214, 170, 255, 255, 234, 190,
      255,
    ],
  },
  {
    name: "s_nv21__bt601full__bgra",
    frame: "s_nv21",
    matrix: 1,
    layout: 3,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 2,
    expected: [
      130, 174, 211, 255, 150, 194, 231, 255, 170, 214, 251, 255, 190, 234, 255,
      255,
    ],
  },
  // —— 几何金标（样本 R，四角旋转 + 镜像）——
  {
    name: "r_nv21__d90__rgb",
    frame: "r_nv21",
    matrix: 1,
    layout: 0,
    rotation: 1,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 4,
    expected: [
      11, 76, 18, 0, 36, 0, 21, 86, 28, 0, 46, 0, 73, 64, 91, 33, 24, 51, 83, 74,
      101, 43, 34, 61,
    ],
  },
  {
    name: "r_nv21__d180__rgb",
    frame: "r_nv21",
    matrix: 1,
    layout: 0,
    rotation: 2,
    mirror_x: false,
    clamp: true,
    expected_width: 4,
    expected_height: 2,
    expected: [
      83, 74, 101, 73, 64, 91, 21, 86, 28, 11, 76, 18, 43, 34, 61, 33, 24, 51, 0,
      46, 0, 0, 36, 0,
    ],
  },
  {
    name: "r_nv21__d270__rgb",
    frame: "r_nv21",
    matrix: 1,
    layout: 0,
    rotation: 3,
    mirror_x: false,
    clamp: true,
    expected_width: 2,
    expected_height: 4,
    expected: [
      43, 34, 61, 83, 74, 101, 33, 24, 51, 73, 64, 91, 0, 46, 0, 21, 86, 28, 0, 36,
      0, 11, 76, 18,
    ],
  },
  {
    name: "r_nv21__d0_mirror__rgb",
    frame: "r_nv21",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: true,
    clamp: true,
    expected_width: 4,
    expected_height: 2,
    expected: [
      43, 34, 61, 33, 24, 51, 0, 46, 0, 0, 36, 0, 83, 74, 101, 73, 64, 91, 21, 86,
      28, 11, 76, 18,
    ],
  },
  {
    name: "r_nv21__d90_mirror__rgb",
    frame: "r_nv21",
    matrix: 1,
    layout: 0,
    rotation: 1,
    mirror_x: true,
    clamp: true,
    expected_width: 2,
    expected_height: 4,
    expected: [
      0, 36, 0, 11, 76, 18, 0, 46, 0, 21, 86, 28, 33, 24, 51, 73, 64, 91, 43, 34,
      61, 83, 74, 101,
    ],
  },
  // —— 奇偶与极值尺寸 ——
  {
    name: "odd_3x1__bt601full__rgb",
    frame: "odd_3x1",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 3,
    expected_height: 1,
    expected: [37, 79, 255, 75, 117, 255, 255, 152, 60],
  },
  {
    name: "one_1x1__bt601full__rgb",
    frame: "one_1x1",
    matrix: 1,
    layout: 0,
    rotation: 0,
    mirror_x: false,
    clamp: true,
    expected_width: 1,
    expected_height: 1,
    expected: [231, 194, 150],
  },
]
