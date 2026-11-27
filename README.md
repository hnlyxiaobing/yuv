# yuv · YUV↔RGB 转换

> 独立发布单元 ｜ L3 感知绑定 ｜ `preferred_target = wasm` ｜ Apache-2.0
> 状态：`moon test` **61/61** 通过（2026-11-27 本机实测，wasm/native 双目标各 61/61）；本文件是本仓库**唯一入口文档**（其余文档见 §7 索引）。
> 公开 API 以 `pkg.generated.mbti` 为准（由 `moon info` 生成，禁手工编辑）；加法性变更须登记簿记 + 快照审阅 + 快照门禁。

## 1. 定位与边界

纯计算地把四种 YUV 布局转成 RGB，并提供旋转、镜像与定点快路径。

**能力**

- NV21 / NV12 / Yuv420888 / I420 → RGB / BGR / RGBA / BGRA；显式 `row_stride` / `pixel_stride` / 色彩矩阵 / clamp / 几何，无隐式假设
- `to_rgb`（浮点参考路径）与 `to_rgb_fast`（Q16.16 定点查表 + 2×2 批量内核），逐通道循环距离 ≤1 LSB
- `rotate`（D0/D90/D180/D270）/ `mirror_x` 与 `RgbImage::{channels,bytes}`
- `YuvError` 7 变体 fail-closed 校验（尺寸 / 平面数 / 平面长度 / stride / 缓冲长度）
- `tools/bench-gate.ps1` 阈值门禁（脚本层，不属五门禁）

**非目标**

- 不做编解码、不做缩放（如 `to_rgb_scaled`）与色彩增强，不感知相机或模型
- 不引入 SIMD 快路径（MoonBit 不暴露 SIMD 指令，现以 Q16.16 定点 + 256 项查表 + 2×2 批量/展开等效实现）或第三方色彩库
- 上述边界为本轮**冻结结论**：若未来用户裁决扩展，一律走「新函数 + 新类型」纯加法入口
  （例如新增 `to_rgb_scaled`，不改既有 `to_rgb` / `to_rgb_fast` 语义与输出），且必须同提交附
  **逐字节防火墙回归**（既有用例零改动全绿）与**快照纯加法门禁**（`pkg.generated.mbti` 仅新增声明、无删改）。
  缩放、增强、相机、编解码、模型感知永在界外。

## 2. 关键设计决策（本仓库自足记录）

- 公开标准系数来源（BT.601 / BT.709 的 Kr、Kb）并自行推导全部转换系数，不纳入任何第三方代码 [需联网核实]：参照实现的许可原文未逐文件核验，核验前不进入分发产物。
- 所有参数（色彩矩阵、stride、`pixel_stride`、几何、clamp）显式传入；NV21/NV12 色度 `pixel_stride` 强制等于 2。
- `to_rgb_fast` 与 bench 阈值门禁均为 R4 后加法性落地，早期「bench 未引入」的表述已作废。
- 跨库帧适配（各库同名值类型之间的轻量转换）由组合根承担；本库只认自己的 `YuvFrame` / `RgbImage`。
- 几何（`rotate` / `mirror_x`）属界内像素重排，冻结四角枚举与索引律；**缩放不属几何**，走「新函数防火墙」（G2）。
- SIMD 向量化、缩放、色彩增强冻结为非目标（G2/G5/B18），本轮无代码变更；基准脚本与阈值属验证资产、
  不计入五门禁，历史毫秒数不采信（见 §5）。

## 3. 公开 API 索引（`pkg.generated.mbti` 的 `pub` 声明行逐条对应；完整字段见快照）

```text
pub fn mirror_x(RgbImage) -> RgbImage raise YuvError
pub fn rotate(RgbImage, Rotation) -> RgbImage raise YuvError
pub fn to_rgb(YuvFrame, ConvertConfig) -> RgbImage raise YuvError
pub fn to_rgb_fast(YuvFrame, ConvertConfig) -> RgbImage raise YuvError
pub suberror YuvError {
  InvalidDimensions(Int32, Int32)
  PlaneCountMismatch(Int32, Int32)
  PlaneTooSmall(Int32, Int32)
  UnsupportedFormat(String)
  UnsupportedRotation(String)
  StrideMismatch(String)
  BufferSizeMismatch(Int32, Int32)
}
pub fn YuvError::to_repr(Self) -> @debug.Repr
pub(all) enum ColorMatrix {
pub(all) struct ConvertConfig {
pub(all) struct PlaneDescriptor {
pub(all) struct RgbImage {
pub fn RgbImage::bytes(Self) -> Bytes
pub fn RgbImage::channels(Self) -> Int32
pub(all) enum RgbLayout {
pub(all) enum Rotation {
pub(all) enum YuvFormat {
pub(all) struct YuvFrame {
pub type Channels = Int32
pub trait FrameConverter {
  fn to_rgb(Self, ConvertConfig) -> RgbImage raise YuvError
}
```

索引纪律：本段与 `pkg.generated.mbti` 的关系由 `tools/check-refs.ps1`（T-W1-2）执行 **README → 快照单向检查**（README 中每个索引声明均须在快照找到），不做快照 → README 的反向集合比较，因此不声称两侧逐条完全一致；
字段明细一律看快照，快照不接受手工编辑。

## 4. 依赖、平台与许可

零第三方依赖（仅 moonbitlang/core/bench，仅测试用）；`preferred_target = wasm`；Apache-2.0。

## 5. 命令行与验证

- 本库无 CLI；`cmd/main` 为打印模板，无 L4 CLI 契约。
- 五门禁：`moon check --deny-warn` → `moon build` → `moon test` → `moon fmt --check` → `moon info` 后
  `pkg.generated.mbti` 与 `cmd/main/pkg.generated.mbti` 零 diff。
- 本仓库为独立 Git 仓库，文档与 CI 均自包含，不依赖工作区其他目录。
- 附加脚本（非门禁）：`tools/bench-gate.ps1`（结构化报告 + 阈值 fail-closed）、`tools/check-refs.ps1`（引用实存性 + README 索引 → 快照单向检查）。
- 基准口径：阈值与历史毫秒数为 **2026-11-09 某宿主历史口径，未在本仓库外复跑**；基准属脚本层/CI 可选 job，
  一律**不计入五门禁通过数**。CI 另有 `continue-on-error` 的 wasm/native 双目标基准 job，缺工具链时显式 `SKIPPED`，不冒充通过。
  当前宿主较标定宿主慢约 2.4–3 倍且噪声大（复测记录见 `docs/CHANGELOG.md` W4 补记），故在本机 `tools/bench-gate.ps1`
  出现 FAIL 属**宿主噪声**而非回归，**阈值刻意保持不变**（不得静默放宽）。

## 6. 风险与未决

- 公开标准系数来源的许可原文未逐文件核验 [需联网核实]，核验前不进入分发产物。
- SIMD 快路径与缩放/色彩增强仍属后续可选新入口，未排期；扩展须走「新函数新类型 + 逐字节防火墙回归」。
- `UnsupportedFormat` / `UnsupportedRotation` 在封闭枚举下当前不可达，仅为未来开放取值预留（测试以构造级断言覆盖其语义）。

## 7. 文档索引

| 文档 | 内容 |
|---|---|
| [docs/2026-11-17-explicit-pixel-fidelity-dev-plan.md](docs/2026-11-17-explicit-pixel-fidelity-dev-plan.md) | 开发计划：能力点 F1–F9、基线事实 B#、工作包 W1–W5、验收 `T-W*-*`、DoD |
| [docs/2026-11-17-test-system-design.md](docs/2026-11-17-test-system-design.md) | 测试系统设计：断言 A1–A8、分层 L0–L5、覆盖矩阵 |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | 包簿记：每包新增 pub / 快照结论 / 测试增量 / 门禁状态 |
| [docs/fixture-registry.md](docs/fixture-registry.md) | fixture 与测试语料注册表（来源 / 常量 / 种子 / 哈希 / 许可） |
