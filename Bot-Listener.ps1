<#
.SYNOPSIS
    Telegram Remote Command Listener v6.5 (Anti-Collision Slot Delay + Force Sync /update)
#>

$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir   = "C:\ProgramData\IT_Audit_Agent"
$Config    = Get-Content "$BaseDir\config.json" -Raw | ConvertFrom-Json
$StateFile = "$BaseDir\last_update.txt"

# Cegah dua instance Bot-Listener berjalan bersamaan pada PC yang sama
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, "Global\ITAuditBotListenerMutex", [ref]$createdNew)
if (-not $createdNew) { exit }

try {
    # Hitung slot jeda deterministik (2 detik per urutan PC) agar 20 PC tidak tabrakan
    $AssetNum = if ("$($Config.KodeAset)" -match "(\d+)") { [int]$matches[1] } else { (Get-Random -Minimum 1 -Maximum 20) }
    $DivOffset = switch ($Config.Divisi.ToLower()) {
        "it"          { 0 }
        "keuangan"    { 2 }
        "media"       { 12 }
        "sederec"     { 24 }
        "hcd"         { 28 }
        "operational" { 36 }
        default       { (Get-Random -Minimum 1 -Maximum 30) }
    }
    $SlotDelay = [math]::Min(45, $DivOffset + ($AssetNum * 2))

    # Auto-check pembaruan skrip tiap pergantian jam (menit ke-00)
    if ((Get-Date).Minute -eq 0 -and (Test-Path "$BaseDir\Updater-Silent.ps1")) {
        Start-Sleep -Seconds $SlotDelay
        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Updater-Silent.ps1`"" -Wait -WindowStyle Hidden
    }

    $BotToken = $Config.TelegramBotToken
    $ChatID   = "$($Config.TelegramChatID)"
    $MyHost   = $env:COMPUTERNAME.ToLower()
    $MyDiv    = $Config.Divisi.ToLower()
    $MyUser   = $Config.NamaUser.ToLower()
    $MyAsset  = $Config.KodeAset.ToLower()

    if ([string]::IsNullOrWhiteSpace($BotToken) -or $BotToken -eq "ISI_TOKEN_BOT_TELEGRAM_ANDA") { exit }

    $LastId  = if (Test-Path $StateFile) { [int64](Get-Content $StateFile -Raw).Trim() } else { 0 }
    $Updates = Invoke-RestMethod -Uri "https://api.telegram.org/bot$BotToken/getUpdates?limit=20" -Method Get -TimeoutSec 15
    $NowUnix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

    if ($Updates.ok -and $Updates.result.Count -gt 0) {
        foreach ($u in $Updates.result) {
            $uid = [int64]$u.update_id
            if ($uid -le $LastId) { continue }

            [System.IO.File]::WriteAllText($StateFile, "$uid", [System.Text.UTF8Encoding]::new($false))
            $LastId = $uid

            # Abaikan pesan lama yang usianya lebih dari 3 menit (180 detik)
            $msgAge = $NowUnix - [int64]$u.message.date
            if ($msgAge -gt 180) { continue }

            $msgChatId = "$($u.message.chat.id)"
            $text = "$($u.message.text)" -replace '```[a-z]*', '' -replace '```', ''
            $text = $text.Trim().ToLower()

            if ($msgChatId -eq $ChatID) {
                if ($text -eq "/update") {
                    Start-Sleep -Seconds $SlotDelay
                    if (Test-Path "$BaseDir\Updater-Silent.ps1") {
                        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Updater-Silent.ps1`"" -Wait -WindowStyle Hidden
                    }
                    # Jalankan Audit-Silent tanpa -SkipSync sebagai verifikasi ganda agar pasti memakai versi terbaru
                    Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Audit-Silent.ps1`"" -WindowStyle Hidden
                }
                elseif ($text -match "^/cek\s+(.+)$") {
                    $target = $matches[1].Trim()
                    if ($target -eq "all" -or $target -eq $MyHost -or $target -eq $MyDiv -or $target -eq $MyAsset -or $MyUser -match [regex]::Escape($target)) {
                        if ($target -ne "all" -and $target -ne $MyDiv) { Start-Sleep -Seconds 1 } else { Start-Sleep -Seconds $SlotDelay }
                        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Audit-Silent.ps1`"" -WindowStyle Hidden
                    }
                }
                elseif ($text -match "^/clean\s+(.+)$") {
                    $target = $matches[1].Trim()
                    if ($target -eq "all" -or $target -eq $MyHost -or $target -eq $MyDiv -or $target -eq $MyAsset -or $MyUser -match [regex]::Escape($target)) {
                        if ($target -ne "all" -and $target -ne $MyDiv) { Start-Sleep -Seconds 1 } else { Start-Sleep -Seconds $SlotDelay }
                        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Audit-Silent.ps1`" -ForceClean" -WindowStyle Hidden
                    }
                }
            }
        }
    }
} finally {
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
