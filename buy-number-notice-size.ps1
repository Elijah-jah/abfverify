# ============================================================================
# ABFverify - Buy Number notice popup: moderate size + scroll fix (v1)
# ============================================================================
# WHY
#   The first version of the notice card filled almost the whole phone
#   screen, and on small screens the last warning line could be clipped
#   behind the button. This patch makes the card moderate and floating
#   (like the existing "Notice !!!" card):
#     - card caps at 80% of the screen height on phones (85%/640px max
#       on desktop) with clear space around it
#     - wider side margins on phones so it no longer stretches edge to edge
#     - the rules list scrolls INSIDE the card - the clipped-text bug is
#       fixed (the scroll area now shrinks correctly)
#     - slightly tighter spacing so the card feels light
#   All animations and the dismiss behaviour stay exactly as they are.
#
#   File touched:
#     - templates\panel\includes\sms_notice_modal.html  (CSS only)
#
#   No database changes, no static files - just wait for Render deploy.
#   Safe to re-run: it skips when already applied.
#   Original is kept as sms_notice_modal.html.bak-size.
#
# HOW TO RUN
#   1. Copy this file into your project folder (next to manage.py):
#        Copy-Item "$env:USERPROFILE\Downloads\buy-number-notice-size.ps1" .
#   2. Then:
#        powershell -ExecutionPolicy Bypass -File .\buy-number-notice-size.ps1
#   3. Wait for Render "Deploy live", then open the Buy Number page.
# ============================================================================

$ErrorActionPreference = "Stop"

function Read-Any([string]$p) {
    $bytes = [IO.File]::ReadAllBytes($p)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return [Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        return [Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        return [Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    $probe = [Math]::Min($bytes.Length, 8000)
    for ($i = 0; $i -lt $probe; $i++) {
        if ($bytes[$i] -eq 0) {
            if (($i % 2) -eq 0) { return [Text.Encoding]::BigEndianUnicode.GetString($bytes) }
            return [Text.Encoding]::Unicode.GetString($bytes)
        }
    }
    return [Text.Encoding]::UTF8.GetString($bytes)
}
function Write-Utf8([string]$p, [string]$c) {
    [IO.File]::WriteAllText($p, $c, (New-Object System.Text.UTF8Encoding($false)))
}
function Count-Occurrences([string]$hay, [string]$needle) {
    $n = 0; $i = 0
    while (($i = $hay.IndexOf($needle, $i)) -ge 0) { $n++; $i += $needle.Length }
    return $n
}

$root = (Get-Location).Path
if (-not (Test-Path (Join-Path $root "manage.py"))) {
    Write-Host "ERROR: manage.py not found here." -ForegroundColor Red
    Write-Host "cd into your ABFverify project folder and run again." -ForegroundColor Yellow
    exit 1
}
Write-Host "Project root: $root" -ForegroundColor Cyan
Write-Host "FIX: notice card size + mobile scroll (v1)" -ForegroundColor Magenta

$modalRel = 'templates\panel\includes\sms_notice_modal.html'
$modalPath = Join-Path $root $modalRel
if (-not (Test-Path $modalPath)) {
    Write-Host "ERROR: $modalRel not found." -ForegroundColor Red
    Write-Host "Run buy-number-notice.ps1 first, then this one." -ForegroundColor Yellow
    exit 1
}

$t = Read-Any $modalPath
if ($t.Contains('min-height: 0;')) {
    Write-Host "[skip] size fix already applied" -ForegroundColor DarkGray
    exit 0
}

$wasCrlf = $t.Contains("`r`n")
$w = $t -replace "`r`n", "`n"

# each entry: single-line anchor (must exist exactly once) -> replacement line
$edits = @(
    @('    max-height: calc(100vh - 2rem);',
      '    max-height: min(85vh, 640px);'),
    @('    max-height: calc(100dvh - 2rem);',
      '    max-height: min(85dvh, 640px);'),
    @('    overscroll-behavior: contain;',
      '    overscroll-behavior: contain;' + "`n" + '    min-height: 0;'),
    @('    .sms-notice-modal { padding: .65rem; }',
      '    .sms-notice-modal { padding: 1.5rem; }'),
    @('    .sms-notice-box { border-radius: 16px; }',
      '    .sms-notice-box { border-radius: 16px; max-height: 80vh; max-height: 80dvh; }'),
    @('    .sms-notice-header { padding: 1.15rem 1.1rem .9rem; }',
      '    .sms-notice-header { padding: 1rem 1rem .8rem; }'),

    @('    .sms-notice-body { padding: 1rem .95rem .3rem; }',
      '    .sms-notice-body { padding: .9rem .85rem .25rem; }'),
    @('    .sms-notice-actions { padding: .45rem .95rem 1rem; }',
      '    .sms-notice-actions { padding: .45rem .85rem .95rem; }'),
    @('    .sn-list li { font-size: .84rem; }',
      '    .sn-list li { padding: .5rem .6rem; font-size: .83rem; }' + "`n" +
      '    .sn-list { gap: .45rem; }' + "`n" +
      '    .sms-notice-icon-wrap { width: 44px; height: 44px; margin-bottom: .5rem; }' + "`n" +
      '    .sms-notice-icon-wrap i { font-size: 1.1rem; }' + "`n" +
      '    .sn-thanks { margin: .7rem 0 .3rem; }')
)

$problems = @()
foreach ($e in $edits) {
    if ((Count-Occurrences $w $e[0]) -ne 1) {
        $problems += "anchor found " + (Count-Occurrences $w $e[0]) + " times (expected 1): " + $e[0]
    }
}
if ($problems.Count -gt 0) {
    Write-Host "WARNING: the modal file differs from what this updater expects:" -ForegroundColor Yellow
    foreach ($p in $problems) { Write-Host "  - $p" -ForegroundColor Yellow }
    Write-Host "  Nothing was modified. Send me sms_notice_modal.html and I will adjust." -ForegroundColor Yellow
    exit 1
}

$bak = "$modalPath.bak-size"
if (-not (Test-Path $bak)) { Copy-Item $modalPath $bak }

foreach ($e in $edits) { $w = $w.Replace($e[0], $e[1]) }

if ($wasCrlf) { $w = $w -replace "`n", "`r`n" }
Write-Utf8 $modalPath $w

Write-Host ""
Write-Host "[ok] card is now moderate: capped height, wider margins, inner scroll fixed" -ForegroundColor Green

Write-Host ""
Write-Host "Committing and pushing to git..." -ForegroundColor Cyan
git add -A
git commit -m "Buy Number notice: moderate card size on mobile + fix inner scroll clipping"
git push
if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "git push failed." -ForegroundColor Yellow
    Write-Host "If you saw 'Permission denied (publickey)', run:" -ForegroundColor Yellow
    Write-Host "  git remote set-url origin https://github.com/Elijah-jah/abfverify.git" -ForegroundColor White
    Write-Host "  git push" -ForegroundColor White
}

Write-Host ""
Write-Host "======================================================" -ForegroundColor Magenta
Write-Host "  DONE" -ForegroundColor Magenta
Write-Host "======================================================" -ForegroundColor Magenta
Write-Host "No migrate and no collectstatic needed - wait for Render 'Deploy live'," -ForegroundColor Green
Write-Host "then open the Buy Number page. The card now floats centered with space" -ForegroundColor Green
Write-Host "around it, and the rules scroll inside the card if they do not fit." -ForegroundColor Green
Write-Host ""
