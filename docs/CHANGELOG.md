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
- 新建 `tools/check-refs.ps1` 实现 T-W1-1（引用实存性扫描）+ T-W1-2（README 索引 ↔ mbti 逐条一致），沿用仓库既有 PowerShell 脚本惯例，零第三方依赖。

**验收对照（W1）**

- T-W1-1 引用实存性扫描零失效：`tools/check-refs.ps1` 实跑 **PASSED**（见下方命令）。
- T-W1-2 README 索引 ↔ mbti 逐条一致：同上脚本核对 PASSED。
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
