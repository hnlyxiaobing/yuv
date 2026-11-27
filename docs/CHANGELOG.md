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
| 2026-11-27 | M0 基线复测与工具链漂移修复 | 无 | 空（待本轮复验） | 0（48/48） | Gate1 由红转绿；见下方 M0 行 | 工具链 0.1.20261119 起 `Bytes::new` 已废弃，Gate 1 变红；bench 种子帧误用抛错函数导致 `moon bench` 整轮 panic |

### 2026-11-27 · M0 基线复测与工具链漂移修复（零风险）

**实测基线（2026-11-27，本机）**

- 工具链：`moon 0.1.20261119 (738607b 2026-11-19)`（计划 §0 写作时无版本记录；CI 自 2026-11-19 起显式安装 latest）。
- `git rev-list --count HEAD` = 16（计划 B5 记录 14；两笔后续提交为 docs/CI，非能力包）。
- `moon test` 48/48；`moon check --deny-warn` **红**（`Bytes::new` 废弃告警 ×2）；`moon build` 绿；`moon fmt --check` 绿；
  `moon info` 后双快照 diff 空；`moon test --target native` 48/48（本机复跑）。
- 计划 §0 的全部 B# 事实逐项复测仍成立，除 B3/B5 的时间戳与版本口径；新增两处计划未登记的漂移（记为 B20/B21）。

**本轮修复（两项，均为缺陷修复而非能力变更）**

1. B20 · `yuv_wbtest.mbt` 两处 `Bytes::new(0)` 改写为 `Bytes::make(0, b'\x00')`（后者为工具链当前建议形式）。
   Gate 1（`moon check --deny-warn`）由此转绿。无 pub 面变化、无快照变化。
2. B21 · `yuv_bench_test.mbt` 几何基准的种子帧把抛错函数 `@yuv.to_rgb_fast(...)` 当作总值使用（旧工具链可编译，
   当前工具链拒绝；且其 `catch` 分支形态在运行期会吞掉成功值）。改为 `try ... noraise` 显式取成功值 +
   `zero_image` 兜底。修复前 `moon bench` 整轮 panic（几何基准名全部缺失，bench 阈值门禁 fail-closed 报红）；
   修复后 `moon bench --target wasm` 3/3 基准块通过、6/6 基准名齐全，`tools/bench-gate.ps1` 实跑 **PASSED**。

**门禁状态（2026-11-27 本机实跑）**

- Gate 1 `moon check --deny-warn`：绿。Gate 2 `moon build`：绿。Gate 3 `moon test`：48/48。
- Gate 4 `moon fmt --check`：见各包提交行的实跑结论。
- Gate 5 快照：`moon info` 后 `pkg.generated.mbti` + `cmd/main/pkg.generated.mbti` 零 diff。
- 附加（非门禁）：`tools/bench-gate.ps1` PASSED（6/6 基准名在阈值内，快路径 ≤ 参考路径）。
