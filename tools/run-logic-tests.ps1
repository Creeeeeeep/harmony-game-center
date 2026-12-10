# 用 node 的类型剥离直接跑规则用例（不需要 HarmonyOS SDK）。
# 做法：把纯逻辑内核复制成 .ts，再分别执行两套用例。
# 注意：PowerShell 默认执行策略会拦脚本，请用
#   powershell -ExecutionPolicy Bypass -File tools\run-logic-tests.ps1
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$node = (Get-Command node -ErrorAction SilentlyContinue).Source
if (-not $node -and $env:NODE_HOME) {
  $node = Join-Path $env:NODE_HOME "node.exe"
}
if (-not $node) {
  throw "找不到 node，请修改脚本里的路径"
}

$tmp = Join-Path $root ".test-tmp"
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory -Path $tmp | Out-Null

Copy-Item (Join-Path $root "entry\src\main\ets\game\Gomoku.ets") (Join-Path $tmp "Gomoku.ts")
Copy-Item (Join-Path $root "entry\src\main\ets\game\Othello.ets") (Join-Path $tmp "Othello.ts")
Copy-Item (Join-Path $root "entry\src\main\ets\game\DotsAndBoxes.ets") (Join-Path $tmp "DotsAndBoxes.ts")
Copy-Item (Join-Path $root "entry\src\main\ets\game\DotsMap.ets") (Join-Path $tmp "DotsMap.ts")
Copy-Item (Join-Path $root "entry\src\main\ets\game\Airplanes.ets") (Join-Path $tmp "Airplanes.ts")
Copy-Item (Join-Path $root "entry\src\main\ets\game\ToneMatch.ets") (Join-Path $tmp "ToneMatch.ts")
Copy-Item (Join-Path $root "entry\src\main\ets\game\ToneScoreCore.ets") (Join-Path $tmp "ToneScoreCore.ts")
# ArkTS source imports './ToneMatch' without extension (for hvigor); node type-stripping needs the .ts suffix.
$scoreCorePath = Join-Path $tmp "ToneScoreCore.ts"
$scoreCoreText = Get-Content -Path $scoreCorePath -Raw
$scoreCoreText = $scoreCoreText.Replace("from './ToneMatch'", "from './ToneMatch.ts'")
Set-Content -Path $scoreCorePath -Value $scoreCoreText -NoNewline
Copy-Item (Join-Path $root "entry\src\main\ets\game\PoisonCandy.ets") (Join-Path $tmp "PoisonCandy.ts")
Copy-Item (Join-Path $root "tools\logic-tests.ts") (Join-Path $tmp "gomoku.test.ts")
Copy-Item (Join-Path $root "tools\othello-tests.ts") (Join-Path $tmp "othello.test.ts")
Copy-Item (Join-Path $root "tools\dots-tests.ts") (Join-Path $tmp "dots.test.ts")
Copy-Item (Join-Path $root "tools\planes-tests.ts") (Join-Path $tmp "planes.test.ts")
Copy-Item (Join-Path $root "tools\tone-tests.ts") (Join-Path $tmp "tone.test.ts")
Copy-Item (Join-Path $root "tools\tone-score-vectors.ts") (Join-Path $tmp "tone-score-vectors.ts")
Copy-Item (Join-Path $root "tools\poison-tests.ts") (Join-Path $tmp "poison.test.ts")

Push-Location $tmp
try {
  Write-Host "`n=== 五子棋 ===" -ForegroundColor Cyan
  & $node "gomoku.test.ts"
  $code1 = $LASTEXITCODE
  Write-Host "`n=== 黑白棋 ===" -ForegroundColor Cyan
  & $node "othello.test.ts"
  $code2 = $LASTEXITCODE
  Write-Host "`n=== 点与方格 ===" -ForegroundColor Cyan
  & $node "dots.test.ts"
  $code3 = $LASTEXITCODE
  Write-Host "`n=== 飞机棋 ===" -ForegroundColor Cyan
  & $node "planes.test.ts"
  $code4 = $LASTEXITCODE
  Write-Host "`n=== 学说话 ===" -ForegroundColor Cyan
  & $node "tone.test.ts"
  $code5 = $LASTEXITCODE
  Write-Host "`n=== 毒糖试炼 ===" -ForegroundColor Cyan
  & $node "poison.test.ts"
  $code6 = $LASTEXITCODE
  Write-Host "`n=== 学说话打分向量（旧路径 4 次抽取 vs 新路径 2 次） ===" -ForegroundColor Cyan
  & $node "tone-score-vectors.ts"
  $code7 = $LASTEXITCODE
  $code = if ($code1 -ne 0) { $code1 } elseif ($code2 -ne 0) { $code2 } elseif ($code3 -ne 0) { $code3 } elseif ($code4 -ne 0) { $code4 } elseif ($code5 -ne 0) { $code5 } elseif ($code6 -ne 0) { $code6 } else { $code7 }
} finally {
  Pop-Location
  Remove-Item $tmp -Recurse -Force
}
exit $code
