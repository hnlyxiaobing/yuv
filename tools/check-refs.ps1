# check-refs.ps1 -- yuv 仓库自包含与引用实存性扫描（T-W1-1 / T-W1-2）。
#
# 零第三方依赖，沿用仓库既有 PowerShell 脚本惯例（与 tools/bench-gate.ps1 一致）。
# 三件事，任一不满足即退出码 1（fail-closed，无「跳过」结果）：
#   1. 引用实存性（T-W1-1）：扫描仓库内全部文本资产（.mbt/.mbti/.md/.yml/.ps1），
#      对反引号包裹的、带目录前缀的仓库内相对路径核对目标是否实存；
#   2. 索引一致性（T-W1-2）：README 公开 API 索引段的每条 `pub ...` 声明，
#      都能在 `pkg.generated.mbti` 的 `pub` 声明里找到相同前缀；
#   3. 自包含（负样本）：禁止出现工作区绝对路径与兄弟模块符号引用
#      （camera2 / pose:: / heic / palette_forge / PaiGack / lkdrt）。
#
# 用法（在模块根目录执行）：  powershell -NoProfile -File tools/check-refs.ps1
# 退出码：0 = 全部通过；1 = 存在失效引用/索引不一致/自包含违规。
#
# 说明：本脚本自带 UTF-8 BOM，以兼容 Windows PowerShell 5（无 BOM 的 UTF-8 中文
#       会被按 GBK 解码，导致换行被吞、变量赋值被并入注释行）。
#       对所有被扫描文件一律以 -Encoding UTF8 读取，避免把无 BOM 的 UTF-8 文件
#       误按 GBK 解码而产生乱码假阳性。
#       本脚本自身在负样本扫描中被排除，避免其内的检测词条自报违规。

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$moduleRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$script:me = $PSCommandPath

# 需要扫描的文本资产后缀。
$script:scanExt = @('.mbt', '.mbti', '.md', '.yml', '.yaml', '.ps1', '.txt', '.json')
# 扫描面内跳过的目录。
$script:skipDirs = @('_build', '.git', '.mooncakes', 'target')
# 自包含负样本：兄弟模块符号 / 工作区绝对路径形态。
$script:forbiddenTokens = @('camera2', 'pose::', 'PaiGack/heic', 'lkdrt/palette_forge')
$script:absShapes = @('D:\', 'C:\', '\\?\', '/Users/', '/mnt/')

# --- 收集扫描面内的文本文件 ------------------------------------------------
$files = New-Object System.Collections.Generic.List[string]
$allFiles = Get-ChildItem -LiteralPath $moduleRoot -Recurse -File -Force
foreach ($f in $allFiles) {
  $rel = $f.FullName.Substring($moduleRoot.Length).TrimStart('\', '/').Replace('\', '/')
  $skip = $false
  foreach ($d in $script:skipDirs) { if ($rel.StartsWith($d + '/') -or $rel -eq $d) { $skip = $true; break } }
  if ($skip) { continue }
  foreach ($ext in $script:scanExt) {
    if ($f.Name.EndsWith($ext, [System.StringComparison]::OrdinalIgnoreCase)) {
      $files.Add($f.FullName)
      break
    }
  }
}

# --- 判定一个反引号引用是否值得当作仓库内路径核对 ---------------------
function Test-RealPathRef([string]$ref) {
  # 仅处理含目录分隔符的相对路径（如 docs/foo.md）。
  if (-not $ref.Contains('/') -and -not $ref.Contains('\')) { return $false }
  # 跳过外壳命令 / 行号区间 / 含非路径字符的引用。
  if ($ref -match '\s') { return $false }
  if ($ref -match '[:：–—,;()（）]') { return $false }
  if ($ref.StartsWith('-') -or $ref.StartsWith('_') -or $ref.StartsWith('.')) { return $false }
  if ($ref.Contains('--')) { return $false }
  # 跳过含 shell 操作符的（> / | / & / =）。
  if ($ref -match '[>|&=]') { return $false }
  # 仅当末段形如「文件名.扩展名」时才当作路径核对；否则视为目录/标识符/通配符。
  $parts = $ref.Split('/')
  $last = $parts[$parts.Count - 1]
  if (-not ($last -match '^[A-Za-z0-9._-]+\.[A-Za-z0-9]+$')) { return $false }
  return $true
}

# --- 1) 引用实存性扫描 -----------------------------------------------------
$refRe = '`(?<ref>[^`]+)`'
foreach ($file in $files) {
  $rel = $file.Substring($moduleRoot.Length).TrimStart('\', '/').Replace('\', '/')
  $lines = Get-Content -LiteralPath $file -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
  if ($null -eq $lines) { $failures.Add("$rel : unreadable"); continue }
  $lineNo = 0
  foreach ($line in ($lines -split "`r?`n")) {
    $lineNo++
    foreach ($m in [regex]::Matches($line, $refRe)) {
      $ref = $m.Groups['ref'].Value.Trim()
      if (-not $ref) { continue }
      if ($ref -match '://' -or $ref.StartsWith('/') -or $ref.StartsWith('\\')) { continue }
      if (-not (Test-RealPathRef $ref)) { continue }
      $target = Join-Path $moduleRoot ($ref.Replace('/', '\'))
      if (-not (Test-Path -LiteralPath $target)) {
        $failures.Add("${rel}:${lineNo} : dangling path reference <$ref>")
      }
    }
  }
}

# --- 2) README API 索引 ↔ mbti 逐条一致 ------------------------------------
$readmePath = Join-Path $moduleRoot 'README.md'
$mbtiPath = Join-Path $moduleRoot 'pkg.generated.mbti'
$snapshot = Get-Content -LiteralPath $mbtiPath -Raw -Encoding UTF8
$snapshotPub = New-Object System.Collections.Generic.List[string]
foreach ($line in ($snapshot -split "`r?`n")) {
  $t = $line.Trim()
  if ($t.StartsWith('pub ') -or $t.StartsWith('pub(all) ')) { $snapshotPub.Add($t) }
}
$readme = Get-Content -LiteralPath $readmePath -Raw -Encoding UTF8
$inBlock = $false
foreach ($line in ($readme -split "`r?`n")) {
  $t = $line.Trim()
  if ($t -eq '```text') { $inBlock = $true; continue }
  if ($inBlock -and $t -eq '```') { $inBlock = $false; continue }
  if ($inBlock -and ($t.StartsWith('pub ') -or $t.StartsWith('pub(all) '))) {
    $prefix = $t
    $matched = $false
    foreach ($s in $snapshotPub) { if ($s.StartsWith($prefix)) { $matched = $true; break } }
    if (-not $matched) { $failures.Add("README API index line <$t> has no matching snapshot declaration") }
  }
}

# --- 3) 自包含负样本扫描（排除脚本自身） ------------------------------------
foreach ($file in $files) {
  $rel = $file.Substring($moduleRoot.Length).TrimStart('\', '/').Replace('\', '/')
  if ($file -eq $script:me) { continue }
  $text = Get-Content -LiteralPath $file -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
  if ($null -eq $text) { continue }
  foreach ($tok in $script:forbiddenTokens) {
    if ($text.Contains($tok)) { $failures.Add("$rel : forbidden sibling/workspace token <$tok>") }
  }
  foreach ($shape in $script:absShapes) {
    if ($text.Contains($shape)) { $failures.Add("$rel : workspace absolute-path shape <$shape>") }
  }
}

# --- 汇总 ----------------------------------------------------------------
Write-Host "check-refs: scanned $($files.Count) text assets"
if ($failures.Count -gt 0) {
  Write-Host 'check-refs: FAILED'
  foreach ($f in $failures) { Write-Host "  - $f" }
  exit 1
}
Write-Host 'check-refs: PASSED (references exist, README index matches mbti, no workspace leakage)'
exit 0
