# yuv 显式像素忠实转换开发文档

> 建立：2026-11-17 ｜ 状态：**已交付（W1–W5 全部合入，2026-11-27）** ｜ 适用仓库：本仓库（独立自包含）
> 配套文档：[2026-11-17-test-system-design.md](2026-11-17-test-system-design.md)（验收测试 ID `T-W*-*` 出自该文档）
> 本文所有「现状」结论均为 2026-11-17 对本仓库源码的实测核对，非转述历史文档。
> 五门禁 2026-11-17 实跑（开发前基线）：`moon check --deny-warn` 退出 0；`moon build` 退出 0；`moon test` **48/48 通过、0 条 #skip**；`moon fmt --check` 退出 0；`moon info` 后 `git diff --exit-code -- pkg.generated.mbti cmd/main/pkg.generated.mbti` 退出 0（双快照零漂移）。附加复验：`moon test --target native` 显示 48/48、退出 0（工具回报附沙箱策略提示，本轮未复跑，逐字节双目标差分仍未建立）。
>
> 说明：本轮 P1 线索包含仓库外申报材料；其提交数、基准数字与「后续」口径一律按 P4 实测重核，本文只以「仓库外申报口径」泛称记录差异，不假定该材料在本仓库可访问、不回写。
>
> 裁决状态（2026-11-17）：本模块 6 阶段流水线未产生须用户裁决项；按用户确认，SIMD/缩放维持非目标（W5），本轮无代码变更。
>
> **交付状态（2026-11-27 实测）**：W1（漂移清理与自包含）→ W2（错误模型与 trait 完备性）→ W3（golden 与双目标差分，含变异扫描）→ W4（基准门禁稳定化与双目标 CI）→ W5（SIMD/缩放非目标与防火墙声明）全部合入。交付后五门禁实跑：`moon check --deny-warn` 0、`moon build` 0、`moon test` **61/61**（wasm 与 native 各 61/61）、`moon fmt --check` 0、`moon info` 后双快照零 diff；附加 `tools/check-refs.ps1` PASSED、`tools/bench-gate.ps1` PASSED。错误簿记 7/7；零第三方依赖与零二进制入库已复核。

## 0. 现状基线（实测核对，开发前必读）

能力点清单（P1 基准，仓库自足文档 + 公开 API 面核对后确立）：

- F1 四种 YUV 输入格式（NV21/NV12/YUV_420_888/I420）→ 四种 RGB 布局（RGB/BGR/RGBA/BGRA）
- F2 显式 `PlaneDescriptor` 的 `row_stride`/`pixel_stride` 采样（忽略 padding，NV21/NV12 色度 `pixel_stride` 强制 2）
- F3 四种显式色彩矩阵（BT.601/709 × 有限/全幅度），round-half-up 取整，clamp 饱和 / 模 256 环绕双模式
- F4 `to_rgb_fast` Q16.16 定点查表 + 2×2 批量内核（与参考路径循环距离 ≤1 LSB）
- F5 `rotate` D0/D90/D180/D270 与 `mirror_x`；`ConvertConfig` 内几何组合（先旋转、后镜像）
- F6 `RgbImage::{channels, bytes}` 访问器与 `timestamp_ns` 透传
- F7 `YuvError` 7 构造 fail-closed 校验（尺寸/平面数/平面长度/stride/缓冲长度）
- F8 6 项基准与 `tools/bench-gate.ps1` 阈值门禁（脚本层，不属五门禁）
- F9 非目标边界：无 I/O/编解码/缩放/色彩增强/SIMD，不感知相机与模型

非目标清单：不取帧、不编码/解码、不缩放、不做色彩增强、不引入 SIMD 快路径或第三方色彩库、不感知相机或推理模型；跨库帧适配由组合根承担。

### B# 基线事实表

| # | 事实（已实现/缺口/漂移，含细节） | 证据位置（文件+函数/行段） |
|---|---|---|
| B1 | 已实现：公开面 = 4 个顶层 `pub fn`、`YuvError` 7 变体 + `to_repr`、6 个 `pub(all)` 类型、1 个类型别名 `Channels`、1 个 `pub trait FrameConverter`、`RgbImage` 2 个方法；`YuvFormat` 恰为 `Nv21/Nv12/Yuv420888/I420` | `pkg.generated.mbti` L9–97 |
| B2 | 漂移（API 索引/格式口径）：README §3 漏 `YuvError` 7 变体 + `to_repr`、`Channels`、`FrameConverter`；README L13 把第四种格式写成「YV12」，实测为 `Yuv420888`（YV12 实为 I420 的别称，不得与三平面 NDK 格式混写） | README.md L11–46 ↔ `pkg.generated.mbti` L19–28、L76–97 |
| B3 | 已实测：测试 **48/48**（`yuv_test` 29 + `yuv_wbtest` 19），`#skip` 全仓 0 条；native 目标 48/48、退出 0（附沙箱提示，未复跑） | `moon test` / `moon test --target native` 实跑；`grep -c '^test "'` |
| B4 | 已实测：五门禁全绿，双快照 `moon info` 前后无 diff；`cmd/main` 为打印模板，无 CLI 契约 | 2026-11-17 五门禁实跑；目录实测 |
| B5 | 漂移（计数）：提交数易随新提交增长，统一以 `git rev-list --count HEAD` 实测；历史申报口径仅作线索，不回写 | 复验时执行 `git rev-list --count HEAD` |
| B6 | 已实现：零第三方依赖（core + 测试用 bench）；无 `tests/fixtures` 资产（测试为程序化构造）；无模型/二进制入库 | `moon.mod`/`moon.pkg`；目录实测 |
| B7 | 已实现（F1/F2）：4 格式 × 4 布局；4:2:0 色度网格 `ceil(w/2)×ceil(h/2)`（奇数尺寸合法）；`check_plane` 校验 `row_stride/pixel_stride` 并用 Int64 计算所需长度；NV21/NV12 第二平面 `pixel_stride` 强制 ==2；`sample_plane`/`sample_uv` 按 stride 读取 | `convert.mbt` L108–217；`yuv_test.mbt` 非紧凑 stride 用例 |
| B8 | 已实现（F3）：BT.601(0.299/0.114) 与 BT.709(0.2126/0.0722) 系数由 Kr/Kb 推导，有限幅度 `y_off=16,y_scale=255/219,c_scale=255/224`；`round_half_up` 为 0.5 向 +∞；clamp 饱和 / 模 256 环绕 | `convert.mbt` L14–102 |
| B9 | 已实现（F4）：`to_rgb_fast` 以 Q16.16 的 256 项 Y/C 查表 + 4 系数、2×2 色度共享批量展开 + 奇数尾回落标量；定点表按调用构造、无全局可变状态；与参考路径「逐通道循环距离 ≤1 LSB」有 9³ 边界 + 2048 随机采样白盒证据，且紧凑/非紧凑/几何组合/布局各有等价用例 | `fast.mbt` L1–181；`yuv_test.mbt` L670–866；`yuv_wbtest.mbt` L332–470 |
| B10 | 已实现（F5/F6）：顺时针 D0/D90/D180/D270 索引映射正确且 D0 返回新值；四通道输出 alpha 恒 `0xFF`；`mirror_x` 逐行反转；`to_rgb` 几何顺序为「先旋转后镜像」；`timestamp_ns` 透传 | `convert.mbt` L258–328；`yuv.mbt` L121–187、L227–237；`yuv_test.mbt` 几何用例 |
| B11 | 已实现（F7 fail-closed）：`validate_frame` 先尺寸、再平面数、再各平面 stride/长度；`check_rgb_buffer` 要求长度精确等于 `w*h*ch`；大尺寸用 Int64 判定 ≤2^31-1 防回绕；畸形输入报 `YuvError`、无 panic | `convert.mbt` L108–185；`yuv_wbtest.mbt` 错误路径组 |
| B12 | 缺口（死变体）：`UnsupportedFormat` 与 `UnsupportedRotation` 在测试中**零显式变体名断言**；前者因 `YuvFormat` 为封闭四值且全部分派、后者因 `Rotation` 封闭四值全部分派而当前不可达（源码注释明示保留给未来） | `yuv.mbt` L86–94、L193–195；全仓变体名 Grep 仅命中定义处 |
| B13 | 缺口（空 trait）：`FrameConverter` 在快照中公开，但全仓仅有定义、零 `pub impl`/使用点（包内外皆然）；公开面存在不可实施的契约 | `pkg.generated.mbti` L95–97；`yuv.mbt` L103–107；全仓 Grep |
| B14 | 观察（脚本层基准）：`tools/bench-gate.ps1` 含 4 条绝对阈值（nv21 60/30 ms、i420 70/30 ms）+ 2 条快慢比校验，失败即 FAILED（fail-closed）；仓库外申报口径所述 PASSED 数字本轮**未复跑**，且脚本不在五门禁内 | `tools/bench-gate.ps1` L11–35、L71–104；README.md L16 |
| B15 | 漂移（自包含）：`yuv.mbt` 注释引用两个兄弟模块名作为「适配对象」（L54、L228）；本仓库无对应 import，假定外部代码可访问，违反模块自包含约束（仅注释层） | `yuv.mbt` L54、L228 |
| B16 | 漂移（外部口径泛化）：README §2 直接点名两个参考包并称仅抽取公开标准系数、许可未逐文件核验；产出文档须改为泛称「公开标准系数来源」并标 [需联网核实]，不假定这些包在本仓库可访问 | README.md L25、L60；仓库外申报口径（仅作线索） |
| B17 | 口径待调整：README L4 称「唯一说明文档」；本轮 docs 交付后须改为「唯一入口文档」并加索引 | README.md L4 |
| B18 | 「后续」逐项核对：wasm/native 双目标基准纳入 CI、SIMD 级向量化、真机色彩系数确认、异机阈值稳定性复测均未在本仓库留下闭环；仓库内 README 已声明 SIMD 为非目标 | README.md L21、L58–61；仓库外申报口径（仅作线索） |
| B19 | 观察（无 fixture）：零 `#skip`、零 file fixture，全部测试为程序化构造；不存在死 fixture 资产与登记文件缺失问题（与 B14 的脚本层基准不同） | 目录实测 + 全仓 Grep |

F# → B# 覆盖：F1→B1/B7；F2→B7；F3→B8；F4→B9；F5→B10；F6→B1/B10；F7→B11/B12；F8→B14；F9→B6/B18。

**对历史口径的修正**（以 2026-11-17 实测为准）：

1. 提交数：不固定易漂移数字，统一以 `git rev-list --count HEAD` 实测为准（B5；不回写仓库外材料）。
2. 48/48 测试、零 `#skip`、7 变体、零依赖、双快照无漂移均实测成立（B3/B4/B6）。
3. README 第四种格式写「YV12」与快照 `Yuv420888` 不符（B2），须修正为三平面 NDK 格式名。
4. README API 索引漏错误变体、类型别名与 trait（B2）。
5. 新登记两处契约空转：`UnsupportedFormat`/`UnsupportedRotation` 零用例（B12）、`FrameConverter` 零实现（B13）。
6. 基准 PASSED 数字属脚本层且本轮未复跑（B14）；不得把仓库外历史数字写成当前实测。
7. 源码注释存在兄弟模块引用（B15）；README 点名外部参考包（B16）。

## 1. 硬约束（每个工作包都必须满足）

1. API 冻结：`pkg.generated.mbti`（含 `cmd/main` 快照）为冻结基线，只允许纯加法；禁止给 6 个 `pub(all)` 值类型加字段；禁止新增错误变体（`YuvError` 7 变体冻结，破坏性需求走 ADR+用户裁决+CHANGELOG+主版本四件例外）；校验失败复用既有变体；语义变更走新函数新类型防火墙（W5 及未来扩展）。
2. 加法三件套：快照随源码同提交且 diff 纯加法 + `docs/CHANGELOG.md` 登记 + CI 快照门禁绿。
3. 依赖不动：零第三方依赖；工具链按 CI 锁定；`FrameConverter` 若要落地，只能以 `pub impl` 纯加法实现，不改 trait 方法集。
4. 许可红线：公开标准系数不产生入库义务；参考包原文未逐文件核验前不进入分发产物，文档只用泛称并标 [需联网核实]；不引入任何第三方色彩库或二进制。
5. 五门禁全绿才可合入；`#skip`/SKIPPED/退出码 78 不得写成通过；基准脚本失败即 FAILED，不计入门禁通过数。
6. 边界不变量：不取帧、不编码/解码、不缩放、不做色彩增强、不引入 SIMD；显式矩阵/stride 参数不得被隐式默认值替代；定点快路径与浮点参考的 ≤1 LSB 契约冻结，容差不放宽。
7. 文档自包含：本文、配套文档、代码注释、帮助文本与脚本不得引用工作区路径或兄弟模块符号（B15/B16 为现存违例，W1 清理）。

## 2. 业界对标摘要（P2 结论，证据三级标注）

**渠道与限定**：2026-11-17 经公开 web 渠道（mooncakes 包页/公开文档仓库、crates.io/docs.rs/lib.rs、搜索引擎）调研；mooncakes 站内搜索此前实测 422/SPA 无法穷举，本轮只核验命中的公开包页，不冒充已穷举。「未见同类」限定为：**MoonBit 语言 + 「独立帧级 4 格式 × 4 布局 + 显式 stride/矩阵 + 定点快路径 + 7 类错误」组合语义 + 2026-11-17 时点 + 上述公开渠道**。

| 能力（F#） | 本模块（B# 实测） | libyuv（C/C++） | Rust `yuv` crate | libyuv Rust 绑定 | MoonBit 生态 AV1 转换函数 | MoonBit 生态 GIF 色彩空间工具 |
|---|---|---|---|---|---|---|
| F1 四格式→四布局 | ✓ 4 格式 × 4 布局（B7） | ✓ 更广（244 函数级） | ✓ 多模型多布局 | ✓ 依赖上游 244 函数 | ◐ 仅 AV1 平面 YUV420→RGBA | ✗ 单像素 RGB↔YUV |
| F2 非紧凑 stride | ✓ `row_stride/pixel_stride` 显式（B7） | ✓ stride 参数 | ✓ stride 参数 | ✓ 上游 stride | ◐ `Array[Byte]` 平面，无 stride | ✗ 无平面概念 |
| F3 显式矩阵/幅度/clamp | ✓ 601/709 × 有限/全 + 双装箱模式（B8） | ✓ 全量 CICP | ✓ `YuvRange`/`YuvStandardMatrix` | ✓ 上游 | ◐ range + matrix_coefficients，拒绝未指定元数据 | ✗ 固定近似系数 |
| F4 定点快路径 | ✓ Q16.16 + 2×2 批量，≤1 LSB（B9） | ◐ C 层 SIMD | ✓ AVX/NEON/WASM simd128 运行时分派 | ◐ 上游 SIMD | ✗ 整数矩阵，无 SIMD | ✗ 整数近似 |
| F5 旋转/镜像 | ✓ D0/D90/D180/D270 + 镜像（B10） | ✓ 0/90/180/270 + 镜像 | ✗ 需外部组合 | ✓ 上游 rotate/mirror | ✗ 无 | ✗ 无 |
| F6 帧值类型/时间戳 | ✓ `RgbImage` 纯值 + `timestamp_ns` 透传（B10） | ✗ 裸缓冲 | ✗ 裸缓冲 | ✗ 裸缓冲 | ◐ 自有 Image 类型 | ✗ 像素值类型 |
| F7 错误 fail-closed | ✓ 7 变体 + 全路径校验（B11/B12） | ◐ C 返回值 | ◐ `Result`/panic 边界 | ◐ Rust Result | ◐ `Image?` + 拒绝畸形平面长度 | ◐ clamp，不报错 |
| F8 性能门禁脚本 | ✓ 4 阈值 + 2 比值校验（B14） | n/a | ◐ 上游 CI 基准 | n/a | n/a | n/a |

- 证据等级：MoonBit 生态两例（AV1 平面 YUV→RGBA 的 range/matrix 参数与畸形拒绝、GIF 的单像素 RGB↔YUV 近似）[仅据本轮公开包页核验]（版本/维护状态 [需联网核实]）；libyuv 的 244 函数、旋转/镜像、Android 支持 [仅据本轮 crates.io/lib.rs 包页核验]；Rust `yuv` crate 的 SIMD 分派与多模型支持 [仅据本轮包页核验]（下载量/版本为易变事实 [需联网核实]）；BT.601/709 标准系数 [已知常识]。本模块全部列来自 2026-11-17 源码实测 [仅据本项目文档]。
- 最接近 1–3 名与重叠度：**Rust `yuv` crate**（重叠最高：stride + range/matrix + 多布局 + SIMD；但它是转换函数集，无帧值类型/几何/错误模型）；**libyuv 及其绑定**（格式与几何最全，但 C/C++ 构建与许可分发成本高）；**MoonBit 生态 AV1 转换函数**（同语言且显式 range/matrix，但绑定在编解码路径内，非独立帧库）。
- 差异化判断：本模块是「**显式参数是契约**」的独立叶子库：所有矩阵/stride/几何都显式传入，结果是无句柄纯值；定点快路径以纯整数查表达到 ≤1 LSB 且可在 wasm 上复现。组合语义（MoonBit + 4×4 显式参数 + 定点等价 + 7 类错误）在调研渠道内未见同类。
- 缺失能力清单：已声明非目标 = SIMD、缩放、色彩增强、编解码、相机/模型感知；真缺口 = README 格式/索引漂移（B2）、死变体（B12）、空 trait（B13）、基准未复跑（B14）。

## 3. 边界裁决（P3 结论）

**本质职责（一句话）**：把 4:2:0 YUV 帧的字节平面按显式 stride、色彩矩阵与几何参数**忠实转成 RGB 字节值**——只回答「每个像素应该是什么颜色、输入能否安全读取」，永不回答「帧从哪来、给谁用、怎么编码或缩放」。

**边界判据**：是否停留在「纯值输入 → 纯值字节输出 + 可判定错误」且零 I/O、零平台依赖、参数全显式。满足者界内；需要相机、编解码、缩放、增强、SIMD 调度者界外。

| 灰区 | 判据结论 | 裁决 | 落点（W#） |
|---|---|---|---|
| G1 `to_rgb_fast` 定点路径 vs 浮点参考 | 界内实现优化（无 SIMD、无状态） | 冻结 ≤1 LSB 循环距离与几何/装箱一致性；差异只在新函数内演进 | W3 |
| G2 `rotate`/`mirror_x` 独立工具 | 界内：仍是像素值重排；缩放/增强界外 | 冻结四角枚举与索引律；缩放需求走新函数新类型防火墙 | W3、W5 |
| G3 `FrameConverter` trait 空转 | 界内公开面一致性问题 | 不删 trait（冻结）；以 `pub impl FrameConverter for YuvFrame` 纯加法落地，旧函数零改 | W2 |
| G4 两个不可达错误变体 | 界内错误模型一致性 | 不删变体（冻结）；补构造级白盒用例并登记「预留」语义；未来新格式/旋转由新入口触发 | W2 |
| G5 基准脚本与阈值 | 界内验证资产、非五门禁 | 冻结 fail-closed 语义；历史数字不采信；双目标 CI 化为可选 job | W4 |
| G6 参考包系数来源 | 界外许可事实 | 用泛称 + [需联网核实]，不写外部包路径、不假定可访问 | W1 |
| G7 源码注释跨模块引用 | 界内（自包含违约，非能力） | 纯注释修复，归属声明「跨库适配由组合根承担」 | W1 |

## 4. 工作包总览

| 包 | 名称 | 优先级 | 规模(S/M/L/XL) | API 影响 | 对应缺口(B#) |
|---|---|---|---|---|---|
| W1 | 漂移清理与自包含 | P0 | S | 无（文档/注释） | B2、B5、B15、B16、B17 |
| W2 | 错误模型与 trait 完备性 | P0 | S | 加法：`pub impl FrameConverter for YuvFrame`（零新变体） | B12、B13 |
| W3 | 数值/几何 golden 与双目标差分 | P1 | M | 无（测试/脚本层） | B3、B7–B11、B19 |
| W4 | 基准门禁稳定化与双目标 CI 化 | P2 | M | 无（脚本/CI 层） | B14、B18 |
| W5 | SIMD/缩放非目标复核与防火墙声明 | P3 | S | 无（裁决若需扩展则纯加法） | B18、G2/G5 |

## 5. 工作包详细设计

### W1 漂移清理与自包含（P0/S）

**目标**：消除 B2/B15/B16/B17 漂移；B5 提交数差异仅登记。
**非目标**：不改任何 `.mbt` 逻辑；不引入第三方包；不改公开面。
**新增 API**：无。
**实现要点**：
- README §1 第四格式改为 `Yuv420888`（NDK 三平面）；§3 索引补 `YuvError` 7 变体、`to_repr`、`Channels`、`FrameConverter`；§2 中两个参考包改为「公开标准系数来源」泛称并标 [需联网核实]；L4「唯一说明文档」改为「唯一入口文档」并加 docs 索引。
- `yuv.mbt` L54/L228 注释删除兄弟模块名，改为「同名值类型由组合根适配」自足表述。
- 新建 `docs/CHANGELOG.md` 登记 W1（新增 pub=无 / diff 空 / 增量 0），注明仓库外申报口径不回写。
**验收**：T-W1-1 引用实存性扫描零失效；T-W1-2 README 索引 → mbti 快照单向检查；T-W1-3 五门禁绿 + 双快照 diff 空；T-W1-4 CHANGELOG 建立并登记。

### W2 错误模型与 trait 完备性（P0/S）

**目标**：关闭 B12（两死变体零用例）与 B13（公开 trait 零实现），使公开面可实施、错误簿记完整 7/7。
**非目标**：不删任何变体或 trait；不改 trait 方法集；不改 `to_rgb` 语义。
**新增 API（mbti 草案，纯加法）**：

```text
pub impl FrameConverter for YuvFrame
```

**实现要点**：在 `yuv.mbt` 新增 `pub impl FrameConverter for YuvFrame with fn to_rgb(self, config) { to_rgb(self, config) }`（委托既有纯函数，输出逐字节一致）；`UnsupportedFormat`/`UnsupportedRotation` 在包内白盒测试以构造级断言覆盖（与既有死变体先例一致），并在注释/文档登记「当前封闭枚举下不可达，为未来开放取值预留」；错误簿记由 5/7 提升至 7/7；快照 diff 仅 +1 行 impl 声明，CHANGELOG 登记。
**验收**：T-W2-1 两死变体构造级显式断言各 ≥1；T-W2-2 `FrameConverter`  impl 与 `to_rgb` 在既有语料逐字节一致；T-W2-3 旧 48 用例零改动全绿（防火墙）；T-W2-4 快照 diff 纯加法、错误变体仍 7 个。

### W3 数值/几何 golden 与双目标差分（P1/M）

**目标**：把 48 条断言升级为可回归契约：4 格式 × 4 布局 × 4 矩阵 × 2 装箱模式的数值 golden、非紧凑 stride 采样、旋转/镜像索引律、快慢路径 ≤1 LSB 全边界、wasm/native 逐字节差分（B3/B7–B11）。
**非目标**：不改任何 pub API；不放宽 ≤1 LSB 契约；不引入 SIMD 或第三方色彩库。
**新增 API**：无。
**实现要点**：
- `tests/golden/`（确定性自产帧 builder）覆盖紧凑与非紧凑 stride（含奇偶尺寸与 padding）、NV21/NV12 色度序（VU/UV）、I420/YUV_420_888 三平面、四矩阵四布局与 clamp/wrap 组合。
- 性质：同输入双次输出逐字节相等；`rotate(D90)` 后再 `rotate(D270)`（及四角组合）回到原像素；`mirror_x` 幂等；四通道 alpha 恒 `0xFF`；快慢路径循环距离 ≤1 LSB（9³ 边界 + ≥1000 固定种子变异）；`to_rgb` 与 `to_rgb_fast` 在旋转+镜像组合下输出对齐。
- 截断扫描：每个帧平面全前缀 + 结构边界（最后一行/最后一列），只允许 7 类 `YuvError`，无 panic/挂起。
- 双目标：同一 builder 在 wasm/native 各跑一次，值输出逐字节 diff=0；若浮点边界出现差异，先定位再定容差口径并写入测试文档，不静默放宽。
**验收**：T-W3-1 golden 入库且被测试真实读取；T-W3-2 数值/stride 性质全绿；T-W3-3 截断+变异扫描无 panic；T-W3-4 wasm/native 值输出 diff=0；T-W3-5 旧 48 用例零改动全绿（防火墙）；T-W3-6 7/7 错误簿记门禁化。

### W4 基准门禁稳定化与双目标 CI 化（P2/M）

**目标**：把 `tools/bench-gate.ps1` 的 4 绝对阈值 + 2 比值校验纳入可复验流程，并把「wasm/native 双目标基准」从「后续」转为可选 job（B14/B18）。
**非目标**：不改阈值数字而不给依据；不把基准结果计入五门禁通过数；不引入外部依赖。
**新增 API**：无。
**实现要点**：脚本输出结构化报告（命令+日期+工具链版本+各基准 ms+阈值+比值+PASS/FAIL）；缺失基准名或解析失败即 fail-closed；阈值调整须附异机复测记录并在 CHANGELOG 登记；CI 增加 `continue-on-error` 的双目标基准 job，缺工具链显式 SKIPPED；本轮 README 中仓库外历史 PASSED 数字改为「历史口径，未在本仓库复跑」。
**验收**：T-W4-1 基准报告字段齐全且缺失项 fail-closed；T-W4-2 双目标基准脚本 job 可跳过且不冒充通过；T-W4-3 阈值变更有复测记录与 CHANGELOG 登记。

### W5 SIMD/缩放非目标复核与防火墙声明（P3/S）

**目标**：把 SIMD 与缩放/色彩增强的边界结论固化为"非目标 + 新函数防火墙"声明（G2/G5/B18）。
**非目标**：本轮不实现 SIMD/缩放；不引入第三方库；不改当前任何输出。
**新增 API**：无（若未来用户裁决扩展，走 `to_rgb_scaled` 等新函数新类型，纯加法）。
**实现要点**：README §1/§2 明确 SIMD 与缩放为非目标、属未来可选新入口；测试文档 R/L3 层保持「未实现」；任何后续扩展必须附逐字节防火墙回归与快照纯加法门禁。
**验收**：T-W5-1 README 非目标声明落盘；T-W5-2 测试文档对应行保持未实现；T-W5-3 无第三方依赖与零二进制入库复核。

## 6. 里程碑与合入顺序

```text
M0（第1日）   W1 漂移清理 + W2 错误/trait 完备性（零风险 + 公开面补齐）
M1            W3 数值/几何 golden 与双目标差分（高价值低成本）
M2            W4 基准门禁稳定化与双目标 CI 化
M3            W5 非目标复核与防火墙声明
```

排序判据：先零风险文档与公开面补齐、再测试资产、最后基准与非目标声明；每包独立提交、独立过五门禁。本模块无安全敏感大工程或须裁决项。

## 7. 簿记与变更管理

- `docs/CHANGELOG.md`：每包登记「日期/工作包/新增 pub 声明/快照 diff 结论/测试增量」；W2 的 impl 为唯一计划内加法。
- README §3 索引随 `moon info` 快照同步（含错误变体、类型别名、trait），禁手编 mbti。
- 提交数、基准历史 PASSED 数字以本仓库实测为准；仓库外申报口径与本仓库不一致时不反向回写。
- 7 错误变体、trait 方法集、≤1 LSB 契约变更均属破坏性需求，须走四件例外流程；本轮所有 W# 零新增错误变体。
- 双目标差分或基准阈值的任何调整须附复测记录，不得静默放宽。

## 8. 完成定义（DoD，逐包勾选）

> 2026-11-27 交付复核：以下各项均已勾选（证据见 `docs/CHANGELOG.md` 各 W# 行与验收对照）。

- [x] 新增 API 与 mbti 草案一致（偏差回写本文）；零新增错误变体
- [x] 快照 diff 纯加法（或空），CHANGELOG 已登记
- [x] `T-W*-*` 验收全绿；`#skip` 显式标注原因、不计通过
- [x] 五门禁全绿；无 CLI 契约意外引入
- [x] 防火墙回归：新包合入后旧 API 在既有语料上输出逐字节不变、旧用例零改动全绿
- [x] 畸形平面/尺寸/stride 无 panic、无越界、内存有界
- [x] 零新第三方依赖；零许可不明二进制入库
- [x] README 能力/非目标/索引同步；本文状态行更新「已交付+日期」
- [x] 自包含扫描：docs + 代码注释 + 帮助文本 + 脚本无工作区路径与兄弟模块符号引用

## 9. 风险登记

| 风险 | 等级 | 缓解 |
|---|---|---|
| 定点快路径与浮点参考在跨目标出现 >1 LSB | 中 | W3 全边界扫描 + 双目标逐字节差分；容差不放宽，差异先定位 |
| `FrameConverter` impl 与 `to_rgb` 语义分叉 | 低 | W2 强制委托既有函数 + 逐字节回归 |
| 死变体补测试被误读为「功能已开放」 | 低 | 白盒构造级断言 + 文档明确「预留、当前不可达」 |
| 基准阈值随机器漂移造成假绿/假红 | 中 | W4 结构化报告 + 异机复测记录；基准不计入五门禁 |
| 参考包许可事实未核验被误写为已确认 | 中 | W1 泛称 + [需联网核实]，不写包路径、不回写仓库外材料 |
| 仓库外申报口径继续被当作事实 | 中 | §0 集中登记修正；产出文档只用泛称 |
