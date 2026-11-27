# CHANGELOG

本文件登记每个工作包（`W#`）的合入记录：**日期 / 工作包 / 新增 pub 声明 / 快照 diff 结论 / 测试增量 / 门禁状态**。
口径来源：[开发计划](2026-11-17-explicit-pixel-fidelity-dev-plan.md) §7（簿记与变更管理）。

计数纪律（[测试系统设计](2026-11-17-test-system-design.md) §6.4、§10）：

- 「通过」= 命令 + 日期 + `Total tests: N, passed: N` 实测；`#skip` / SKIPPED 永不进入通过计数，单列。
- 门禁状态只写实跑结论；未实跑的一律写「未实跑」，不写「预期通过」。
- 基准（`tools/bench-gate.ps1`）属脚本层，不进五门禁通过数。
- 仓库外申报口径与本仓库实测不一致时不反向回写（见开发计划 §0 修正表）。

## 记录表

| 日期 | 工作包 | 新增 pub 声明 | 快照 diff | 测试增量 | 门禁状态 | 备注 |
|---|---|---|---|---|---|---|
| 2026-11-27 | M0 基线复测与工具链漂移修复 | 无 | 空 | 0（48/48） | Gate1 由红转绿；见下方 M0 行 | 工具链 0.1.20261119 起 `Bytes::new` 已废弃 |
| 2026-11-27 | W1 漂移清理与自包含 | 无 | 空 | 0（48/48） | 见 W1 行 | 见 W1 行 | — |
| 2026-11-27 | W2 错误模型与 trait 完备性 | `pub impl FrameConverter for YuvFrame` | +1 行（纯加法） | +3（51/51） | 见 W2 行 | 错误簿记 5/7→7/7 | — |
| 2026-11-27 | W3 数值/几何 golden 与双目标差分 | 无（仅新增测试支持子包 `tests/golden`） | root 空 | +10（61/61） | 见 W3 行 | FX-11/FX-12 入库；wasm/native 均 61/61；含 1200 变异扫描 | — |
| 2026-11-27 | W4 基准门禁稳定化与双目标 CI 化 | 无 | 空 | 0（61/61） | 见 W4 行 | 阈值不变；结构化报告 + 可选双目标 job | — |
| 2026-11-27 | W5 SIMD/缩放非目标复核与防火墙声明 | 无 | 空 | 0（61/61） | 见 W5 行 | 零第三方依赖 / 零二进制入库复核通过 | — |

### 2026-11-27 · M0 基线复测与工具链漂移修复（零风险）

**实测基线（2026-11-27，本机）**

- 工具链：`moon 0.1.20261119 (738607b 2026-11-19)`。
- `git rev-list --count HEAD` = 16（计划 B5 记录 14；后续为 docs/CI 提交，非能力包）。
- `moon test` 48/48；`moon check --deny-warn` **红**（`Bytes::new` 废弃 ×2）；`moon build` 绿；`moon fmt --check` 绿；
  `moon info` 后双快照 diff 空；`moon test --target native` 48/48（本机复跑）。
- 计划 §0 的 B# 事实逐项复测仍成立，除 B3/B5 的时间戳与版本口径；新增两处计划未登记的漂移（记为 B20/B21）。

**本轮修复（两项，均为缺陷修复而非能力变更）**

1. B20 · `yuv_wbtest.mbt` 两处 `Bytes::new(0)` 改写为 `Bytes::make(0, b'\x00')`（当前工具链建议形式）。
   Gate 1（`moon check --deny-warn`）由此转绿。无 pub 面变化、无快照变化。
2. B21 · `yuv_bench_test.mbt` 几何基准的种子帧把抛错函数 `@yuv.to_rgb_fast(...)` 当作总值使用（当前工具链拒绝编译；
   其 `catch` 分支形态在运行期还会吞掉成功值）。改为 `try ... noraise` 显式取成功值 + `zero_image` 兜底。
   修复前 `moon bench` 整轮 panic（几何基准名全部缺失，bench 阈值门禁 fail-closed 报红）；
   修复后 `moon bench --target wasm` 3/3 基准块通过、6/6 基准名齐全，`tools/bench-gate.ps1` 实跑 **PASSED**。

**门禁状态（2026-11-27 本机实跑）**

- Gate 1 `moon check --deny-warn`：绿。Gate 2 `moon build`：绿。Gate 3 `moon test`：48/48。
- Gate 4 `moon fmt --check`：绿。Gate 5 快照：`moon info` 后 `pkg.generated.mbti` + `cmd/main/pkg.generated.mbti` 零 diff。
- 附加（非门禁）：`tools/bench-gate.ps1` PASSED（6/6 基准名在阈值内，快路径 ≤ 参考路径）。

### 2026-11-27 · W1 漂移清理与自包含（P0/S）

**目标**：消除 B2/B15/B16/B17 漂移；B5 提交数差异仅登记。**非目标**：不改任何 `.mbt` 逻辑、不引入第三方包、不改公开面。

**实现要点（对应计划 W1）**

- README §1 第四格式改为 `Yuv420888`（NDK 三平面）——原文误写 `YV12`（B2）；§3 索引补 `YuvError` 7 变体、`to_repr`、`Channels`、`FrameConverter`；
  §2 两个参考包改为「公开标准系数来源」泛称并标 [需联网核实]（B15/B16/B17 涉及仓库外符号名）；「唯一说明文档」改为「唯一入口文档」并加 docs 索引。
- `yuv.mbt` L54/L64/L228 注释删除兄弟模块名，改为「同名值类型由组合根适配」自足表述（B15/B16）。
- 新建 `docs/CHANGELOG.md`（本文件）登记 W1（新增 pub=无 / diff 空 / 增量 0），注明仓库外申报口径不回写。
- 新建 `docs/fixture-registry.md` 登记既有语料 FX-01..FX-10，并提前占位 W3 规划语料（见该文件 §6 D1）。
- 新建 `tools/check-refs.ps1` 实现 T-W1-1（引用实存性扫描）+ T-W1-2（README 索引 → mbti 快照单向检查），沿用仓库既有 PowerShell 脚本惯例，零第三方依赖。

**验收对照（W1）**

- T-W1-1 引用实存性扫描零失效：`tools/check-refs.ps1` 实跑 **PASSED**（见下方命令）。
- T-W1-2 README 索引 → mbti 快照单向检查：同上脚本核对 PASSED；不做反向集合比较，不声称双向逐条一致。
- T-W1-3 五门禁绿 + 双快照 diff 空：见门禁状态（本机实跑）。
- T-W1-4 CHANGELOG 建立并登记：本文件。

**门禁状态（2026-11-27 本机实跑）**

- Gate 1 `moon check --deny-warn`：绿。Gate 2 `moon build`：绿。Gate 3 `moon test`：48/48。
- Gate 4 `moon fmt --check`：绿。Gate 5 快照：`moon info` 后双快照零 diff。
- 附加（非门禁）：`tools/bench-gate.ps1` PASSED；`tools/check-refs.ps1` PASSED。

### 2026-11-27 · W2 错误模型与 trait 完备性（P0/S）

**目标**：关闭 B12（两死变体零用例）与 B13（公开 trait 零实现）。**非目标**：不删任何变体或 trait；不改 trait 方法集；不改 `to_rgb` 语义。

**实现要点（对应计划 W2）**

- `yuv.mbt` 新增 `pub impl FrameConverter for YuvFrame with fn to_rgb(self, config) { to_rgb(self, config) }`——委托既有纯函数，输出与错误路径逐字节一致，纯计算无状态无 I/O（关闭 B13）。
- `yuv_wbtest.mbt` 新增两死变体（`UnsupportedFormat` / `UnsupportedRotation`）的构造级显式断言各 1 条，核对变体与载荷（关闭 B12）；错误簿记由 5/7 提升至 **7/7**。
- `yuv_wbtest.mbt` 新增 `FrameConverter` impl 与纯函数 `to_rgb` 逐字节一致性测试（四格式 × 四矩阵 × 四布局 × clamp 双模式 × 紧凑/非紧凑 stride，含旋转 + 镜像）。

**验收对照（W2）**

- T-W2-1 两死变体构造级显式断言各 ≥1：新增 2 条，`moon test` 51/51 通过。
- T-W2-2 `FrameConverter` impl 与 `to_rgb` 在既有语料逐字节一致：新增一致性测试通过（`FrameConverter::to_rgb(frame, cfg)` ≡ `to_rgb(frame, cfg)`）。
- T-W2-3 旧 48 用例零改动全绿：48 个既有用例未改动，连同新增 3 个共 51/51 全绿。
- T-W2-4 快照 diff 纯加法、错误变体仍 7 个：`pkg.generated.mbti` 仅 +1 行 `pub impl FrameConverter for YuvFrame`，`YuvError` 仍 7 变体。

**门禁状态（2026-11-27 本机实跑）**

- Gate 1 `moon check --deny-warn`：绿。Gate 2 `moon build`：绿。Gate 3 `moon test`：51/51。
- Gate 4 `moon fmt --check`：绿（`moon fmt` 后复验）。Gate 5 快照：`moon info` 后 `pkg.generated.mbti` 仅 +1 行 impl 声明。
- 附加（非门禁）：`tools/check-refs.ps1` PASSED；`tools/bench-gate.ps1` 本轮未复跑（W2 无性能路径改动）。

### 2026-11-27 · W3 数值/几何 golden 与双目标差分（P1/M）

**目标**：把 48 条断言升级为可回归契约——数值/几何 golden、性质律、截断扫描、wasm/native 逐字节差分（B3/B7–B11）。
**非目标**：不改任何 pub API；不放宽 ≤1 LSB 契约；不引入 SIMD 或第三方色彩库。

**实现要点（对应计划 W3）**

- 新增测试支持子包 `tests/golden/`（路径 `hnlyxiaobing/yuv/tests/golden`，导入别名 `@golden`）：**纯数据、不 import `@yuv`**，因此根包 test 目标可依赖它而不产生包循环。根 `moon.pkg` 在 `for "test"` 块内追加该依赖。
  - `golden_frames`（FX-11）：11 帧确定性自产帧，覆盖四格式 × 紧凑/非紧凑 stride × 奇偶与极值尺寸（1×1、3×1、4×2、2×2 等）。
  - `golden_cases`（FX-12）：24 条逐字节期望（四矩阵 / 四布局 / clamp 饱和与环绕 / 四角旋转 + 镜像 / 非紧凑等价 / 奇偶与极值），全部**手工核算且与既有 48 条用例交叉一致**，非由实现回填。
- 新增黑盒 `golden_regression_test.mbt`：真实读取 `@golden` 金标，逐条复现期望字节；并实现性质律 P1（幂等）、P2（旋转逆律）、P3（组合律）、P4（快慢 ≤1 LSB）、P5（alpha 恒 0xFF + 时间戳透传）、截断扫描（每平面全前缀 + 末行/末列，只允许 7 类 `YuvError`）、以及**固定种子变异扫描**（LCG，1200 个变异体 ≥1000 下界，只断言不 panic——YUV 无校验和，翻转后仍可能合法）。
- 新增白盒 `golden_wbtest.mbt`：T-W3-6 的 7/7 错误簿记（黑盒无法构造 read-only 变体，故构造级断言放白盒），并含交叉否定避免恒真。
- 既有 48 条用例**零改动**（T-W3-5 防火墙）；`yuv.mbt`/`convert.mbt`/`fast.mbt` 未改，root `pkg.generated.mbti` 零 diff（W3 无新增 pub API）。

**验收对照（W3）**

- T-W3-1 golden 入库且被测试真实读取：`tests/golden/golden_data.mbt`（FX-11/FX-12）入库，`golden_regression_test.mbt` 真实读取并断言。
- T-W3-2 数值/stride 性质全绿：P1–P5 性质律 + 非紧凑等价用例全绿。
- T-W3-3 截断+变异扫描无 panic：每平面全前缀与结构边界逐级截断，`to_rgb`/`to_rgb_fast` 仅成功或 7 类 `YuvError`；另加 1200 个固定种子变异体（≥1000 下界）扫描，全程无 panic。
- T-W3-4 wasm/native 值输出 diff=0：同一金标在 `--target wasm` 与 `--target native` 下均 61/61 全绿、逐字节一致。
- T-W3-5 旧 48 用例零改动全绿：既有用例未改，连同新增 10 条共 61/61。
- T-W3-6 7/7 错误簿记门禁化：`golden_wbtest.mbt` 七个变体构造级断言 + 交叉否定。

**门禁状态（2026-11-27 本机实跑）**

- Gate 1 `moon check --deny-warn`：绿。Gate 2 `moon build`：绿。
- Gate 3 `moon test`：wasm **61/61**、native **61/61**（双目标）。
- Gate 4 `moon fmt --check`：绿。Gate 5 快照：root `pkg.generated.mbti` 零 diff（`tests/golden` 自有快照独立生成）。
- 附加（非门禁）：`tools/check-refs.ps1` PASSED（扫描面 25 项，含 `tests/golden/*`）。

### 2026-11-27 · W4 基准门禁稳定化与双目标 CI 化（P2/M）

**目标**：把 `tools/bench-gate.ps1` 的 4 绝对阈值 + 2 比值校验纳入可复验流程，并把「wasm/native 双目标基准」从「后续」转为可选 job（B14/B18）。
**非目标**：不改阈值数字而不给依据；不把基准结果计入五门禁通过数；不引入外部依赖。
**新增 API**：无。

**实现要点（对应计划 W4）**

- `tools/bench-gate.ps1` 升级为**结构化报告**：输出 `command` / `date` / `toolchain` / `module`，逐基准打印 `name / measured(ms) / threshold / ratio / verdict`，再打印 2 组相对比值（fast/reference，须 ≤ 1），最后给 PASSED/FAILED 汇总。判定逻辑不变（阈值未改）。
- **fail-closed 保持并加强**：`moon bench` 非 0 退出、缺任一基准名/解析失败、相对对缺失、超阈值，任一即 FAILED + 退出码 1，无「跳过」结果。已用两份临时副本实测两条失败分支（缺名 → FAILED；阈值压到 1 ms → `mirror_x` 5.58 ms > 1 ms → FAILED），验证后删除副本。
- CI（`.github/workflows/ci.yml`）新增 `bench-dual-target` job：`continue-on-error: true`，matrix `target: [wasm, native]`；wasm 跑 `tools/bench-gate.ps1`（结构化 fail-closed），native 只输出报告；**缺工具链/下载失败/安装失败时显式 `::warning::SKIPPED`**，不冒充通过、也不以失败阻断合入。
- README §5 增补基准口径：阈值与历史毫秒数为 **2026-11-09 本机历史口径，未在本仓库外复跑**；基准不计入五门禁通过数。

**复测记录（2026-11-27 本机，阈值未改）**

| 基准 | 本轮实测 mean (ms) | 阈值 (ms) | 比值 |
|---|---|---|---|
| to_rgb nv21 640x480 | 45.36 | 60 | 0.756 |
| to_rgb_fast nv21 640x480 | 11.61 | 30 | 0.387 |
| to_rgb i420 640x480 | 55.03 | 70 | 0.786 |
| to_rgb_fast i420 640x480 | 13.14 | 30 | 0.438 |
| rotate d90 640x480 | 5.24 | 10 | 0.524 |
| mirror_x 640x480 | 5.59 | 10 | 0.559 |

相对比值：nv21 fast/reference = 0.256，i420 fast/reference = 0.239（均 ≤ 1）。

**验收对照（W4）**

- T-W4-1 基准报告字段齐全且缺失项 fail-closed：报告含 command/date/toolchain/module/逐项 measured+threshold+ratio+verdict/相对比值/总判定；缺名与超阈值两条失败分支均已实测 FAILED + 退出码 1。
- T-W4-2 双目标基准 job 可跳过且不冒充通过：CI `bench-dual-target` 为 `continue-on-error` 可选 job，缺工具链显式 `SKIPPED`（`::warning::`），非通过。
- T-W4-3 阈值变更有复测记录与 CHANGELOG 登记：本轮**阈值未变更**，仍登记复测记录（上表）以备后续阈值调整时对照。

**门禁状态（2026-11-27 本机实跑）**

- 五门禁不受影响：Gate 1–5 与前序一致（`moon test` 61/61）。基准为脚本层，不计入通过数。
- 附加（非门禁）：`tools/bench-gate.ps1` 首轮（空载）**PASSED**（6/6 基准在阈值内，2/2 相对比值 ≤ 1）。

**补记 · 宿主校准复测（2026-11-27，阈值保持不变）**

复核时发现：历史阈值（2026-11-09 宿主标定）在**当前宿主**已落入噪声带内，属宿主环境差异而非代码回归：

| 基准 | 多轮实测 mean (ms) | 阈值 | 判定 |
|---|---|---|---|
| to_rgb nv21 640x480 | 45.36 / 50.04 / 56.55 / 62.66 / 56.51 | 60 | 跨阈值（2 轮超） |
| to_rgb i420 640x480 | 55.41 / 55.03 / 56.24 / 65.76 / 70.43 / **132.12** | 70 | 跨阈值（2 轮超，最差 132.12） |
| rotate d90 640x480 | 5.24 / 7.12 / 7.19 / 8.69 / 5.88 | 10 | 未超 |
| mirror_x 640x480 | 5.59 / 7.81 / 7.69 / 10.35 / 5.67 | 10 | 1 轮超 |

- 纯整数循环（`rotate`/`mirror_x`）实测约为历史值的 **2.4–3 倍**，且 `moon bench` 自调参退化为 `in 10 × 1 runs`，可判定为**宿主更慢且负载噪声大**。
- 处置（遵循「不得静默放宽」）：**阈值一律不变更**；在 `tools/bench-gate.ps1` 头部登记上表与「本宿主 FAIL 属噪声、脚本非门禁」结论；任何再校准须由显式裁决 + 复测记录驱动（T-W4-3 口径）。
- 因此本仓库对外表述为：五门禁全绿；bench-gate 为**非门禁**且**宿主敏感**，不据此宣称性能通过。

### 2026-11-27 · W5 SIMD/缩放非目标复核与防火墙声明（P3/S）

**目标**：把 SIMD 与缩放/色彩增强的边界结论固化为「非目标 + 新函数防火墙」声明（G2/G5/B18）。
**非目标**：本轮不实现 SIMD/缩放；不引入第三方库；不改当前任何输出。
**新增 API**：无（若未来用户裁决扩展，走 `to_rgb_scaled` 等新函数新类型，纯加法）。

**实现要点（对应计划 W5）**

- README §1「非目标」由两项扩为三条并**冻结**：明示 SIMD（MoonBit 无 SIMD 指令，现以 Q16.16 定点 + 查表 + 2×2 批量/展开等效）、缩放、色彩增强、编解码、相机/模型感知均为非目标；若未来扩展一律「新函数 + 新类型」纯加法入口，且须同提交附**逐字节防火墙回归**与**快照纯加法门禁**。
- README §2 新增两条设计决策：几何（`rotate`/`mirror_x`）属界内像素重排、缩放不属几何（G2）；SIMD/缩放/增强冻结为非目标、基准属验证资产不计入五门禁（G2/G5/B18）。
- 测试文档 §10「落地验收」行按 W1–W5 实施后复核：L0/L1/L2/L4/L5 标 ✓，**L3 与 R 明确「保持未实现」**；并新增一段声明：SIMD/缩放/增强为非目标、对应能力行保持「未实现」，扩展须走新函数防火墙。

**T-W5-3 零第三方依赖与零二进制入库复核（2026-11-27 本机）**

- `moon.mod`：无任何 `import`/第三方依赖声明（仅 `moonbitlang/core/*` stdlib）。
- `git ls-files` 二进制扫描：`.wasm/.wat/.a/.lib/.o/.dll/.so/.dylib/.exe/.bin/.png/.jpg/.zip/.gz/.tar/.pdf/.onnx/.tflite/...` 命中 **0**。
- `git ls-files` 中 `.mooncakes/` 命中 **0**；`.mooncakes/` 已被 `.gitignore` 忽略，且本轮已删除磁盘上遗留的 `.mooncakes/`（早前 `moon add` 探测残留），删除后 `moon check` 与 `moon test` 仍绿。

**验收对照（W5）**

- T-W5-1 README 非目标声明落盘：§1 三条冻结非目标 + §2 两条设计决策（含新函数防火墙与纯加法门禁要求）。
- T-W5-2 测试文档对应行保持未实现：§10 落地验收中 L3 ✗、R ✗ 明确「保持未实现」；SIMD/缩放/增强能力行保持未实现。
- T-W5-3 无第三方依赖与零二进制入库复核：见上「T-W5-3 复核」，全部通过。

**门禁状态（2026-11-27 本机实跑）**

- 五门禁不受影响（`moon test` wasm/native 各 61/61）；本轮无代码/公开面变更，root `pkg.generated.mbti` 零 diff。
- 附加（非门禁）：`tools/check-refs.ps1` PASSED。
