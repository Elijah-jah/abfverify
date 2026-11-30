# ============================================================================
# ABFverify - auth pages blue refresh + privacy/terms same-tab fix (v1)
# ============================================================================
# WHAT IT DOES
#   1. Register page: the "Privacy Policy" and "Terms of Service" links in
#      the terms checkbox had their own target="_blank", so they kept
#      opening new tabs. That attribute is removed - they now open in the
#      same tab like everything else.
#   2. Colors: login.css, register.css and logout_modal.css switch from the
#      sky/indigo gradient (#38bdf8 -> #818cf8) to the landing-page blue
#      (#2563eb -> #1d4ed8), in BOTH dark and light themes - same blue the
#      landing page uses.
#   3. Adds ?v=2 to those css links so browsers fetch the new files
#      (they were cached without a version before).
#
#   Files touched:
#     - templates\accounts\register.html
#     - templates\accounts\login.html        (css link version only)
#     - templates\panel\dashboard_base.html  (css link version only)
#     - static\css\login.css
#     - static\css\register.css
#     - static\css\logout_modal.css
#
#   No database changes. Safe to re-run: each step skips when already done.
#   Originals are kept as *.bak-blue files.
#
# HOW TO RUN
#   1. Copy this file into your project folder (next to manage.py):
#        Copy-Item "$env:USERPROFILE\Downloads\auth-pages-blue.ps1" .
#   2. Then:
#        powershell -ExecutionPolicy Bypass -File .\auth-pages-blue.ps1
#   3. After Render shows "Deploy live", in the Render Shell run:
#        python manage.py collectstatic --noinput
#   4. Hard-refresh the login page.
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
Write-Host "UPDATE: auth pages blue + privacy/terms same-tab (v1)" -ForegroundColor Magenta

$changed = @()

# ============================================================================
# STEP 1 - register.html: privacy/terms links open in the same tab
# ============================================================================
Write-Host ""
Write-Host "1. templates\accounts\register.html (privacy/terms same tab)" -ForegroundColor Cyan
$regRel = 'templates\accounts\register.html'
$regPath = Join-Path $root $regRel
if (-not (Test-Path $regPath)) {
    Write-Host "WARNING: $regRel not found - skipped" -ForegroundColor Yellow
} else {
    $t = Read-Any $regPath
    $aPrivacy = '<a href="{% url ''privacy_policy'' %}" target="_blank">'
    $aTerms   = '<a href="{% url ''terms_of_service'' %}" target="_blank">'
    if ((Count-Occurrences $t $aPrivacy) -eq 0 -and (Count-Occurrences $t $aTerms) -eq 0) {
        Write-Host "[skip] links already open in the same tab" -ForegroundColor DarkGray
    } elseif ((Count-Occurrences $t $aPrivacy) -ne 1 -or (Count-Occurrences $t $aTerms) -ne 1) {
        Write-Host "WARNING: privacy/terms links not in the expected form - file left untouched." -ForegroundColor Yellow
    } else {
        $bak = "$regPath.bak-blue"
        if (-not (Test-Path $bak)) { Copy-Item $regPath $bak }
        $t = $t.Replace($aPrivacy, '<a href="{% url ''privacy_policy'' %}">')
        $t = $t.Replace($aTerms, '<a href="{% url ''terms_of_service'' %}">')
        Write-Utf8 $regPath $t
        $changed += $regRel
        Write-Host "[ok] privacy + terms links now open in the same tab" -ForegroundColor Green
    }
}

# ============================================================================
# STEP 2 - blue color swap in the three css files
# ============================================================================
Write-Host ""
Write-Host "2. css color swap -> landing-page blue (#2563eb / #1d4ed8)" -ForegroundColor Cyan
$swaps = @(
    @('#38bdf8', '#2563eb'),
    @('#818cf8', '#1d4ed8'),
    @('#0ea5e9', '#2563eb'),
    @('#6366f1', '#1d4ed8'),
    @('rgba(56, 189, 248,', 'rgba(37, 99, 235,'),
    @('rgba(14, 165, 233,', 'rgba(37, 99, 235,')
)
$cssFiles = @('static\css\login.css', 'static\css\register.css', 'static\css\logout_modal.css')
foreach ($rel in $cssFiles) {
    $path = Join-Path $root $rel
    if (-not (Test-Path $path)) {
        Write-Host "[warn] $rel not found - skipped" -ForegroundColor Yellow
        continue
    }
    $c = Read-Any $path
    if ($c.Contains('#2563eb') -and -not $c.Contains('#38bdf8')) {
        Write-Host "[skip] $rel already uses the blue" -ForegroundColor DarkGray
        continue
    }
    $total = 0
    foreach ($s in $swaps) { $total += Count-Occurrences $c $s[0] }
    if ($total -eq 0) {
        Write-Host "[warn] $rel has no old colors to swap - left untouched" -ForegroundColor Yellow
        continue
    }
    $bak = "$path.bak-blue"
    if (-not (Test-Path $bak)) { Copy-Item $path $bak }
    foreach ($s in $swaps) { $c = $c.Replace($s[0], $s[1]) }
    Write-Utf8 $path $c
    $changed += $rel
    Write-Host "[ok]   $rel ($total color values swapped)" -ForegroundColor Green
}

# ============================================================================
# STEP 3 - add ?v=2 to the css links so browsers fetch the new files
# ============================================================================
Write-Host ""
Write-Host "3. cache-bust the css links (?v=2)" -ForegroundColor Cyan
$links = @(
    @('templates\accounts\login.html',          'css/login.css'),
    @('templates\accounts\register.html',       'css/register.css'),
    @('templates\panel\dashboard_base.html',    'css/logout_modal.css')
)
foreach ($l in $links) {
    $rel = $l[0]; $css = $l[1]
    $path = Join-Path $root $rel
    if (-not (Test-Path $path)) {
        Write-Host "[warn] $rel not found - skipped" -ForegroundColor Yellow
        continue
    }
    $t = Read-Any $path
    $anchor = "<link rel=""stylesheet"" href=""{% static '$css' %}"">"
    if ($t.Contains("$css' %}?v=")) {
        Write-Host "[skip] $rel already versioned" -ForegroundColor DarkGray
        continue
    }
    if ((Count-Occurrences $t $anchor) -ne 1) {
        Write-Host "[warn] css link for $css not found exactly once in $rel - skipped" -ForegroundColor Yellow
        continue
    }
    $bak = "$path.bak-blue"
    if (-not (Test-Path $bak)) { Copy-Item $path $bak }
    $t = $t.Replace($anchor, "<link rel=""stylesheet"" href=""{% static '$css' %}?v=2"">")
    Write-Utf8 $path $t
    if ($changed -notcontains $rel) { $changed += $rel }
    Write-Host "[ok]   $rel ($css -> ?v=2)" -ForegroundColor Green
}

# ============================================================================
# STEP 4 - commit and push
# ============================================================================
Write-Host ""
if ($changed.Count -eq 0) {
    Write-Host "Nothing to commit - everything was already applied." -ForegroundColor DarkGray
} else {
    Write-Host "Changed files:" -ForegroundColor Cyan
    foreach ($f in $changed) { Write-Host "  - $f" }
    Write-Host ""
    Write-Host "Committing and pushing to git..." -ForegroundColor Cyan
    git add -A
    git commit -m "Auth pages: landing-blue theme for login/register/logout + privacy/terms open same tab"
    git push
    if ($LASTEXITCODE -ne 0) {
        Write-Host ""
        Write-Host "git push failed." -ForegroundColor Yellow
        Write-Host "If you saw 'Permission denied (publickey)', run:" -ForegroundColor Yellow
        Write-Host "  git remote set-url origin https://github.com/Elijah-jah/abfverify.git" -ForegroundColor White
        Write-Host "  git push" -ForegroundColor White
    }
}

# ============================================================================
# DONE
# ============================================================================
Write-Host ""
Write-Host "======================================================" -ForegroundColor Magenta
Write-Host "  DONE" -ForegroundColor Magenta
Write-Host "======================================================" -ForegroundColor Magenta
Write-Host "After Render shows 'Deploy live', open the Render Shell and run:" -ForegroundColor Cyan
Write-Host "  python manage.py collectstatic --noinput" -ForegroundColor White
Write-Host "Then hard-refresh the login / create-account pages (the css was cached" -ForegroundColor Cyan
Write-Host "without a version before, so a hard refresh matters)." -ForegroundColor Cyan
Write-Host ""
