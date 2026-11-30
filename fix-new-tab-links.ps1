# ============================================================================
# ABFverify - stop links/forms opening in new tabs (v1)
# ============================================================================
# WHY THIS HAPPENS
#   Ten templates contain the tag:   <base target="_blank">
#   That single tag forces EVERY link and EVERY form on the page to open
#   in a new browser tab - that is why logout, login, create account and
#   cancel-order all spawn new tabs.
#
#   I checked every template: all real external links (Telegram etc.)
#   already have their own target="_blank", so removing the base tag
#   changes nothing for them - they still open in new tabs as intended.
#   Everything internal (logout, login, signup, forms) goes back to
#   opening in the SAME tab, like it should.
#
#   Files touched (one line removed from each):
#     templates\404.html
#     templates\429.html
#     templates\500.html
#     templates\accounts\login.html
#     templates\accounts\register.html
#     templates\base.html
#     templates\panel\dashboard_base.html
#     templates\website\home.html
#     templates\website\privacypolicy.html
#     templates\website\termsofservice.html
#
#   No database changes, no static files - just wait for Render deploy.
#   Safe to re-run: files without the tag are skipped.
#   Originals are kept as *.bak-basetarget files.
#
# HOW TO RUN
#   1. Copy this file into your project folder (next to manage.py):
#        Copy-Item "$env:USERPROFILE\Downloads\fix-new-tab-links.ps1" .
#   2. Then:
#        powershell -ExecutionPolicy Bypass -File .\fix-new-tab-links.ps1
#   3. Wait for Render "Deploy live" and hard-refresh the site.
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
Write-Host "FIX: remove <base target=""_blank""> from templates (v1)" -ForegroundColor Magenta

$tag = '<base target="_blank">'
$files = @(
    'templates\404.html',
    'templates\429.html',
    'templates\500.html',
    'templates\accounts\login.html',
    'templates\accounts\register.html',
    'templates\base.html',
    'templates\panel\dashboard_base.html',
    'templates\website\home.html',
    'templates\website\privacypolicy.html',
    'templates\website\termsofservice.html'
)

$changed = @()
foreach ($rel in $files) {
    $path = Join-Path $root $rel
    if (-not (Test-Path $path)) {
        Write-Host "[warn] $rel not found - skipped" -ForegroundColor Yellow
        continue
    }
    $t = Read-Any $path
    $count = Count-Occurrences $t $tag
    if ($count -eq 0) {
        Write-Host "[skip] $rel (already clean)" -ForegroundColor DarkGray
        continue
    }
    if ($count -ne 1) {
        Write-Host "[warn] $rel has the tag $count times - left untouched, send me the file" -ForegroundColor Yellow
        continue
    }
    $wasCrlf = $t.Contains("`r`n")
    $w = $t -replace "`r`n", "`n"
    # remove the whole line the tag sits on (tag is alone on its line)
    $w = $w.Replace($tag + "`n", "")
    if ($w.Contains($tag)) {
        Write-Host "[warn] $rel could not be cleaned - left untouched" -ForegroundColor Yellow
        continue
    }
    if ($wasCrlf) { $w = $w -replace "`n", "`r`n" }
    $bak = "$path.bak-basetarget"
    if (-not (Test-Path $bak)) { Copy-Item $path $bak }
    Write-Utf8 $path $w
    $changed += $rel
    Write-Host "[ok]   $rel" -ForegroundColor Green
}

Write-Host ""
if ($changed.Count -eq 0) {
    Write-Host "Nothing to commit - everything was already clean." -ForegroundColor DarkGray
} else {
    Write-Host "Cleaned $($changed.Count) template(s)." -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Committing and pushing to git..." -ForegroundColor Cyan
    git add -A
    git commit -m "Remove base target=_blank so internal links and forms open in the same tab"
    git push
    if ($LASTEXITCODE -ne 0) {
        Write-Host ""
        Write-Host "git push failed." -ForegroundColor Yellow
        Write-Host "If you saw 'Permission denied (publickey)', run:" -ForegroundColor Yellow
        Write-Host "  git remote set-url origin https://github.com/Elijah-jah/abfverify.git" -ForegroundColor White
        Write-Host "  git push" -ForegroundColor White
    }
}

Write-Host ""
Write-Host "======================================================" -ForegroundColor Magenta
Write-Host "  DONE" -ForegroundColor Magenta
Write-Host "======================================================" -ForegroundColor Magenta
Write-Host "No migrate and no collectstatic needed. After Render shows 'Deploy live'," -ForegroundColor Green
Write-Host "hard-refresh and test: logout, login, create account, and cancel order" -ForegroundColor Green
Write-Host "should all stay in the SAME tab. Telegram/support links still open in" -ForegroundColor Green
Write-Host "a new tab like before." -ForegroundColor Green
Write-Host ""
