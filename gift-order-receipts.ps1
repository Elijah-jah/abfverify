# ============================================================================
# ABFverify - Gift order receipts (v1)
# ============================================================================
# WHAT IT DOES
#   Staff can now attach receipt images to any gift order, and the customer
#   sees them on My Gift Orders, right under the Tracking box, as "Receipt".
#   The customer can tap a receipt to view it full size or download it as an
#   image. Orders without receipts show nothing about receipts at all.
#
#   Admin side (Finance -> Gift Orders):
#     Every order card gets a Receipts section with an upload box (JPG, PNG,
#     WEBP or GIF, up to 5 at a time, 10 per order). Each uploaded receipt
#     has a small red X to remove it. Receipts can also be managed in the
#     Django admin (Gift Orders -> open an order -> Order receipts).
#
#   Customer side (My Gift Orders -> open an order):
#     A "Receipt" box under Tracking shows every receipt as a thumbnail.
#     Tap the thumbnail to view it, tap the blue download badge to save it.
#
#   Files touched:
#     1. gifts\models.py                    -> new GiftOrderReceipt model
#     2. gifts\migrations\0005_giftorderreceipt.py  (new)
#     3. gifts\admin.py                      -> Order receipts inline
#     4. finance\views.py                    -> add/remove receipt actions
#     5. templates\finance\gift_orders.html  -> receipts section + upload box
#     6. static\css\finance.css             -> receipts styles
#     7. gifts\views.py                      -> receipt download view
#     8. gifts\urls.py                       -> receipt download route
#     9. templates\panel\my_gift_orders.html -> receipts in the order modal
#    10. static\js\gift_orders.js           -> modal receipt rendering
#    11. static\css\gifts.css               -> modal receipt styles
#
#   Safe to re-run: every step checks first and skips what is already done.
#   Nothing is overwritten - originals are kept as *.bak-receipts files.
#
# HOW TO RUN
#   1. Copy this file into your project folder (next to manage.py).
#   2. In PowerShell, from that folder:
#        powershell -ExecutionPolicy Bypass -File .\gift-order-receipts.ps1
#   3. Wait for Render to show "Deploy live", then in the Render Shell run:
#        python manage.py migrate
#        python manage.py collectstatic --noinput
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
    $bak = "$p.bak-receipts"
    if (-not (Test-Path $bak)) { Copy-Item $p $bak }
}
function Count-Occurrences([string]$hay, [string]$needle) {
    $n = 0; $i = 0
    while (($i = $hay.IndexOf($needle, $i)) -ge 0) { $n++; $i += $needle.Length }
    return $n
}

# ---------- locate the project root ----------
$root = (Get-Location).Path
if (-not (Test-Path (Join-Path $root "manage.py"))) {
    Write-Host "ERROR: manage.py not found here." -ForegroundColor Red
    Write-Host "cd into your project folder (the one that contains manage.py) and run again." -ForegroundColor Yellow
    exit 1
}
Write-Host "Project root: $root" -ForegroundColor Cyan
Write-Host "UPDATE: gift order receipts (v1)" -ForegroundColor Magenta

$MODEL_APPEND_B64 = "CgpjbGFzcyBHaWZ0T3JkZXJSZWNlaXB0KG1vZGVscy5Nb2RlbCk6CiAgICAiIiJBIHJlY2VpcHQgaW1hZ2Ugc3RhZmYgdXBsb2FkZWQgZm9yIGEgZ2lmdCBvcmRlci4KCiAgICBSZWNlaXB0cyBhcmUgdXBsb2FkZWQgb24gRmluYW5jZSAtPiBHaWZ0IE9yZGVycyAob3IgdGhlIERqYW5nbyBhZG1pbikKICAgIGFuZCBhcmUgc2hvd24gdG8gdGhlIGN1c3RvbWVyIG9uIE15IEdpZnQgT3JkZXJzLCB1bmRlciBUcmFja2luZy4KICAgICIiIgoKICAgIG9yZGVyID0gbW9kZWxzLkZvcmVpZ25LZXkoCiAgICAgICAgR2lmdE9yZGVyLAogICAgICAgIG9uX2RlbGV0ZT1tb2RlbHMuQ0FTQ0FERSwKICAgICAgICByZWxhdGVkX25hbWU9InJlY2VpcHRzIiwKICAgICkKICAgIGltYWdlID0gbW9kZWxzLkltYWdlRmllbGQodXBsb2FkX3RvPSJnaWZ0cy9yZWNlaXB0cy8lWS8lbS8iLCBtYXhfbGVuZ3RoPTI1NSkKICAgIHVwbG9hZGVkX2F0ID0gbW9kZWxzLkRhdGVUaW1lRmllbGQoYXV0b19ub3dfYWRkPVRydWUpCgogICAgY2xhc3MgTWV0YToKICAgICAgICBvcmRlcmluZyA9IFsiaWQiXQogICAgICAgIHZlcmJvc2VfbmFtZSA9ICJPcmRlciByZWNlaXB0IgogICAgICAgIHZlcmJvc2VfbmFtZV9wbHVyYWwgPSAiT3JkZXIgcmVjZWlwdHMiCgogICAgZGVmIF9fc3RyX18oc2VsZik6CiAgICAgICAgcmV0dXJuIGYiUmVjZWlwdCB7c2VsZi5wa30gZm9yIG9yZGVyIHtzZWxmLm9yZGVyX2lkfSIK"
$MIGRATION_B64 = "aW1wb3J0IGRqYW5nby5kYi5tb2RlbHMuZGVsZXRpb24KZnJvbSBkamFuZ28uZGIgaW1wb3J0IG1pZ3JhdGlvbnMsIG1vZGVscwoKCmNsYXNzIE1pZ3JhdGlvbihtaWdyYXRpb25zLk1pZ3JhdGlvbik6CgogICAgZGVwZW5kZW5jaWVzID0gWwogICAgICAgICgiZ2lmdHMiLCAiMDAwNF9naWZ0Z3JvdXBfc2l6ZXMiKSwKICAgIF0KCiAgICBvcGVyYXRpb25zID0gWwogICAgICAgIG1pZ3JhdGlvbnMuQ3JlYXRlTW9kZWwoCiAgICAgICAgICAgIG5hbWU9IkdpZnRPcmRlclJlY2VpcHQiLAogICAgICAgICAgICBmaWVsZHM9WwogICAgICAgICAgICAgICAgKCJpZCIsIG1vZGVscy5CaWdBdXRvRmllbGQoYXV0b19jcmVhdGVkPVRydWUsIHByaW1hcnlfa2V5PVRydWUsIHNlcmlhbGl6ZT1GYWxzZSwgdmVyYm9zZV9uYW1lPSJJRCIpKSwKICAgICAgICAgICAgICAgICgiaW1hZ2UiLCBtb2RlbHMuSW1hZ2VGaWVsZChtYXhfbGVuZ3RoPTI1NSwgdXBsb2FkX3RvPSJnaWZ0cy9yZWNlaXB0cy8lWS8lbS8iKSksCiAgICAgICAgICAgICAgICAoInVwbG9hZGVkX2F0IiwgbW9kZWxzLkRhdGVUaW1lRmllbGQoYXV0b19ub3dfYWRkPVRydWUpKSwKICAgICAgICAgICAgICAgICgib3JkZXIiLCBtb2RlbHMuRm9yZWlnbktleShvbl9kZWxldGU9ZGphbmdvLmRiLm1vZGVscy5kZWxldGlvbi5DQVNDQURFLCByZWxhdGVkX25hbWU9InJlY2VpcHRzIiwgdG89ImdpZnRzLmdpZnRvcmRlciIpKSwKICAgICAgICAgICAgXSwKICAgICAgICAgICAgb3B0aW9ucz17CiAgICAgICAgICAgICAgICAidmVyYm9zZV9uYW1lIjogIk9yZGVyIHJlY2VpcHQiLAogICAgICAgICAgICAgICAgInZlcmJvc2VfbmFtZV9wbHVyYWwiOiAiT3JkZXIgcmVjZWlwdHMiLAogICAgICAgICAgICAgICAgIm9yZGVyaW5nIjogWyJpZCJdLAogICAgICAgICAgICB9LAogICAgICAgICksCiAgICBdCg=="
$ADMIN_INLINE_B64 = "Y2xhc3MgR2lmdE9yZGVyUmVjZWlwdElubGluZShhZG1pbi5UYWJ1bGFySW5saW5lKToKICAgICIiIlJlY2VpcHRzIHVwbG9hZGVkIGZvciB0aGUgY3VzdG9tZXIgLSB2aXNpYmxlIG9uIHRoZSBjdXN0b21lcidzIHBhZ2UuIiIiCgogICAgbW9kZWwgPSBHaWZ0T3JkZXJSZWNlaXB0CiAgICBleHRyYSA9IDEKICAgIGZpZWxkcyA9ICgiaW1hZ2VfcHJldmlldyIsICJpbWFnZSIsICJ1cGxvYWRlZF9hdCIpCiAgICByZWFkb25seV9maWVsZHMgPSAoImltYWdlX3ByZXZpZXciLCAidXBsb2FkZWRfYXQiKQoKICAgIEBhZG1pbi5kaXNwbGF5KGRlc2NyaXB0aW9uPSJQcmV2aWV3IikKICAgIGRlZiBpbWFnZV9wcmV2aWV3KHNlbGYsIG9iaik6CiAgICAgICAgaWYgb2JqLnBrIGFuZCBvYmouaW1hZ2U6CiAgICAgICAgICAgIHJldHVybiBmb3JtYXRfaHRtbCgKICAgICAgICAgICAgICAgICc8YSBocmVmPSJ7MH0iIHRhcmdldD0iX2JsYW5rIiByZWw9Im5vb3BlbmVyIj4nCiAgICAgICAgICAgICAgICAnPGltZyBzcmM9InswfSIgc3R5bGU9IndpZHRoOjY0cHg7aGVpZ2h0OjY0cHg7b2JqZWN0LWZpdDpjb3ZlcjsnCiAgICAgICAgICAgICAgICAnYm9yZGVyLXJhZGl1czo4cHg7Ym9yZGVyOjFweCBzb2xpZCAjMWMyOTQyOyI+PC9hPicsCiAgICAgICAgICAgICAgICBvYmouaW1hZ2UudXJsLAogICAgICAgICAgICApCiAgICAgICAgcmV0dXJuICJcdTIwMTQiCgoK"
$FIN_ACTIONS_B64 = "ICAgIGVsaWYgYWN0aW9uID09ICJhZGRfcmVjZWlwdHMiOgogICAgICAgIGZyb20gZ2lmdHMubW9kZWxzIGltcG9ydCBHaWZ0T3JkZXJSZWNlaXB0CiAgICAgICAgZnJvbSBnaWZ0cy5zZXJ2aWNlcyBpbXBvcnQgQUxMT1dFRF9JTUFHRV9UWVBFUywgTUFYX0dJRlRfSU1BR0VfU0laRQoKICAgICAgICBmaWxlcyA9IFtmIGZvciBmIGluIHJlcXVlc3QuRklMRVMuZ2V0bGlzdCgicmVjZWlwdF9pbWFnZXMiKSBpZiBmXQogICAgICAgIGlmIG5vdCBmaWxlczoKICAgICAgICAgICAgbWVzc2FnZXMuZXJyb3IocmVxdWVzdCwgIkNob29zZSBhdCBsZWFzdCBvbmUgcmVjZWlwdCBpbWFnZSB0byB1cGxvYWQuIikKICAgICAgICBlbGlmIGxlbihmaWxlcykgPiA1OgogICAgICAgICAgICBtZXNzYWdlcy5lcnJvcihyZXF1ZXN0LCAiWW91IGNhbiB1cGxvYWQgYXQgbW9zdCA1IHJlY2VpcHRzIGF0IGEgdGltZS4iKQogICAgICAgIGVsc2U6CiAgICAgICAgICAgIGV4aXN0aW5nID0gb3JkZXIucmVjZWlwdHMuY291bnQoKQogICAgICAgICAgICBpZiBleGlzdGluZyArIGxlbihmaWxlcykgPiAxMDoKICAgICAgICAgICAgICAgIG1lc3NhZ2VzLmVycm9yKAogICAgICAgICAgICAgICAgICAgIHJlcXVlc3QsCiAgICAgICAgICAgICAgICAgICAgZiJPcmRlciB7b3JkZXIub3JkZXJfaWR9IGFscmVhZHkgaGFzIHtleGlzdGluZ30gcmVjZWlwdChzKSAtICIKICAgICAgICAgICAgICAgICAgICBmIjEwIHBlciBvcmRlciBpcyB0aGUgbGltaXQuIiwKICAgICAgICAgICAgICAgICkKICAgICAgICAgICAgZWxzZToKICAgICAgICAgICAgICAgIHByb2JsZW1zID0gW10KICAgICAgICAgICAgICAgIGZvciBmIGluIGZpbGVzOgogICAgICAgICAgICAgICAgICAgIGN0eXBlID0gKGdldGF0dHIoZiwgImNvbnRlbnRfdHlwZSIsICIiKSBvciAiIikubG93ZXIoKQogICAgICAgICAgICAgICAgICAgIGlmIGN0eXBlIGFuZCBjdHlwZSBub3QgaW4gQUxMT1dFRF9JTUFHRV9UWVBFUzoKICAgICAgICAgICAgICAgICAgICAgICAgcHJvYmxlbXMuYXBwZW5kKGYie2YubmFtZX0gaXMgbm90IGEgSlBHLCBQTkcsIFdFQlAgb3IgR0lGIGltYWdlLiIpCiAgICAgICAgICAgICAgICAgICAgZWxpZiBmLnNpemUgPiBNQVhfR0lGVF9JTUFHRV9TSVpFOgogICAgICAgICAgICAgICAgICAgICAgICBwcm9ibGVtcy5hcHBlbmQoZiJ7Zi5uYW1lfSBpcyBsYXJnZXIgdGhhbiAxMCBNQi4iKQogICAgICAgICAgICAgICAgaWYgcHJvYmxlbXM6CiAgICAgICAgICAgICAgICAgICAgZm9yIHByb2JsZW0gaW4gcHJvYmxlbXM6CiAgICAgICAgICAgICAgICAgICAgICAgIG1lc3NhZ2VzLmVycm9yKHJlcXVlc3QsIHByb2JsZW0pCiAgICAgICAgICAgICAgICBlbHNlOgogICAgICAgICAgICAgICAgICAgIGZvciBmIGluIGZpbGVzOgogICAgICAgICAgICAgICAgICAgICAgICBHaWZ0T3JkZXJSZWNlaXB0Lm9iamVjdHMuY3JlYXRlKG9yZGVyPW9yZGVyLCBpbWFnZT1mKQogICAgICAgICAgICAgICAgICAgIG1lc3NhZ2VzLnN1Y2Nlc3MoCiAgICAgICAgICAgICAgICAgICAgICAgIHJlcXVlc3QsCiAgICAgICAgICAgICAgICAgICAgICAgIGYie2xlbihmaWxlcyl9IHJlY2VpcHQocykgYWRkZWQgdG8gb3JkZXIge29yZGVyLm9yZGVyX2lkfSAtICIKICAgICAgICAgICAgICAgICAgICAgICAgZiJ0aGUgY3VzdG9tZXIgY2FuIG5vdyBzZWUgdGhlbS4iLAogICAgICAgICAgICAgICAgICAgICkKCiAgICBlbGlmIGFjdGlvbiA9PSAiZGVsZXRlX3JlY2VpcHQiOgogICAgICAgIHJlY2VpcHQgPSBvcmRlci5yZWNlaXB0cy5maWx0ZXIocGs9cmVxdWVzdC5QT1NULmdldCgicmVjZWlwdF9pZCIpKS5maXJzdCgpCiAgICAgICAgaWYgcmVjZWlwdCBpcyBOb25lOgogICAgICAgICAgICBtZXNzYWdlcy5lcnJvcihyZXF1ZXN0LCAiVGhhdCByZWNlaXB0IHdhcyBub3QgZm91bmQgb24gdGhpcyBvcmRlci4iKQogICAgICAgIGVsc2U6CiAgICAgICAgICAgIHRyeToKICAgICAgICAgICAgICAgIHJlY2VpcHQuaW1hZ2UuZGVsZXRlKHNhdmU9RmFsc2UpCiAgICAgICAgICAgIGV4Y2VwdCBFeGNlcHRpb246CiAgICAgICAgICAgICAgICBwYXNzCiAgICAgICAgICAgIHJlY2VpcHQuZGVsZXRlKCkKICAgICAgICAgICAgbWVzc2FnZXMuc3VjY2VzcyhyZXF1ZXN0LCBmIlJlY2VpcHQgcmVtb3ZlZCBmcm9tIG9yZGVyIHtvcmRlci5vcmRlcl9pZH0uIikKCg=="
$FIN_TPL_B64 = "ICAgICAgICAgICAgICAgIDxkaXYgY2xhc3M9ImdvLXBob3RvcyBnby1yZWNlaXB0cyI+CiAgICAgICAgICAgICAgICAgICAgPGRpdiBjbGFzcz0iZ28tcGhvdG9zLWhlYWQiPgogICAgICAgICAgICAgICAgICAgICAgICA8c3BhbiBjbGFzcz0iZ28tcGhvdG9zLWxhYmVsIj5SZWNlaXB0cyAoe3sgb3JkZXIucmVjZWlwdHMuY291bnQgfX0pICZtZGFzaDsgdmlzaWJsZSB0byB0aGUgY3VzdG9tZXI8L3NwYW4+CiAgICAgICAgICAgICAgICAgICAgPC9kaXY+CiAgICAgICAgICAgICAgICAgICAgeyUgaWYgb3JkZXIucmVjZWlwdHMuYWxsICV9CiAgICAgICAgICAgICAgICAgICAgPGRpdiBjbGFzcz0iZ28tcGhvdG9zLXJvdyI+CiAgICAgICAgICAgICAgICAgICAgICAgIHslIGZvciByIGluIG9yZGVyLnJlY2VpcHRzLmFsbCAlfQogICAgICAgICAgICAgICAgICAgICAgICA8ZGl2IGNsYXNzPSJnby1yZWNlaXB0LWl0ZW0iPgogICAgICAgICAgICAgICAgICAgICAgICAgICAgPGEgaHJlZj0ie3sgci5pbWFnZS51cmwgfX0iIHRhcmdldD0iX2JsYW5rIiByZWw9Im5vb3BlbmVyIiB0aXRsZT0iT3BlbiByZWNlaXB0IHt7IGZvcmxvb3AuY291bnRlciB9fSI+CiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgPGltZyBzcmM9Int7IHIuaW1hZ2UudXJsIH19IiBhbHQ9IlJlY2VpcHQge3sgZm9ybG9vcC5jb3VudGVyIH19IiBsb2FkaW5nPSJsYXp5Ij4KICAgICAgICAgICAgICAgICAgICAgICAgICAgIDwvYT4KICAgICAgICAgICAgICAgICAgICAgICAgICAgIDxmb3JtIG1ldGhvZD0icG9zdCIgYWN0aW9uPSJ7JSB1cmwgJ2ZpbmFuY2VfZ2lmdF9vcmRlcl91cGRhdGUnIG9yZGVyLnBrICV9IiBjbGFzcz0iZ28tcmVjZWlwdC1kZWwiCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICBvbnN1Ym1pdD0icmV0dXJuIGNvbmZpcm0oJ1JlbW92ZSB0aGlzIHJlY2VpcHQ/IFRoZSBjdXN0b21lciB3aWxsIG5vIGxvbmdlciBzZWUgaXQuJyk7Ij4KICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICB7JSBjc3JmX3Rva2VuICV9CiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgPGlucHV0IHR5cGU9ImhpZGRlbiIgbmFtZT0icmVjZWlwdF9pZCIgdmFsdWU9Int7IHIucGsgfX0iPgogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgIDxidXR0b24gdHlwZT0ic3VibWl0IiBuYW1lPSJhY3Rpb24iIHZhbHVlPSJkZWxldGVfcmVjZWlwdCIgdGl0bGU9IlJlbW92ZSB0aGlzIHJlY2VpcHQiIGFyaWEtbGFiZWw9IlJlbW92ZSByZWNlaXB0Ij4mdGltZXM7PC9idXR0b24+CiAgICAgICAgICAgICAgICAgICAgICAgICAgICA8L2Zvcm0+CiAgICAgICAgICAgICAgICAgICAgICAgIDwvZGl2PgogICAgICAgICAgICAgICAgICAgICAgICB7JSBlbmRmb3IgJX0KICAgICAgICAgICAgICAgICAgICA8L2Rpdj4KICAgICAgICAgICAgICAgICAgICB7JSBlbHNlICV9CiAgICAgICAgICAgICAgICAgICAgPHAgY2xhc3M9ImdvLXJlY2VpcHRzLWVtcHR5Ij5ObyByZWNlaXB0cyB5ZXQuIFRoZSBjdXN0b21lciBzZWVzIG5vdGhpbmcgYWJvdXQgcmVjZWlwdHMgdW50aWwgeW91IHVwbG9hZCBvbmUuPC9wPgogICAgICAgICAgICAgICAgICAgIHslIGVuZGlmICV9CiAgICAgICAgICAgICAgICAgICAgPGZvcm0gbWV0aG9kPSJwb3N0IiBhY3Rpb249InslIHVybCAnZmluYW5jZV9naWZ0X29yZGVyX3VwZGF0ZScgb3JkZXIucGsgJX0iIGVuY3R5cGU9Im11bHRpcGFydC9mb3JtLWRhdGEiIGNsYXNzPSJnby1yZWNlaXB0LXVwbG9hZCI+CiAgICAgICAgICAgICAgICAgICAgICAgIHslIGNzcmZfdG9rZW4gJX0KICAgICAgICAgICAgICAgICAgICAgICAgPGlucHV0IHR5cGU9ImZpbGUiIG5hbWU9InJlY2VpcHRfaW1hZ2VzIiBhY2NlcHQ9ImltYWdlL2pwZWcsaW1hZ2UvcG5nLGltYWdlL3dlYnAsaW1hZ2UvZ2lmIiBtdWx0aXBsZSByZXF1aXJlZD4KICAgICAgICAgICAgICAgICAgICAgICAgPGJ1dHRvbiB0eXBlPSJzdWJtaXQiIG5hbWU9ImFjdGlvbiIgdmFsdWU9ImFkZF9yZWNlaXB0cyIgY2xhc3M9ImJ0bi1wcmltYXJ5Ij5VcGxvYWQgcmVjZWlwdHM8L2J1dHRvbj4KICAgICAgICAgICAgICAgICAgICA8L2Zvcm0+CiAgICAgICAgICAgICAgICA8L2Rpdj4KCg=="
$FIN_CSS_B64 = "CgovKiAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0KICAgR2lmdCBvcmRlciByZWNlaXB0cyAoc3RhZmYgdXBsb2FkIC0+IGN1c3RvbWVyIGNhbiBzZWUgdGhlbSkKICAgLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tICovCi5nby1yZWNlaXB0cyB7IG1hcmdpbi1ib3R0b206IDE0cHg7IH0KCi5nby1yZWNlaXB0cy1lbXB0eSB7CiAgICBtYXJnaW46IDAgMCAxMHB4OwogICAgZm9udC1zaXplOiAuOHJlbTsKICAgIGNvbG9yOiB2YXIoLS1tdXRlZCk7Cn0KCi5nby1yZWNlaXB0LWl0ZW0gewogICAgcG9zaXRpb246IHJlbGF0aXZlOwogICAgd2lkdGg6IDg2cHg7CiAgICBoZWlnaHQ6IDg2cHg7Cn0KCi5nby1yZWNlaXB0LWl0ZW0gPiBhIHsKICAgIHdpZHRoOiAxMDAlOwogICAgaGVpZ2h0OiAxMDAlOwogICAgYm9yZGVyLXJhZGl1czogMTBweDsKICAgIG92ZXJmbG93OiBoaWRkZW47CiAgICBib3JkZXI6IDFweCBzb2xpZCB2YXIoLS1ib3JkZXIpOwogICAgZGlzcGxheTogYmxvY2s7Cn0KCi5nby1yZWNlaXB0LWl0ZW0gPiBhIGltZyB7IHdpZHRoOiAxMDAlOyBoZWlnaHQ6IDEwMCU7IG9iamVjdC1maXQ6IGNvdmVyOyBkaXNwbGF5OiBibG9jazsgfQoKLmdvLXJlY2VpcHQtZGVsIHsgcG9zaXRpb246IGFic29sdXRlOyB0b3A6IC03cHg7IHJpZ2h0OiAtN3B4OyBtYXJnaW46IDA7IH0KCi5nby1yZWNlaXB0LWRlbCBidXR0b24gewogICAgd2lkdGg6IDIycHg7CiAgICBoZWlnaHQ6IDIycHg7CiAgICBib3JkZXItcmFkaXVzOiA1MCU7CiAgICBib3JkZXI6IDJweCBzb2xpZCB2YXIoLS1zdXJmYWNlLCAjZmZmKTsKICAgIGJhY2tncm91bmQ6ICNkYzI2MjY7CiAgICBjb2xvcjogI2ZmZjsKICAgIGZvbnQtc2l6ZTogLjhyZW07CiAgICBsaW5lLWhlaWdodDogMTsKICAgIGRpc3BsYXk6IGZsZXg7CiAgICBhbGlnbi1pdGVtczogY2VudGVyOwogICAganVzdGlmeS1jb250ZW50OiBjZW50ZXI7CiAgICBjdXJzb3I6IHBvaW50ZXI7CiAgICBwYWRkaW5nOiAwOwogICAgYm94LXNoYWRvdzogMCAycHggNnB4IHJnYmEoMCwgMCwgMCwgLjI1KTsKfQoKLmdvLXJlY2VpcHQtZGVsIGJ1dHRvbjpob3ZlciB7IGJhY2tncm91bmQ6ICNiOTFjMWM7IH0KCi5nby1yZWNlaXB0LXVwbG9hZCB7CiAgICBkaXNwbGF5OiBmbGV4OwogICAgYWxpZ24taXRlbXM6IGNlbnRlcjsKICAgIGdhcDogMTBweDsKICAgIGZsZXgtd3JhcDogd3JhcDsKICAgIG1hcmdpbi10b3A6IDEycHg7Cn0KCi5nby1yZWNlaXB0LXVwbG9hZCBpbnB1dFt0eXBlPSJmaWxlIl0gewogICAgZmxleDogMTsKICAgIG1pbi13aWR0aDogMjIwcHg7CiAgICBmb250LXNpemU6IC44cmVtOwogICAgY29sb3I6IHZhcigtLW11dGVkKTsKICAgIHBhZGRpbmc6IDhweCAxMHB4OwogICAgYm9yZGVyOiAxcHggZGFzaGVkIHZhcigtLWJvcmRlcik7CiAgICBib3JkZXItcmFkaXVzOiA4cHg7CiAgICBiYWNrZ3JvdW5kOiB2YXIoLS1zdXJmYWNlKTsKfQoKLmdvLXJlY2VpcHQtdXBsb2FkIC5idG4tcHJpbWFyeSB7IHdoaXRlLXNwYWNlOiBub3dyYXA7IH0K"
$DL_VIEW_B64 = "CgpAbG9naW5fcmVxdWlyZWQKZGVmIGdpZnRfcmVjZWlwdF9kb3dubG9hZChyZXF1ZXN0LCBwayk6CiAgICAiIiJTZXJ2ZSBvbmUgcmVjZWlwdCBpbWFnZSBhcyBhIGRvd25sb2FkIChhdHRhY2htZW50KS4KCiAgICBPbmx5IHRoZSBjdXN0b21lciB3aG8gcGxhY2VkIHRoZSBvcmRlciAob3Igc3RhZmYpIG1heSBkb3dubG9hZCBpdC4KICAgIFdvcmtzIHdpdGggbG9jYWwgc3RvcmFnZSBhbmQgd2l0aCByZW1vdGUgc3RvcmFnZSBzdWNoIGFzIENsb3VkaW5hcnkuCiAgICAiIiIKICAgIGltcG9ydCBvcwoKICAgIGltcG9ydCByZXF1ZXN0cwogICAgZnJvbSBkamFuZ28uaHR0cCBpbXBvcnQgSHR0cDQwNCwgSHR0cFJlc3BvbnNlCiAgICBmcm9tIGRqYW5nby5zaG9ydGN1dHMgaW1wb3J0IGdldF9vYmplY3Rfb3JfNDA0CgogICAgZnJvbSAubW9kZWxzIGltcG9ydCBHaWZ0T3JkZXJSZWNlaXB0CgogICAgcmVjZWlwdCA9IGdldF9vYmplY3Rfb3JfNDA0KAogICAgICAgIEdpZnRPcmRlclJlY2VpcHQub2JqZWN0cy5zZWxlY3RfcmVsYXRlZCgib3JkZXIiKSwgcGs9cGsKICAgICkKICAgIGlmIG5vdCAocmVxdWVzdC51c2VyLmlzX3N0YWZmIG9yIHJlY2VpcHQub3JkZXIudXNlcl9pZCA9PSByZXF1ZXN0LnVzZXIuaWQpOgogICAgICAgIHJhaXNlIEh0dHA0MDQKCiAgICBkYXRhID0gTm9uZQogICAgY29udGVudF90eXBlID0gImFwcGxpY2F0aW9uL29jdGV0LXN0cmVhbSIKICAgICMgTG9jYWwgc3RvcmFnZSBmaXJzdCAoZGV2IC8gZGlzayBzZXR1cHMpLgogICAgdHJ5OgogICAgICAgIHJlY2VpcHQuaW1hZ2Uub3BlbigicmIiKQogICAgICAgIGRhdGEgPSByZWNlaXB0LmltYWdlLnJlYWQoKQogICAgICAgIHJlY2VpcHQuaW1hZ2UuY2xvc2UoKQogICAgZXhjZXB0IEV4Y2VwdGlvbjoKICAgICAgICBkYXRhID0gTm9uZQogICAgIyBSZW1vdGUgc3RvcmFnZSBmYWxsYmFjayAoZS5nLiBDbG91ZGluYXJ5KTogZmV0Y2ggdGhlIHB1YmxpYyBVUkwuCiAgICBpZiBkYXRhIGlzIE5vbmU6CiAgICAgICAgdHJ5OgogICAgICAgICAgICByZXNwID0gcmVxdWVzdHMuZ2V0KHJlY2VpcHQuaW1hZ2UudXJsLCB0aW1lb3V0PTMwKQogICAgICAgICAgICBpZiByZXNwLnN0YXR1c19jb2RlID09IDIwMDoKICAgICAgICAgICAgICAgIGRhdGEgPSByZXNwLmNvbnRlbnQKICAgICAgICAgICAgICAgIGNvbnRlbnRfdHlwZSA9IHJlc3AuaGVhZGVycy5nZXQoIkNvbnRlbnQtVHlwZSIsIGNvbnRlbnRfdHlwZSkKICAgICAgICBleGNlcHQgRXhjZXB0aW9uOgogICAgICAgICAgICBkYXRhID0gTm9uZQogICAgaWYgZGF0YSBpcyBOb25lOgogICAgICAgIHJhaXNlIEh0dHA0MDQKCiAgICBleHQgPSBvcy5wYXRoLnNwbGl0ZXh0KHJlY2VpcHQuaW1hZ2UubmFtZSlbMV0gb3IgIi5qcGciCiAgICBmaWxlbmFtZSA9IGYicmVjZWlwdC17cmVjZWlwdC5vcmRlci5vcmRlcl9pZH0te3JlY2VpcHQucGt9e2V4dH0iCiAgICByZXNwb25zZSA9IEh0dHBSZXNwb25zZShkYXRhLCBjb250ZW50X3R5cGU9Y29udGVudF90eXBlKQogICAgcmVzcG9uc2VbIkNvbnRlbnQtRGlzcG9zaXRpb24iXSA9IGYnYXR0YWNobWVudDsgZmlsZW5hbWU9IntmaWxlbmFtZX0iJwogICAgcmV0dXJuIHJlc3BvbnNlCg=="
$URL_INSERT_B64 = "ICAgIHBhdGgoImdpZnRzL215LW9yZGVycy8iLCB2aWV3cy5teV9naWZ0X29yZGVycywgbmFtZT0ibXlfZ2lmdF9vcmRlcnMiKSwKICAgIHBhdGgoImdpZnRzL3JlY2VpcHQvPGludDpwaz4vZG93bmxvYWQvIiwgdmlld3MuZ2lmdF9yZWNlaXB0X2Rvd25sb2FkLCBuYW1lPSJnaWZ0X3JlY2VpcHRfZG93bmxvYWQiKSw="
$RECEIPTS_JSON_B64 = "ICAgICAgICAgICAgICAgICAgICAiaW1hZ2VzIjogW3slIGZvciBpbWcgaW4gb3JkZXIuaW1hZ2VzLmFsbCAlfSJ7eyBpbWcuaW1hZ2UudXJsIH19InslIGlmIG5vdCBmb3Jsb29wLmxhc3QgJX0seyUgZW5kaWYgJX17JSBlbmRmb3IgJX1dLAogICAgICAgICAgICAgICAgICAgICJyZWNlaXB0cyI6IFt7JSBmb3IgciBpbiBvcmRlci5yZWNlaXB0cy5hbGwgJX17InVybCI6ICJ7eyByLmltYWdlLnVybCB9fSIsICJkb3dubG9hZCI6ICJ7JSB1cmwgJ2dpZnRfcmVjZWlwdF9kb3dubG9hZCcgci5wayAlfSJ9eyUgaWYgbm90IGZvcmxvb3AubGFzdCAlfSx7JSBlbmRpZiAlfXslIGVuZGZvciAlfV0="
$MODAL_BLOCK_B64 = "ICAgICAgICA8IS0tIFJFQ0VJUFRTICh1cGxvYWRlZCBieSBzdGFmZiAtIGhpZGRlbiB3aGVuIHRoZSBvcmRlciBoYXMgbm9uZSkgLS0+CiAgICAgICAgPGRpdiBjbGFzcz0iZ2YtdHJhY2tpbmcgZ2YtcmVjZWlwdHMgZ2YtaGlkZGVuIiBpZD0iZ2ZSZWNlaXB0c0JveCI+CiAgICAgICAgICAgIDxkaXYgY2xhc3M9ImdmLXRyYWNraW5nLWxhYmVsIj4KICAgICAgICAgICAgICAgIDxpIGNsYXNzPSJmYS1zb2xpZCBmYS1yZWNlaXB0Ij48L2k+CiAgICAgICAgICAgICAgICBSZWNlaXB0CiAgICAgICAgICAgIDwvZGl2PgogICAgICAgICAgICA8ZGl2IGNsYXNzPSJnZi1yZWNlaXB0LWxpc3QiIGlkPSJnZlJlY2VpcHRMaXN0Ij48L2Rpdj4KICAgICAgICA8L2Rpdj4KCg=="
$JS_BLOCK_B64 = "CiAgICAgICAgICAgIC8vIFJlY2VpcHRzICh1cGxvYWRlZCBieSBzdGFmZiAtIGhpZGRlbiB3aGVuIHRoZSBvcmRlciBoYXMgbm9uZSkKICAgICAgICAgICAgdmFyIHJlY2VpcHRzQm94ID0gZG9jdW1lbnQuZ2V0RWxlbWVudEJ5SWQoImdmUmVjZWlwdHNCb3giKTsKICAgICAgICAgICAgdmFyIHJlY2VpcHRMaXN0ID0gZG9jdW1lbnQuZ2V0RWxlbWVudEJ5SWQoImdmUmVjZWlwdExpc3QiKTsKICAgICAgICAgICAgcmVjZWlwdExpc3QuaW5uZXJIVE1MID0gIiI7CiAgICAgICAgICAgIGlmIChkYXRhLnJlY2VpcHRzICYmIGRhdGEucmVjZWlwdHMubGVuZ3RoKSB7CiAgICAgICAgICAgICAgICByZWNlaXB0c0JveC5jbGFzc0xpc3QucmVtb3ZlKCJnZi1oaWRkZW4iKTsKICAgICAgICAgICAgICAgIGRhdGEucmVjZWlwdHMuZm9yRWFjaChmdW5jdGlvbiAociwgaWR4KSB7CiAgICAgICAgICAgICAgICAgICAgdmFyIGl0ZW0gPSBkb2N1bWVudC5jcmVhdGVFbGVtZW50KCJkaXYiKTsKICAgICAgICAgICAgICAgICAgICBpdGVtLmNsYXNzTmFtZSA9ICJnZi1yZWNlaXB0LWl0ZW0iOwoKICAgICAgICAgICAgICAgICAgICAvLyBUYXAgdGhlIHRodW1ibmFpbCB0byBvcGVuIHRoZSBmdWxsIHJlY2VpcHQgaW4gYSBuZXcgdGFiCiAgICAgICAgICAgICAgICAgICAgLy8gKGJhc2UgdGFyZ2V0PSJfYmxhbmsiIGFscmVhZHkgaGFuZGxlcyB0aGF0KS4KICAgICAgICAgICAgICAgICAgICB2YXIgdmlldyA9IGRvY3VtZW50LmNyZWF0ZUVsZW1lbnQoImEiKTsKICAgICAgICAgICAgICAgICAgICB2aWV3LmNsYXNzTmFtZSA9ICJnZi1yZWNlaXB0LXZpZXciOwogICAgICAgICAgICAgICAgICAgIHZpZXcuaHJlZiA9IHIudXJsOwogICAgICAgICAgICAgICAgICAgIHZhciBpbSA9IGRvY3VtZW50LmNyZWF0ZUVsZW1lbnQoImltZyIpOwogICAgICAgICAgICAgICAgICAgIGltLnNyYyA9IHIudXJsOwogICAgICAgICAgICAgICAgICAgIGltLmFsdCA9ICJSZWNlaXB0ICIgKyAoaWR4ICsgMSk7CiAgICAgICAgICAgICAgICAgICAgaW0ubG9hZGluZyA9ICJsYXp5IjsKICAgICAgICAgICAgICAgICAgICB2aWV3LmFwcGVuZENoaWxkKGltKTsKCiAgICAgICAgICAgICAgICAgICAgdmFyIGRsID0gZG9jdW1lbnQuY3JlYXRlRWxlbWVudCgiYSIpOwogICAgICAgICAgICAgICAgICAgIGRsLmNsYXNzTmFtZSA9ICJnZi1yZWNlaXB0LWRsIjsKICAgICAgICAgICAgICAgICAgICBkbC5ocmVmID0gci5kb3dubG9hZDsKICAgICAgICAgICAgICAgICAgICBkbC50aXRsZSA9ICJEb3dubG9hZCByZWNlaXB0IjsKICAgICAgICAgICAgICAgICAgICBkbC5zZXRBdHRyaWJ1dGUoImFyaWEtbGFiZWwiLCAiRG93bmxvYWQgcmVjZWlwdCAiICsgKGlkeCArIDEpKTsKICAgICAgICAgICAgICAgICAgICB2YXIgZGxJY29uID0gZG9jdW1lbnQuY3JlYXRlRWxlbWVudCgiaSIpOwogICAgICAgICAgICAgICAgICAgIGRsSWNvbi5jbGFzc05hbWUgPSAiZmEtc29saWQgZmEtZG93bmxvYWQiOwogICAgICAgICAgICAgICAgICAgIGRsLmFwcGVuZENoaWxkKGRsSWNvbik7CgogICAgICAgICAgICAgICAgICAgIGl0ZW0uYXBwZW5kQ2hpbGQodmlldyk7CiAgICAgICAgICAgICAgICAgICAgaXRlbS5hcHBlbmRDaGlsZChkbCk7CiAgICAgICAgICAgICAgICAgICAgcmVjZWlwdExpc3QuYXBwZW5kQ2hpbGQoaXRlbSk7CiAgICAgICAgICAgICAgICB9KTsKICAgICAgICAgICAgfSBlbHNlIHsKICAgICAgICAgICAgICAgIHJlY2VpcHRzQm94LmNsYXNzTGlzdC5hZGQoImdmLWhpZGRlbiIpOwogICAgICAgICAgICB9Cg=="
$GIFTS_CSS_B64 = "CgovKiA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0KICAgR2lmdCBvcmRlciByZWNlaXB0cyAoc3RhZmYtdXBsb2FkZWQsIHZpc2libGUgdG8gdGhlIGN1c3RvbWVyKQogICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0gKi8KLmdmLXJlY2VpcHRzIHsgbWFyZ2luLWJvdHRvbTogMTZweDsgfQoKLmdmLXJlY2VpcHQtbGlzdCB7CiAgICBkaXNwbGF5OiBmbGV4OwogICAgZmxleC13cmFwOiB3cmFwOwogICAgZ2FwOiAxMnB4Owp9CgouZ2YtcmVjZWlwdC1pdGVtIHsKICAgIHBvc2l0aW9uOiByZWxhdGl2ZTsKICAgIHdpZHRoOiA4MnB4OwogICAgaGVpZ2h0OiA4MnB4Owp9CgouZ2YtcmVjZWlwdC12aWV3IHsKICAgIGRpc3BsYXk6IGJsb2NrOwogICAgd2lkdGg6IDEwMCU7CiAgICBoZWlnaHQ6IDEwMCU7CiAgICBib3JkZXItcmFkaXVzOiAxMHB4OwogICAgb3ZlcmZsb3c6IGhpZGRlbjsKICAgIGJvcmRlcjogMXB4IHNvbGlkIHZhcigtLWJvcmRlcik7Cn0KCi5nZi1yZWNlaXB0LXZpZXcgaW1nIHsKICAgIHdpZHRoOiAxMDAlOwogICAgaGVpZ2h0OiAxMDAlOwogICAgb2JqZWN0LWZpdDogY292ZXI7CiAgICBkaXNwbGF5OiBibG9jazsKICAgIHRyYW5zaXRpb246IHRyYW5zZm9ybSAuMnMgZWFzZTsKfQoKLmdmLXJlY2VpcHQtdmlldzpob3ZlciBpbWcgeyB0cmFuc2Zvcm06IHNjYWxlKDEuMDYpOyB9CgouZ2YtcmVjZWlwdC1kbCB7CiAgICBwb3NpdGlvbjogYWJzb2x1dGU7CiAgICByaWdodDogLTZweDsKICAgIGJvdHRvbTogLTZweDsKICAgIHdpZHRoOiAyNnB4OwogICAgaGVpZ2h0OiAyNnB4OwogICAgYm9yZGVyLXJhZGl1czogNTAlOwogICAgZGlzcGxheTogZmxleDsKICAgIGFsaWduLWl0ZW1zOiBjZW50ZXI7CiAgICBqdXN0aWZ5LWNvbnRlbnQ6IGNlbnRlcjsKICAgIGJhY2tncm91bmQ6IHZhcigtLWJyYW5kLTIpOwogICAgY29sb3I6ICNmZmY7CiAgICBmb250LXNpemU6IC42OHJlbTsKICAgIGJvcmRlcjogMnB4IHNvbGlkIHZhcigtLWNhcmQtMiwgI2ZmZik7CiAgICBib3gtc2hhZG93OiAwIDJweCA2cHggcmdiYSgwLCAwLCAwLCAuMjUpOwogICAgdHJhbnNpdGlvbjogdHJhbnNmb3JtIC4xNXMgZWFzZTsKfQoKLmdmLXJlY2VpcHQtZGw6aG92ZXIgeyB0cmFuc2Zvcm06IHNjYWxlKDEuMTIpOyBjb2xvcjogI2ZmZjsgfQo="

# ---------- 1) gifts\models.py: GiftOrderReceipt model ----------
Write-Host "`n[1/11] gifts\models.py - receipt model..." -ForegroundColor Green
$gmPath = Join-Path $root "gifts\models.py"
if (-not (Test-Path $gmPath)) {
    Write-Host "  ERROR: gifts\models.py not found - aborting." -ForegroundColor Red
    exit 1
}
$gm = Read-Any $gmPath
if ($gm.Contains("class GiftOrderReceipt")) {
    Write-Host "  already present, skipping" -ForegroundColor DarkGray
} else {
    if ($gm -notmatch "class GiftOrderImage") {
        Write-Host "  WARNING: GiftOrderImage not found in gifts\models.py - no changes made to this file." -ForegroundColor Yellow
    } else {
        Backup-Once $gmPath
        $hadCrlf = $gm.Contains("`r`n")
        $block = Decode $MODEL_APPEND_B64
        if ($hadCrlf) { $block = $block.Replace("`n", "`r`n") }
        if (-not $gm.EndsWith("`n")) { $gm += "`r`n" }
        $gm = $gm.TrimEnd() + $block
        Write-Utf8 $gmPath $gm
        Write-Host "  GiftOrderReceipt model added" -ForegroundColor DarkGray
    }
}

# ---------- 2) gifts\migrations\0005_giftorderreceipt.py ----------
Write-Host "`n[2/11] gifts migration..." -ForegroundColor Green
$migDir = Join-Path $root "gifts\migrations"
$migPath = Join-Path $migDir "0005_giftorderreceipt.py"
if (Test-Path $migPath) {
    Write-Host "  0005_giftorderreceipt.py already exists, skipping" -ForegroundColor DarkGray
} else {
    if (-not (Test-Path (Join-Path $migDir "0004_giftgroup_sizes.py"))) {
        Write-Host "  WARNING: 0004_giftgroup_sizes.py not found." -ForegroundColor Yellow
        Write-Host "  Your gifts migrations differ from the expected layout." -ForegroundColor Yellow
        Write-Host "  Run this instead after the script finishes:  python manage.py makemigrations gifts" -ForegroundColor Yellow
    } elseif (Get-ChildItem $migDir -Filter "0005_*.py" -ErrorAction SilentlyContinue) {
        Write-Host "  WARNING: another 0005_* migration already exists." -ForegroundColor Yellow
        Write-Host "  Run this instead after the script finishes:  python manage.py makemigrations gifts" -ForegroundColor Yellow
    } else {
        Write-Utf8 $migPath (Decode $MIGRATION_B64)
        Write-Host "  0005_giftorderreceipt.py created" -ForegroundColor DarkGray
    }
}

# ---------- 3) gifts\admin.py: receipts inline ----------
Write-Host "`n[3/11] gifts\admin.py - Order receipts inline..." -ForegroundColor Green
$gaPath = Join-Path $root "gifts\admin.py"
if (-not (Test-Path $gaPath)) {
    Write-Host "  WARNING: gifts\admin.py not found - skipping." -ForegroundColor Yellow
} else {
    $ga = (Read-Any $gaPath).Replace("`r`n", "`n")
    if ($ga.Contains("GiftOrderReceiptInline")) {
        Write-Host "  already present, skipping" -ForegroundColor DarkGray
    } else {
        $impA = "from .models import GiftCategory, GiftGroup, GiftOrder, GiftOrderImage"
        $impR = "from .models import GiftCategory, GiftGroup, GiftOrder, GiftOrderImage, GiftOrderReceipt"
        $inlA = "    inlines = (GiftOrderImageInline,)"
        $inlR = "    inlines = (GiftOrderImageInline, GiftOrderReceiptInline)"
        $regA = "@admin.register(GiftOrder)"
        if ((Count-Occurrences $ga $impA) -ne 1 -or (Count-Occurrences $ga $inlA) -ne 1 -or (Count-Occurrences $ga $regA) -ne 1) {
            Write-Host "  WARNING: expected anchors not found in gifts\admin.py - no changes made to this file." -ForegroundColor Yellow
        } else {
            Backup-Once $gaPath
            $ga = $ga.Replace($impA, $impR).Replace($inlA, $inlR)
            $ga = $ga.Replace($regA, ((Decode $ADMIN_INLINE_B64) + $regA))
            Write-Utf8 $gaPath $ga
            Write-Host "  receipts inline added to the Django admin" -ForegroundColor DarkGray
        }
    }
}

# ---------- 4) finance\views.py: receipt actions ----------
Write-Host "`n[4/11] finance\views.py - add/remove receipt actions..." -ForegroundColor Green
$fvPath = Join-Path $root "finance\views.py"
if (-not (Test-Path $fvPath)) {
    Write-Host "  ERROR: finance\views.py not found - aborting." -ForegroundColor Red
    exit 1
}
$fv = (Read-Any $fvPath).Replace("`r`n", "`n")
if ($fv.Contains("add_receipts")) {
    Write-Host "  already present, skipping" -ForegroundColor DarkGray
} else {
    $preA = '.prefetch_related("images")'
    $preR = '.prefetch_related("images", "receipts")'
    $elseA = "    else:`n        messages.error(request, ""Unknown action."")"
    if ((Count-Occurrences $fv $preA) -ne 1 -or (Count-Occurrences $fv $elseA) -ne 1) {
        Write-Host "  WARNING: gift order views not found in finance\views.py - no changes made to this file." -ForegroundColor Yellow
    } else {
        Backup-Once $fvPath
        $fv = $fv.Replace($preA, $preR)
        $fv = $fv.Replace($elseA, ((Decode $FIN_ACTIONS_B64) + $elseA))
        Write-Utf8 $fvPath $fv
        Write-Host "  receipt actions added to gift_order_update" -ForegroundColor DarkGray
    }
}

# ---------- 5) templates\finance\gift_orders.html: receipts section ----------
Write-Host "`n[5/11] finance gift orders page - receipts section..." -ForegroundColor Green
$goPath = Join-Path $root "templates\finance\gift_orders.html"
if (-not (Test-Path $goPath)) {
    Write-Host "  ERROR: templates\finance\gift_orders.html not found - aborting." -ForegroundColor Red
    exit 1
}
$go = (Read-Any $goPath).Replace("`r`n", "`n")
if ($go.Contains("go-receipts")) {
    Write-Host "  already present, skipping" -ForegroundColor DarkGray
} else {
    $formA = "                <form method=""post"" action=""{% url 'finance_gift_order_update' order.pk %}"" class=""go-actions-form"">"
    if ((Count-Occurrences $go $formA) -ne 1) {
        Write-Host "  WARNING: order actions form not found in gift_orders.html - no changes made to this file." -ForegroundColor Yellow
    } else {
        Backup-Once $goPath
        $go = $go.Replace($formA, ((Decode $FIN_TPL_B64) + $formA))
        Write-Utf8 $goPath $go
        Write-Host "  receipts section added above the tracking form" -ForegroundColor DarkGray
    }
}

# ---------- 6) static\css\finance.css: receipts styles ----------
Write-Host "`n[6/11] finance.css - receipts styles..." -ForegroundColor Green
$fcPath = Join-Path $root "static\css\finance.css"
if (-not (Test-Path $fcPath)) {
    Write-Host "  WARNING: static\css\finance.css not found - skipping." -ForegroundColor Yellow
} else {
    $fc = Read-Any $fcPath
    if ($fc.Contains("go-receipt-upload")) {
        Write-Host "  already present, skipping" -ForegroundColor DarkGray
    } else {
        Backup-Once $fcPath
        $hadCrlf = $fc.Contains("`r`n")
        $block = Decode $FIN_CSS_B64
        if ($hadCrlf) { $block = $block.Replace("`n", "`r`n") }
        $fc = $fc.TrimEnd() + $block
        Write-Utf8 $fcPath $fc
        Write-Host "  styles appended" -ForegroundColor DarkGray
    }
}

# ---------- 7) gifts\views.py: receipt download view + prefetch ----------
Write-Host "`n[7/11] gifts\views.py - receipt download view..." -ForegroundColor Green
$gvPath = Join-Path $root "gifts\views.py"
if (-not (Test-Path $gvPath)) {
    Write-Host "  ERROR: gifts\views.py not found - aborting." -ForegroundColor Red
    exit 1
}
$gv = (Read-Any $gvPath).Replace("`r`n", "`n")
if ($gv.Contains("gift_receipt_download")) {
    Write-Host "  already present, skipping" -ForegroundColor DarkGray
} else {
    $preA = '.prefetch_related("images")'
    $preR = '.prefetch_related("images", "receipts")'
    if ((Count-Occurrences $gv $preA) -ne 1) {
        Write-Host "  WARNING: prefetch anchor not found in gifts\views.py - no changes made to this file." -ForegroundColor Yellow
    } else {
        Backup-Once $gvPath
        $gv = $gv.Replace($preA, $preR)
        $gv = $gv.TrimEnd() + (Decode $DL_VIEW_B64)
        Write-Utf8 $gvPath $gv
        Write-Host "  gift_receipt_download view added" -ForegroundColor DarkGray
    }
}

# ---------- 8) gifts\urls.py: receipt download route ----------
Write-Host "`n[8/11] gifts\urls.py - receipt download route..." -ForegroundColor Green
$guPath = Join-Path $root "gifts\urls.py"
if (-not (Test-Path $guPath)) {
    Write-Host "  ERROR: gifts\urls.py not found - aborting." -ForegroundColor Red
    exit 1
}
$gu = (Read-Any $guPath).Replace("`r`n", "`n")
if ($gu.Contains("gift_receipt_download")) {
    Write-Host "  already present, skipping" -ForegroundColor DarkGray
} else {
    $urlA = '    path("gifts/my-orders/", views.my_gift_orders, name="my_gift_orders"),'
    if ((Count-Occurrences $gu $urlA) -ne 1) {
        Write-Host "  WARNING: my-orders route not found in gifts\urls.py - no changes made to this file." -ForegroundColor Yellow
    } else {
        Backup-Once $guPath
        $gu = $gu.Replace($urlA, (Decode $URL_INSERT_B64))
        Write-Utf8 $guPath $gu
        Write-Host "  route added: gifts/receipt/<id>/download/" -ForegroundColor DarkGray
    }
}

# ---------- 9) templates\panel\my_gift_orders.html: receipts in the modal ----------
Write-Host "`n[9/11] customer orders page - receipts data + modal box..." -ForegroundColor Green
$moPath = Join-Path $root "templates\panel\my_gift_orders.html"
if (-not (Test-Path $moPath)) {
    Write-Host "  ERROR: templates\panel\my_gift_orders.html not found - aborting." -ForegroundColor Red
    exit 1
}
$mo = (Read-Any $moPath).Replace("`r`n", "`n")
if ($mo.Contains('"receipts":')) {
    Write-Host "  already present, skipping" -ForegroundColor DarkGray
} else {
    $imgA = '                    "images": [{% for img in order.images.all %}"{{ img.image.url }}"{% if not forloop.last %},{% endif %}{% endfor %}]'
    $gridA = '        <div class="gf-detail-grid">'
    if ((Count-Occurrences $mo $imgA) -ne 1 -or (Count-Occurrences $mo $gridA) -ne 1) {
        Write-Host "  WARNING: expected anchors not found in my_gift_orders.html - no changes made to this file." -ForegroundColor Yellow
    } else {
        Backup-Once $moPath
        $mo = $mo.Replace($imgA, (Decode $RECEIPTS_JSON_B64))
        $mo = $mo.Replace($gridA, ((Decode $MODAL_BLOCK_B64) + $gridA))

        # bump the css/js cache-busting versions so browsers load the new files
        $cssM = [regex]::Match($mo, [regex]::Escape("{% static 'css/gifts.css' %}?v=") + "(\d+)")
        if ($cssM.Success) {
            $newV = [int]$cssM.Groups[1].Value + 1
            $mo = $mo.Replace($cssM.Value, $cssM.Value.Substring(0, $cssM.Value.Length - $cssM.Groups[1].Value.Length) + $newV)
        }
        $jsM = [regex]::Match($mo, [regex]::Escape("{% static 'js/gift_orders.js' %}?v=") + "(\d+)")
        if ($jsM.Success) {
            $newV = [int]$jsM.Groups[1].Value + 1
            $mo = $mo.Replace($jsM.Value, $jsM.Value.Substring(0, $jsM.Value.Length - $jsM.Groups[1].Value.Length) + $newV)
        }

        Write-Utf8 $moPath $mo
        Write-Host "  receipts added to the order data and the details modal" -ForegroundColor DarkGray
    }
}

# ---------- 10) static\js\gift_orders.js: modal receipt rendering ----------
Write-Host "`n[10/11] gift_orders.js - modal receipt rendering..." -ForegroundColor Green
$gjPath = Join-Path $root "static\js\gift_orders.js"
if (-not (Test-Path $gjPath)) {
    Write-Host "  ERROR: static\js\gift_orders.js not found - aborting." -ForegroundColor Red
    exit 1
}
$gj = (Read-Any $gjPath).Replace("`r`n", "`n")
if ($gj.Contains("gfReceiptList")) {
    Write-Host "  already present, skipping" -ForegroundColor DarkGray
} else {
    $callA = "            openOverlay(modal);"
    if ((Count-Occurrences $gj $callA) -ne 1) {
        Write-Host "  WARNING: modal open call not found in gift_orders.js - no changes made to this file." -ForegroundColor Yellow
    } else {
        Backup-Once $gjPath
        $gj = $gj.Replace($callA, ((Decode $JS_BLOCK_B64) + "`n" + $callA))
        Write-Utf8 $gjPath $gj
        Write-Host "  receipt rendering added" -ForegroundColor DarkGray
    }
}

# ---------- 11) static\css\gifts.css: modal receipt styles ----------
Write-Host "`n[11/11] gifts.css - modal receipt styles..." -ForegroundColor Green
$gcPath = Join-Path $root "static\css\gifts.css"
if (-not (Test-Path $gcPath)) {
    Write-Host "  WARNING: static\css\gifts.css not found - skipping." -ForegroundColor Yellow
} else {
    $gc = Read-Any $gcPath
    if ($gc.Contains("gf-receipt-item")) {
        Write-Host "  already present, skipping" -ForegroundColor DarkGray
    } else {
        Backup-Once $gcPath
        $hadCrlf = $gc.Contains("`r`n")
        $block = Decode $GIFTS_CSS_B64
        if ($hadCrlf) { $block = $block.Replace("`n", "`r`n") }
        $gc = $gc.TrimEnd() + $block
        Write-Utf8 $gcPath $gc
        Write-Host "  styles appended" -ForegroundColor DarkGray
    }
}

# ---------- git publish ----------
Write-Host "`nPublishing to GitHub (Render auto-deploys)..." -ForegroundColor Green
git add .
git commit -m "Gift order receipts: staff upload, customers view and download"
git push

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host " Done! Next steps:" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "1. Wait for Render to show 'Deploy live', then open the Render Shell and run:" -ForegroundColor White
Write-Host "     python manage.py migrate" -ForegroundColor Gray
Write-Host "     python manage.py collectstatic --noinput" -ForegroundColor Gray
Write-Host ""
Write-Host "2. Use it:" -ForegroundColor White
Write-Host "   - Finance -> Gift Orders -> open an order -> Receipts section ->" -ForegroundColor Gray
Write-Host "     choose images -> Upload receipts." -ForegroundColor Gray
Write-Host "   - The customer then sees a 'Receipt' box under Tracking on" -ForegroundColor Gray
Write-Host "     My Gift Orders, where they can view or download each receipt." -ForegroundColor Gray
Write-Host "   - Orders without receipts show nothing about receipts." -ForegroundColor Gray
Write-Host ""
Write-Host "If any step above printed a WARNING, paste it to me before you push." -ForegroundColor Yellow
