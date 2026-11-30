# ============================================================================
# ABFverify - Buy Number page: IMPORTANT NOTICE popup (2-hour cycle) (v1)
# ============================================================================
# WHAT IT DOES
#   Adds a popup card to the Buy Number page with your notice:
#     "IMPORTANT NOTICE - READ BEFORE PURCHASE!" (VPN, cache, reinstall,
#     contacts sync, VPN-country rules + the thank-you line).
#
#   WHEN IT SHOWS
#     - First time a user opens the Buy Number page after logging in
#       (also after their session expired and they log in again).
#     - While the session stays active, it comes back every 2 hours.
#     - Closing it (button, tapping outside, or Escape) counts as seen.
#
#   LOOK
#     - One centered, responsive card (scrolls on small screens).
#     - Follows the site theme: dark by default, light when the user
#       switches to light mode - same style family as the existing
#       buy-logs notice.
#
#   Files touched:
#     - accounts\views.py          (2-hour logic + dismiss endpoint)
#     - accounts\urls.py           (dismiss route)
#     - templates\panel\includes\sms_notice_modal.html   (NEW file)
#     - templates\panel\sms.html  (includes the popup)
#
#   No database changes, no static files - just wait for Render deploy.
#   Safe to re-run: each step skips when already applied.
#   Originals are kept as *.bak-smsnotice files.
#
# HOW TO RUN
#   1. Copy this file into your project folder (next to manage.py):
#        Copy-Item "$env:USERPROFILE\Downloads\buy-number-notice.ps1" .
#   2. Then:
#        powershell -ExecutionPolicy Bypass -File .\buy-number-notice.ps1
#   3. Wait for Render "Deploy live" (no migrate, no collectstatic needed),
#      then open the Buy Number page.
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
function Decode([string]$b64) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64)) }
function Backup-Once([string]$p) {
    $bak = "$p.bak-smsnotice"
    if (-not (Test-Path $bak)) { Copy-Item $p $bak }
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
Write-Host "UPDATE: Buy Number important-notice popup (v1)" -ForegroundColor Magenta

$LOGIC_B64 = "ICAgICMgLS0tLSBQT1BVUCBOT1RJQ0UgTE9HSUMgKGJ1eSBudW1iZXIgcGFnZSkgLS0tLQogICAgIyBTaG93cyBvbiBmaXJzdCB2aXNpdCAvIGFmdGVyIGxvZ2luIChuZXcgc2Vzc2lvbikuIE9uY2UgZGlzbWlzc2VkLAogICAgIyBzdGF5cyBoaWRkZW4gZm9yIDIgaG91cnMsIHRoZW4gc2hvd3MgYWdhaW4gb24gdGhlIG5leHQgdmlzaXQuCiAgICBzaG93X3Ntc19ub3RpY2UgPSBUcnVlCiAgICBzbXNfbm90aWNlX2Rpc21pc3NlZCA9IHJlcXVlc3Quc2Vzc2lvbi5nZXQoInNtc19ub3RpY2VfZGlzbWlzc2VkX3RzIikKICAgIGlmIHNtc19ub3RpY2VfZGlzbWlzc2VkOgogICAgICAgIHRyeToKICAgICAgICAgICAgaWYgdGltZXpvbmUubm93KCkudGltZXN0YW1wKCkgLSBmbG9hdChzbXNfbm90aWNlX2Rpc21pc3NlZCkgPCAyICogNjAgKiA2MDoKICAgICAgICAgICAgICAgIHNob3dfc21zX25vdGljZSA9IEZhbHNlCiAgICAgICAgZXhjZXB0IChWYWx1ZUVycm9yLCBUeXBlRXJyb3IpOgogICAgICAgICAgICBzaG93X3Ntc19ub3RpY2UgPSBUcnVlCiAgICAjIC0tLS0gRU5EIFBPUFVQIE5PVElDRSBMT0dJQyAtLS0tCgo="
$DISMISS_B64 = "CgoKQGxvZ2luX3JlcXVpcmVkCmRlZiBkaXNtaXNzX3Ntc19ub3RpY2UocmVxdWVzdCk6CiAgICAiIiJDYWxsZWQgd2hlbiB0aGUgdXNlciBjbG9zZXMgdGhlIEJ1eSBOdW1iZXIgcG9wdXAuCiAgICBTdG9yZXMgdGhlIGRpc21pc3MgdGltZSBzbyB0aGUgbm90aWNlIHJlYXBwZWFycyBhZnRlciAyIGhvdXJzLiIiIgogICAgaWYgcmVxdWVzdC5tZXRob2QgPT0gJ1BPU1QnOgogICAgICAgIHJlcXVlc3Quc2Vzc2lvblsnc21zX25vdGljZV9kaXNtaXNzZWRfdHMnXSA9IHRpbWV6b25lLm5vdygpLnRpbWVzdGFtcCgpCgogICAgICAgICMgQUpBWCBkaXNtaXNzIC0gbm8gcGFnZSByZWxvYWQKICAgICAgICBpZiAoCiAgICAgICAgICAgIHJlcXVlc3QuaGVhZGVycy5nZXQoJ1gtUmVxdWVzdGVkLVdpdGgnKSA9PSAnWE1MSHR0cFJlcXVlc3QnCiAgICAgICAgICAgIG9yIHJlcXVlc3QuUE9TVC5nZXQoImFqYXgiKSA9PSAiMSIKICAgICAgICApOgogICAgICAgICAgICByZXR1cm4gSnNvblJlc3BvbnNlKHsic3VjY2VzcyI6IFRydWV9KQoKICAgIHJldHVybiByZWRpcmVjdCgnc21zJyk="
$URL_B64 = "ICAgIHBhdGgoJ2Rpc21pc3Mtc21zLW5vdGljZS8nLCB2aWV3cy5kaXNtaXNzX3Ntc19ub3RpY2UsIG5hbWU9J2Rpc21pc3Nfc21zX25vdGljZScpLA=="
$INCLUDE_B64 = "Cgo8IS0tID09PT09PT09PT09PT09PT09IEJVWSBOVU1CRVIgTk9USUNFIFBPUFVQICgyLWhvdXIgZGlzbWlzcyBjeWNsZSkgPT09PT09PT09PT09PT09PT0gLS0+CnslIGlmIHNob3dfc21zX25vdGljZSAlfQp7JSBpbmNsdWRlICdwYW5lbC9pbmNsdWRlcy9zbXNfbm90aWNlX21vZGFsLmh0bWwnICV9CnslIGVuZGlmICV9Cg=="
$MODAL_B64 = "eyUgbG9hZCBzdGF0aWMgJX0KCnslIGlmIHNob3dfc21zX25vdGljZSAlfQo8IS0tID09PT09PT09PT09PT09PT09IEJVWSBOVU1CRVIgTk9USUNFIE1PREFMICgyLWhvdXIgY3ljbGUpID09PT09PT09PT09PT09PT09IC0tPgo8ZGl2IGNsYXNzPSJzbXMtbm90aWNlLW1vZGFsIiBpZD0ic21zTm90aWNlTW9kYWwiIHJvbGU9ImRpYWxvZyIgYXJpYS1tb2RhbD0idHJ1ZSIgYXJpYS1sYWJlbGxlZGJ5PSJzbXNOb3RpY2VUaXRsZSI+CiAgICA8ZGl2IGNsYXNzPSJzbXMtbm90aWNlLWJveCI+CgogICAgICAgIDxkaXYgY2xhc3M9InNtcy1ub3RpY2UtaGVhZGVyIj4KICAgICAgICAgICAgPGRpdiBjbGFzcz0ic21zLW5vdGljZS1pY29uLXdyYXAiPgogICAgICAgICAgICAgICAgPGkgY2xhc3M9ImZhLXNvbGlkIGZhLXRyaWFuZ2xlLWV4Y2xhbWF0aW9uIj48L2k+CiAgICAgICAgICAgIDwvZGl2PgogICAgICAgICAgICA8aDIgaWQ9InNtc05vdGljZVRpdGxlIj5JbXBvcnRhbnQgTm90aWNlPC9oMj4KICAgICAgICAgICAgPHAgY2xhc3M9InNtcy1ub3RpY2Utc3ViIj5SZWFkIGJlZm9yZSBwdXJjaGFzZSE8L3A+CiAgICAgICAgPC9kaXY+CgogICAgICAgIDxkaXYgY2xhc3M9InNtcy1ub3RpY2UtYm9keSI+CiAgICAgICAgICAgIDxwIGNsYXNzPSJzbi1sZWFkIj4KICAgICAgICAgICAgICAgIFRvIGF2b2lkIGlzc3VlcyB3aGVuIHB1cmNoYXNpbmcgYW5kIHJlZ2lzdGVyaW5nIG51bWJlcnMsCiAgICAgICAgICAgICAgICBraW5kbHkgZm9sbG93IHRoZXNlIGluc3RydWN0aW9uczoKICAgICAgICAgICAgPC9wPgoKICAgICAgICAgICAgPHVsIGNsYXNzPSJzbi1saXN0Ij4KICAgICAgICAgICAgICAgIDxsaT4KICAgICAgICAgICAgICAgICAgICA8c3BhbiBjbGFzcz0ic24tbnVtIj4xPC9zcGFuPgogICAgICAgICAgICAgICAgICAgIDxzcGFuPkNvbm5lY3QgYSA8c3Ryb25nPlBBSUQgVlBOPC9zdHJvbmc+IHRvIHRoZSBjb3VudHJ5IG9mIHRoZSBudW1iZXIgeW91IHdhbnQgdG8gcHVyY2hhc2UgKFVTQSBudW1iZXIgPSBVU0EgVlBOLCBVSyBudW1iZXIgPSBVSyBWUE4sIGV0Yy4pLjwvc3Bhbj4KICAgICAgICAgICAgICAgIDwvbGk+CiAgICAgICAgICAgICAgICA8bGk+CiAgICAgICAgICAgICAgICAgICAgPHNwYW4gY2xhc3M9InNuLW51bSI+Mjwvc3Bhbj4KICAgICAgICAgICAgICAgICAgICA8c3Bhbj5DbGVhciB5b3VyIFdoYXRzQXBwIGNhY2hlIGFuZCBhcHAgZGF0YSBiZWZvcmUgcmVnaXN0ZXJpbmcgYW5vdGhlciBudW1iZXIuPC9zcGFuPgogICAgICAgICAgICAgICAgPC9saT4KICAgICAgICAgICAgICAgIDxsaT4KICAgICAgICAgICAgICAgICAgICA8c3BhbiBjbGFzcz0ic24tbnVtIj4zPC9zcGFuPgogICAgICAgICAgICAgICAgICAgIDxzcGFuPlVuaW5zdGFsbCBhbmQgcmVpbnN0YWxsIFdoYXRzQXBwIGJlZm9yZSB1c2luZyBhIG5ldyBudW1iZXIuPC9zcGFuPgogICAgICAgICAgICAgICAgPC9saT4KICAgICAgICAgICAgICAgIDxsaT4KICAgICAgICAgICAgICAgICAgICA8c3BhbiBjbGFzcz0ic24tbnVtIj40PC9zcGFuPgogICAgICAgICAgICAgICAgICAgIDxzcGFuPjxzdHJvbmc+RE8gTk9UIFNZTkMgVE9PIE1BTlkgQ09OVEFDVFM8L3N0cm9uZz4gdG8geW91ciBXaGF0c0FwcC4gQXZvaWQgdXBsb2FkaW5nIGxhcmdlIGNvbnRhY3QgbGlzdHMsIGFzIHRoaXMgbWF5IGFmZmVjdCBhcHAgcGVyZm9ybWFuY2UuPC9zcGFuPgogICAgICAgICAgICAgICAgPC9saT4KICAgICAgICAgICAgICAgIDxsaT4KICAgICAgICAgICAgICAgICAgICA8c3BhbiBjbGFzcz0ic24tbnVtIj41PC9zcGFuPgogICAgICAgICAgICAgICAgICAgIDxzcGFuPkFsd2F5cyBlbnN1cmUgeW91ciBWUE4gY291bnRyeSBtYXRjaGVzIHlvdXIgc2VsZWN0ZWQgbnVtYmVyJ3MgY291bnRyeS48L3NwYW4+CiAgICAgICAgICAgICAgICA8L2xpPgogICAgICAgICAgICA8L3VsPgoKICAgICAgICAgICAgPHAgY2xhc3M9InNuLXdhcm5pbmciPgogICAgICAgICAgICAgICAgPGkgY2xhc3M9ImZhLXNvbGlkIGZhLWNpcmNsZS1leGNsYW1hdGlvbiI+PC9pPgogICAgICAgICAgICAgICAgPHNwYW4+RmFpbHVyZSB0byBmb2xsb3cgdGhlc2UgZ3VpZGVsaW5lcyBtYXkgbGVhZCB0byByZWdpc3RyYXRpb24gcHJvYmxlbXMuPC9zcGFuPgogICAgICAgICAgICA8L3A+CgogICAgICAgICAgICA8cCBjbGFzcz0ic24tdGhhbmtzIj5UaGFuayB5b3UgZm9yIGNob29zaW5nIEFCRiBWZXJpZnkhIOKdpO+4jzwvcD4KICAgICAgICA8L2Rpdj4KCiAgICAgICAgPGRpdiBjbGFzcz0ic21zLW5vdGljZS1hY3Rpb25zIj4KICAgICAgICAgICAgPGZvcm0gYWN0aW9uPSJ7JSB1cmwgJ2Rpc21pc3Nfc21zX25vdGljZScgJX0iIG1ldGhvZD0icG9zdCIgY2xhc3M9InNuLWRpc21pc3MtZm9ybSIgaWQ9InNtc05vdGljZURpc21pc3NGb3JtIj4KICAgICAgICAgICAgICAgIHslIGNzcmZfdG9rZW4gJX0KICAgICAgICAgICAgICAgIDxidXR0b24gdHlwZT0ic3VibWl0IiBjbGFzcz0ic24tYnRuIHNuLWdvdGl0IiBpZD0ic21zTm90aWNlR290SXRCdG4iPgogICAgICAgICAgICAgICAgICAgIEdvdCBpdCwgdGhhbmtzIQogICAgICAgICAgICAgICAgPC9idXR0b24+CiAgICAgICAgICAgIDwvZm9ybT4KICAgICAgICA8L2Rpdj4KCiAgICA8L2Rpdj4KPC9kaXY+Cgo8c3R5bGU+Ci8qID09PT09IGJ1eS1udW1iZXIgbm90aWNlOiBkYXJrIGRlZmF1bHQsIGJvZHkubGlnaHQgPSBsaWdodCB0aGVtZSA9PT09PSAqLwouc21zLW5vdGljZS1tb2RhbCB7CiAgICAtLXNuLWNhcmQ6ICMxMTE4Mjc7CiAgICAtLXNuLXRleHQ6ICNlNWU3ZWI7CiAgICAtLXNuLW11dGVkOiAjOWNhM2FmOwogICAgLS1zbi1ib3JkZXI6ICMxZjI5Mzc7CiAgICAtLXNuLXNvZnQ6IHJnYmEoMjU1LCAyNTUsIDI1NSwgLjA0KTsKICAgIC0tc24tZ3JhZDogbGluZWFyLWdyYWRpZW50KDEzNWRlZywgIzM4YmRmOCwgIzgxOGNmOCk7CiAgICAtLXNuLW51bS1iZzogcmdiYSg1NiwgMTg5LCAyNDgsIC4xNik7CiAgICAtLXNuLW51bS1mZzogIzdkZDNmYzsKICAgIC0tc24td2Fybi1iZzogcmdiYSgyNTEsIDE5MSwgMzYsIC4xMCk7CiAgICAtLXNuLXdhcm4tYmQ6IHJnYmEoMjUxLCAxOTEsIDM2LCAuMzApOwogICAgLS1zbi13YXJuLWZnOiAjZmNkMzRkOwp9CmJvZHkubGlnaHQgLnNtcy1ub3RpY2UtbW9kYWwgewogICAgLS1zbi1jYXJkOiAjZmZmZmZmOwogICAgLS1zbi10ZXh0OiAjMGYxNzJhOwogICAgLS1zbi1tdXRlZDogIzY0NzQ4YjsKICAgIC0tc24tYm9yZGVyOiAjZTJlOGYwOwogICAgLS1zbi1zb2Z0OiAjZjhmYWZjOwogICAgLS1zbi1ncmFkOiBsaW5lYXItZ3JhZGllbnQoMTM1ZGVnLCAjMGVhNWU5LCAjNjM2NmYxKTsKICAgIC0tc24tbnVtLWJnOiByZ2JhKDE0LCAxNjUsIDIzMywgLjEyKTsKICAgIC0tc24tbnVtLWZnOiAjMDI4NGM3OwogICAgLS1zbi13YXJuLWJnOiAjZmZmYmViOwogICAgLS1zbi13YXJuLWJkOiAjZmRlNjhhOwogICAgLS1zbi13YXJuLWZnOiAjYjQ1MzA5Owp9Cgouc21zLW5vdGljZS1tb2RhbCB7CiAgICBwb3NpdGlvbjogZml4ZWQ7CiAgICBpbnNldDogMDsKICAgIHotaW5kZXg6IDk5OTk5OwogICAgZGlzcGxheTogZmxleDsKICAgIGFsaWduLWl0ZW1zOiBjZW50ZXI7CiAgICBqdXN0aWZ5LWNvbnRlbnQ6IGNlbnRlcjsKICAgIHBhZGRpbmc6IDFyZW07CiAgICBiYWNrZ3JvdW5kOiByZ2JhKDIsIDYsIDIzLCAuNzIpOwogICAgYmFja2Ryb3AtZmlsdGVyOiBibHVyKDRweCk7CiAgICBvcGFjaXR5OiAwOwogICAgdmlzaWJpbGl0eTogaGlkZGVuOwogICAgdHJhbnNpdGlvbjogb3BhY2l0eSAuM3MgZWFzZSwgdmlzaWJpbGl0eSAuM3MgZWFzZTsKfQouc21zLW5vdGljZS1tb2RhbC5zaG93IHsgb3BhY2l0eTogMTsgdmlzaWJpbGl0eTogdmlzaWJsZTsgfQoKLnNtcy1ub3RpY2UtYm94IHsKICAgIHdpZHRoOiAxMDAlOwogICAgbWF4LXdpZHRoOiA0MzBweDsKICAgIG1heC1oZWlnaHQ6IGNhbGMoMTAwdmggLSAycmVtKTsKICAgIG1heC1oZWlnaHQ6IGNhbGMoMTAwZHZoIC0gMnJlbSk7CiAgICBkaXNwbGF5OiBmbGV4OwogICAgZmxleC1kaXJlY3Rpb246IGNvbHVtbjsKICAgIGJhY2tncm91bmQ6IHZhcigtLXNuLWNhcmQpOwogICAgYm9yZGVyOiAxcHggc29saWQgdmFyKC0tc24tYm9yZGVyKTsKICAgIGJvcmRlci1yYWRpdXM6IDE4cHg7CiAgICBib3gtc2hhZG93OiAwIDI0cHggNjBweCByZ2JhKDAsIDAsIDAsIC4zNSk7CiAgICBvdmVyZmxvdzogaGlkZGVuOwogICAgdHJhbnNmb3JtOiBzY2FsZSguOTIpOwogICAgdHJhbnNpdGlvbjogdHJhbnNmb3JtIC4zcyBlYXNlOwp9Ci5zbXMtbm90aWNlLW1vZGFsLnNob3cgLnNtcy1ub3RpY2UtYm94IHsgdHJhbnNmb3JtOiBzY2FsZSgxKTsgfQoKLyogLS0tLSBoZWFkZXIgLS0tLSAqLwouc21zLW5vdGljZS1oZWFkZXIgewogICAgZmxleDogMCAwIGF1dG87CiAgICBiYWNrZ3JvdW5kOiB2YXIoLS1zbi1ncmFkKTsKICAgIGNvbG9yOiAjZmZmOwogICAgdGV4dC1hbGlnbjogY2VudGVyOwogICAgcGFkZGluZzogMS4zNXJlbSAxLjRyZW0gMS4wNXJlbTsKICAgIGRpc3BsYXk6IGZsZXg7CiAgICBmbGV4LWRpcmVjdGlvbjogY29sdW1uOwogICAgYWxpZ24taXRlbXM6IGNlbnRlcjsKfQouc21zLW5vdGljZS1pY29uLXdyYXAgewogICAgd2lkdGg6IDUycHg7CiAgICBoZWlnaHQ6IDUycHg7CiAgICBiYWNrZ3JvdW5kOiByZ2JhKDI1NSwgMjU1LCAyNTUsIC4xOCk7CiAgICBib3JkZXI6IDFweCBzb2xpZCByZ2JhKDI1NSwgMjU1LCAyNTUsIC4zNSk7CiAgICBib3JkZXItcmFkaXVzOiA1MCU7CiAgICBkaXNwbGF5OiBmbGV4OwogICAgYWxpZ24taXRlbXM6IGNlbnRlcjsKICAgIGp1c3RpZnktY29udGVudDogY2VudGVyOwogICAgbWFyZ2luLWJvdHRvbTogLjY1cmVtOwogICAgYm94LXNoYWRvdzogMCA0cHggMTRweCByZ2JhKDAsIDAsIDAsIC4xOCk7Cn0KLnNtcy1ub3RpY2UtaWNvbi13cmFwIGkgeyBmb250LXNpemU6IDEuMzVyZW07IGNvbG9yOiAjZmZmOyB9Ci5zbXMtbm90aWNlLWhlYWRlciBoMiB7CiAgICBtYXJnaW46IDA7CiAgICBmb250LXNpemU6IDEuMjhyZW07CiAgICBmb250LXdlaWdodDogODAwOwogICAgbGV0dGVyLXNwYWNpbmc6IC4wMmVtOwogICAgdGV4dC10cmFuc2Zvcm06IHVwcGVyY2FzZTsKfQouc21zLW5vdGljZS1zdWIgewogICAgbWFyZ2luOiAuM3JlbSAwIDA7CiAgICBmb250LXNpemU6IC44MnJlbTsKICAgIGZvbnQtd2VpZ2h0OiA2MDA7CiAgICBsZXR0ZXItc3BhY2luZzogLjA1ZW07CiAgICB0ZXh0LXRyYW5zZm9ybTogdXBwZXJjYXNlOwogICAgb3BhY2l0eTogLjkyOwp9CgovKiAtLS0tIGJvZHkgKHNjcm9sbHMgd2hlbiB0YWxsKSAtLS0tICovCi5zbXMtbm90aWNlLWJvZHkgewogICAgcGFkZGluZzogMS4xNXJlbSAxLjI1cmVtIC40cmVtOwogICAgb3ZlcmZsb3cteTogYXV0bzsKICAgIG92ZXJzY3JvbGwtYmVoYXZpb3I6IGNvbnRhaW47Cn0KLnNuLWxlYWQgewogICAgbWFyZ2luOiAwIDAgLjhyZW07CiAgICBmb250LXNpemU6IC44OHJlbTsKICAgIGxpbmUtaGVpZ2h0OiAxLjU1OwogICAgY29sb3I6IHZhcigtLXNuLW11dGVkKTsKfQoKLnNuLWxpc3QgewogICAgbGlzdC1zdHlsZTogbm9uZTsKICAgIG1hcmdpbjogMDsKICAgIHBhZGRpbmc6IDA7CiAgICBkaXNwbGF5OiBmbGV4OwogICAgZmxleC1kaXJlY3Rpb246IGNvbHVtbjsKICAgIGdhcDogLjU1cmVtOwp9Ci5zbi1saXN0IGxpIHsKICAgIGRpc3BsYXk6IGZsZXg7CiAgICBhbGlnbi1pdGVtczogZmxleC1zdGFydDsKICAgIGdhcDogLjZyZW07CiAgICBwYWRkaW5nOiAuNnJlbSAuN3JlbTsKICAgIGJhY2tncm91bmQ6IHZhcigtLXNuLXNvZnQpOwogICAgYm9yZGVyOiAxcHggc29saWQgdmFyKC0tc24tYm9yZGVyKTsKICAgIGJvcmRlci1yYWRpdXM6IDExcHg7CiAgICBmb250LXNpemU6IC44NnJlbTsKICAgIGxpbmUtaGVpZ2h0OiAxLjU7CiAgICBjb2xvcjogdmFyKC0tc24tdGV4dCk7Cn0KLnNuLW51bSB7CiAgICBmbGV4OiAwIDAgYXV0bzsKICAgIHdpZHRoOiAyMnB4OwogICAgaGVpZ2h0OiAyMnB4OwogICAgbWFyZ2luLXRvcDogLjA1cmVtOwogICAgYm9yZGVyLXJhZGl1czogN3B4OwogICAgYmFja2dyb3VuZDogdmFyKC0tc24tbnVtLWJnKTsKICAgIGNvbG9yOiB2YXIoLS1zbi1udW0tZmcpOwogICAgZm9udC1zaXplOiAuNzRyZW07CiAgICBmb250LXdlaWdodDogODAwOwogICAgZGlzcGxheTogaW5saW5lLWZsZXg7CiAgICBhbGlnbi1pdGVtczogY2VudGVyOwogICAganVzdGlmeS1jb250ZW50OiBjZW50ZXI7Cn0KLnNuLWxpc3Qgc3Ryb25nIHsgZm9udC13ZWlnaHQ6IDcwMDsgfQoKLnNuLXdhcm5pbmcgewogICAgZGlzcGxheTogZmxleDsKICAgIGFsaWduLWl0ZW1zOiBmbGV4LXN0YXJ0OwogICAgZ2FwOiAuNTVyZW07CiAgICBtYXJnaW46IC44NXJlbSAwIDA7CiAgICBwYWRkaW5nOiAuNjVyZW0gLjc1cmVtOwogICAgYmFja2dyb3VuZDogdmFyKC0tc24td2Fybi1iZyk7CiAgICBib3JkZXI6IDFweCBzb2xpZCB2YXIoLS1zbi13YXJuLWJkKTsKICAgIGJvcmRlci1yYWRpdXM6IDExcHg7CiAgICBmb250LXNpemU6IC44NHJlbTsKICAgIGxpbmUtaGVpZ2h0OiAxLjU7CiAgICBmb250LXdlaWdodDogNjAwOwogICAgY29sb3I6IHZhcigtLXNuLXdhcm4tZmcpOwp9Ci5zbi13YXJuaW5nIGkgeyBmbGV4OiAwIDAgYXV0bzsgbWFyZ2luLXRvcDogLjE1cmVtOyB9Cgouc24tdGhhbmtzIHsKICAgIG1hcmdpbjogLjlyZW0gMCAuNHJlbTsKICAgIHRleHQtYWxpZ246IGNlbnRlcjsKICAgIGZvbnQtc2l6ZTogLjlyZW07CiAgICBmb250LXdlaWdodDogNzAwOwogICAgY29sb3I6IHZhcigtLXNuLXRleHQpOwp9CgovKiAtLS0tIGFjdGlvbnMgLS0tLSAqLwouc21zLW5vdGljZS1hY3Rpb25zIHsKICAgIGZsZXg6IDAgMCBhdXRvOwogICAgcGFkZGluZzogLjVyZW0gMS4yNXJlbSAxLjJyZW07Cn0KLnNuLWRpc21pc3MtZm9ybSB7IGRpc3BsYXk6IGJsb2NrOyB3aWR0aDogMTAwJTsgbWFyZ2luOiAwOyB9Ci5zbi1idG4gewogICAgZGlzcGxheTogZmxleDsKICAgIGFsaWduLWl0ZW1zOiBjZW50ZXI7CiAgICBqdXN0aWZ5LWNvbnRlbnQ6IGNlbnRlcjsKICAgIGdhcDogLjVyZW07CiAgICB3aWR0aDogMTAwJTsKICAgIHBhZGRpbmc6IC44NXJlbTsKICAgIGJvcmRlci1yYWRpdXM6IDExcHg7CiAgICBmb250LXdlaWdodDogNzAwOwogICAgZm9udC1zaXplOiAuOTVyZW07CiAgICBjdXJzb3I6IHBvaW50ZXI7CiAgICB0cmFuc2l0aW9uOiBmaWx0ZXIgLjJzIGVhc2UsIHRyYW5zZm9ybSAuMnMgZWFzZTsKfQouc24tZ290aXQgewogICAgYmFja2dyb3VuZDogdmFyKC0tc24tZ3JhZCk7CiAgICBjb2xvcjogI2ZmZjsKICAgIGJvcmRlcjogbm9uZTsKICAgIGJveC1zaGFkb3c6IDAgNHB4IDE0cHggcmdiYSg1NiwgMTg5LCAyNDgsIC4yNSk7Cn0KLnNuLWdvdGl0OmhvdmVyIHsgZmlsdGVyOiBicmlnaHRuZXNzKDEuMSk7IHRyYW5zZm9ybTogdHJhbnNsYXRlWSgtMXB4KTsgfQouc24tZ290aXQ6ZGlzYWJsZWQgeyBvcGFjaXR5OiAuNzsgY3Vyc29yOiBkZWZhdWx0OyB0cmFuc2Zvcm06IG5vbmU7IH0KCi8qIC0tLS0gcmVzcG9uc2l2ZSAtLS0tICovCkBtZWRpYSAobWF4LXdpZHRoOiA1NzZweCkgewogICAgLnNtcy1ub3RpY2UtbW9kYWwgeyBwYWRkaW5nOiAuNjVyZW07IH0KICAgIC5zbXMtbm90aWNlLWJveCB7IGJvcmRlci1yYWRpdXM6IDE2cHg7IH0KICAgIC5zbXMtbm90aWNlLWhlYWRlciB7IHBhZGRpbmc6IDEuMTVyZW0gMS4xcmVtIC45cmVtOyB9CiAgICAuc21zLW5vdGljZS1oZWFkZXIgaDIgeyBmb250LXNpemU6IDEuMTJyZW07IH0KICAgIC5zbXMtbm90aWNlLWJvZHkgeyBwYWRkaW5nOiAxcmVtIC45NXJlbSAuM3JlbTsgfQogICAgLnNtcy1ub3RpY2UtYWN0aW9ucyB7IHBhZGRpbmc6IC40NXJlbSAuOTVyZW0gMXJlbTsgfQogICAgLnNuLWxpc3QgbGkgeyBmb250LXNpemU6IC44NHJlbTsgfQp9CkBtZWRpYSAocHJlZmVycy1yZWR1Y2VkLW1vdGlvbjogcmVkdWNlKSB7CiAgICAuc21zLW5vdGljZS1tb2RhbCwKICAgIC5zbXMtbm90aWNlLWJveCwKICAgIC5zbi1idG4geyB0cmFuc2l0aW9uOiBub25lOyB9Cn0KPC9zdHlsZT4KCjxzY3JpcHQ+CihmdW5jdGlvbiAoKSB7CiAgICAidXNlIHN0cmljdCI7CgogICAgdmFyIG0gPSBkb2N1bWVudC5nZXRFbGVtZW50QnlJZCgnc21zTm90aWNlTW9kYWwnKTsKICAgIHZhciBkaXNtaXNzRm9ybSA9IGRvY3VtZW50LmdldEVsZW1lbnRCeUlkKCdzbXNOb3RpY2VEaXNtaXNzRm9ybScpOwogICAgdmFyIGdvdEl0QnRuID0gZG9jdW1lbnQuZ2V0RWxlbWVudEJ5SWQoJ3Ntc05vdGljZUdvdEl0QnRuJyk7CiAgICBpZiAoIW0gfHwgIWRpc21pc3NGb3JtKSByZXR1cm47CgogICAgdmFyIGRpc21pc3NlZCA9IGZhbHNlOwoKICAgIGZ1bmN0aW9uIGRpc21pc3MoKSB7CiAgICAgICAgaWYgKGRpc21pc3NlZCkgcmV0dXJuOwogICAgICAgIGRpc21pc3NlZCA9IHRydWU7CiAgICAgICAgbS5jbGFzc0xpc3QucmVtb3ZlKCdzaG93Jyk7CiAgICAgICAgdmFyIGZvcm1EYXRhID0gbmV3IEZvcm1EYXRhKGRpc21pc3NGb3JtKTsKICAgICAgICBmb3JtRGF0YS5hcHBlbmQoJ2FqYXgnLCAnMScpOwogICAgICAgIGZldGNoKGRpc21pc3NGb3JtLmFjdGlvbiwgewogICAgICAgICAgICBtZXRob2Q6ICdQT1NUJywKICAgICAgICAgICAgYm9keTogZm9ybURhdGEsCiAgICAgICAgICAgIGhlYWRlcnM6IHsgJ1gtUmVxdWVzdGVkLVdpdGgnOiAnWE1MSHR0cFJlcXVlc3QnIH0sCiAgICAgICAgICAgIGtlZXBhbGl2ZTogdHJ1ZQogICAgICAgIH0pLmNhdGNoKGZ1bmN0aW9uICgpIHsgLyogb2ZmbGluZSAtIHRpbWVyIHNpbXBseSBydW5zIGFnYWluIG5leHQgdmlzaXQgKi8gfSk7CiAgICB9CgogICAgc2V0VGltZW91dChmdW5jdGlvbiAoKSB7IG0uY2xhc3NMaXN0LmFkZCgnc2hvdycpOyB9LCAzMDApOwoKICAgIC8qIGFueSBjbG9zZSBwYXRoIChidXR0b24sIG92ZXJsYXkgdGFwLCBFc2NhcGUpIGNvdW50cyBhcyBzZWVuLAogICAgICAgc28gdGhlIHBvcHVwIGNvbWVzIGJhY2sgYWZ0ZXIgMiBob3VycyAtIG5vdCBvbiBldmVyeSB2aXNpdCAqLwogICAgZGlzbWlzc0Zvcm0uYWRkRXZlbnRMaXN0ZW5lcignc3VibWl0JywgZnVuY3Rpb24gKGUpIHsKICAgICAgICBlLnByZXZlbnREZWZhdWx0KCk7CiAgICAgICAgaWYgKGdvdEl0QnRuKSBnb3RJdEJ0bi5kaXNhYmxlZCA9IHRydWU7CiAgICAgICAgZGlzbWlzcygpOwogICAgfSk7CiAgICBtLmFkZEV2ZW50TGlzdGVuZXIoJ2NsaWNrJywgZnVuY3Rpb24gKGUpIHsKICAgICAgICBpZiAoZS50YXJnZXQgPT09IG0pIGRpc21pc3MoKTsKICAgIH0pOwogICAgZG9jdW1lbnQuYWRkRXZlbnRMaXN0ZW5lcigna2V5ZG93bicsIGZ1bmN0aW9uIChlKSB7CiAgICAgICAgaWYgKGUua2V5ID09PSAnRXNjYXBlJykgZGlzbWlzcygpOwogICAgfSk7Cn0pKCk7Cjwvc2NyaXB0Pgp7JSBlbmRpZiAlfQo="

$changed = @()

# ============================================================================
# STEP 1 - accounts\views.py : 2-hour logic + context flag + dismiss endpoint
# ============================================================================
Write-Host ""
Write-Host "1. accounts\views.py" -ForegroundColor Cyan
$viewsRel = 'accounts\views.py'
$viewsPath = Join-Path $root $viewsRel
if (-not (Test-Path $viewsPath)) {
    Write-Host "ERROR: $viewsRel not found - run this from the ABFverify project root." -ForegroundColor Red
    exit 1
}
$t = Read-Any $viewsPath
if ($t.Contains('sms_notice_dismissed_ts')) {
    Write-Host "[skip] notice logic already present" -ForegroundColor DarkGray
} else {
    $wasCrlf = $t.Contains("`r`n")
    $w = $t -replace "`r`n", "`n"
    $problems = @()

    $anchorOrders = '    # Load all active orders (waiting + received)'
    if ((Count-Occurrences $w $anchorOrders) -ne 1) { $problems += "orders anchor found " + (Count-Occurrences $w $anchorOrders) + " times (expected 1)" }

    $ctxOld = '        "panel/sms.html",' + "`n" +
              '        {' + "`n" +
              '            "user_wallet": wallet,' + "`n" +
              '            "active_orders": active_orders,' + "`n" +
              '        },'
    if ((Count-Occurrences $w $ctxOld) -ne 1) { $problems += "sms render block not found exactly once" }

    $anchorRedirect = "    return redirect('services')"
    if ((Count-Occurrences $w $anchorRedirect) -ne 1) { $problems += "dismiss_notice redirect found " + (Count-Occurrences $w $anchorRedirect) + " times (expected 1)" }

    if ($problems.Count -gt 0) {
        Write-Host "WARNING: accounts\views.py differs from what this updater expects:" -ForegroundColor Yellow
        foreach ($p in $problems) { Write-Host "  - $p" -ForegroundColor Yellow }
        Write-Host "  views.py was NOT modified. Send me the file and I will adjust the patch." -ForegroundColor Yellow
    } else {
        Backup-Once $viewsPath
        $w = $w.Replace($anchorOrders, (Decode $LOGIC_B64) + $anchorOrders)
        $ctxNew = $ctxOld.Replace('            "active_orders": active_orders,',
                                  '            "active_orders": active_orders,' + "`n" + '            "show_sms_notice": show_sms_notice,')
        $w = $w.Replace($ctxOld, $ctxNew)
        $w = $w.Replace($anchorRedirect, $anchorRedirect + (Decode $DISMISS_B64))
        if ($wasCrlf) { $w = $w -replace "`n", "`r`n" }
        Write-Utf8 $viewsPath $w
        $changed += $viewsRel
        Write-Host "[ok] 2-hour notice logic + dismiss_sms_notice view added" -ForegroundColor Green
    }
}

# ============================================================================
# STEP 2 - accounts\urls.py : dismiss route
# ============================================================================
Write-Host ""
Write-Host "2. accounts\urls.py" -ForegroundColor Cyan
$urlsRel = 'accounts\urls.py'
$urlsPath = Join-Path $root $urlsRel
if (-not (Test-Path $urlsPath)) {
    Write-Host "ERROR: $urlsRel not found." -ForegroundColor Red
    exit 1
}
$u = Read-Any $urlsPath
if ($u.Contains('dismiss_sms_notice')) {
    Write-Host "[skip] dismiss route already present" -ForegroundColor DarkGray
} else {
    $anchorUrl = "    path('dismiss-notice/', views.dismiss_notice, name='dismiss_notice'),"
    if ((Count-Occurrences $u $anchorUrl) -ne 1) {
        Write-Host "WARNING: dismiss-notice route not found exactly once - urls.py NOT modified." -ForegroundColor Yellow
    } else {
        Backup-Once $urlsPath
        $u2 = $u -replace "`r`n", "`n"
        $u2 = $u2.Replace($anchorUrl, $anchorUrl + "`n" + (Decode $URL_B64))
        if ($u.Contains("`r`n")) { $u2 = $u2 -replace "`n", "`r`n" }
        Write-Utf8 $urlsPath $u2
        $changed += $urlsRel
        Write-Host "[ok] dismiss-sms-notice route added" -ForegroundColor Green
    }
}

# ============================================================================
# STEP 3 - templates\panel\includes\sms_notice_modal.html  (NEW file)
# ============================================================================
Write-Host ""
Write-Host "3. templates\panel\includes\sms_notice_modal.html" -ForegroundColor Cyan
$incDir = Join-Path $root 'templates\panel\includes'
$modalRel = 'templates\panel\includes\sms_notice_modal.html'
$modalPath = Join-Path $root $modalRel
if (Test-Path $modalPath) {
    Write-Host "[skip] modal template already exists" -ForegroundColor DarkGray
} elseif (-not (Test-Path $incDir)) {
    Write-Host "WARNING: templates\panel\includes not found - modal NOT created." -ForegroundColor Yellow
} else {
    Write-Utf8 $modalPath (Decode $MODAL_B64)
    $changed += $modalRel
    Write-Host "[ok] popup card template created (theme-aware, centered, responsive)" -ForegroundColor Green
}

# ============================================================================
# STEP 4 - templates\panel\sms.html : include the popup
# ============================================================================
Write-Host ""
Write-Host "4. templates\panel\sms.html" -ForegroundColor Cyan
$smsRel = 'templates\panel\sms.html'
$smsPath = Join-Path $root $smsRel
if (-not (Test-Path $smsPath)) {
    Write-Host "ERROR: $smsRel not found." -ForegroundColor Red
    exit 1
}
$s = Read-Any $smsPath
if ($s.Contains('sms_notice_modal')) {
    Write-Host "[skip] popup already included" -ForegroundColor DarkGray
} else {
    $anchorCss = '<link rel="stylesheet" href="{% static ''css/sms.css'' %}?v=2">'
    if ((Count-Occurrences $s $anchorCss) -ne 1) {
        Write-Host "WARNING: sms.css link not found exactly once - sms.html NOT modified." -ForegroundColor Yellow
        Write-Host "  Send me templates\panel\sms.html and I will adjust the patch." -ForegroundColor Yellow
    } else {
        Backup-Once $smsPath
        $s2 = $s -replace "`r`n", "`n"
        $s2 = $s2.Replace($anchorCss, $anchorCss + (Decode $INCLUDE_B64))
        if ($s.Contains("`r`n")) { $s2 = $s2 -replace "`n", "`r`n" }
        Write-Utf8 $smsPath $s2
        $changed += $smsRel
        Write-Host "[ok] popup included on the Buy Number page" -ForegroundColor Green
    }
}

# ============================================================================
# STEP 5 - commit and push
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
    git commit -m "Buy Number page: important-notice popup (2-hour session cycle)"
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
Write-Host "No database changes and no static files, so NO migrate and NO" -ForegroundColor Green
Write-Host "collectstatic are needed - just wait for Render 'Deploy live'." -ForegroundColor Green
Write-Host ""
Write-Host "Then open the Buy Number page: the notice pops up. After it is" -ForegroundColor Cyan
Write-Host "closed, it stays hidden for 2 hours; a fresh login shows it again." -ForegroundColor Cyan
Write-Host ""
Write-Host "If anything looks off, originals are next to the edited files with" -ForegroundColor DarkGray
Write-Host "the .bak-smsnotice ending - restore them and send me a screenshot." -ForegroundColor DarkGray
Write-Host ""
