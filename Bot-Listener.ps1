$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir   = "C:\ProgramData\IT_Audit_Agent"
$Config    = Get-Content "$BaseDir\config.json" -Raw | ConvertFrom-Json
$StateFile = "$BaseDir\last_update.txt"

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, "Global\ITAuditBotListenerMutex", [ref]$createdNew)
if (-not $createdNew) { exit }

try {
    # Auto-check update tiap pergantian jam (menit 00-01) secara out-of-process
    if ((Get-Date).Minute -le 1 -and (Test-Path "$BaseDir\Updater-Silent.ps1")) {
        Start-Sleep -Seconds (Get-Random -Minimum 1 -Maximum 25)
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
    $Updates = Invoke-RestMethod -Uri "https://api.telegram.org/bot$BotToken/getUpdates?limit=20" -Method Get
    $NowUnix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

    if ($Updates.ok -and $Updates.result.Count -gt 0) {
        foreach ($u in $Updates.result) {
            $uid = [int64]$u.update_id
            if ($uid -le $LastId) { continue }

            [System.IO.File]::WriteAllText($StateFile, "$uid", [System.Text.UTF8Encoding]::new($false))
            $LastId = $uid

            $msgAge = $NowUnix - [int64]$u.message.date
            if ($msgAge -gt 180) { continue }

            $msgChatId = "$($u.message.chat.id)"
            $text = "$($u.message.text)" -replace '```[a-z]*', '' -replace '```', ''
            $text = $text.Trim().ToLower()

            if ($msgChatId -eq $ChatID) {
                if ($text -eq "/update") {
                    Start-Sleep -Seconds (Get-Random -Minimum 1 -Maximum 30)
                    if (Test-Path "$BaseDir\Updater-Silent.ps1") {
                        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Updater-Silent.ps1`"" -Wait -WindowStyle Hidden
                    }
                    Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Audit-Silent.ps1`" -SkipSync" -WindowStyle Hidden
                }
                elseif ($text -match "^/cek\s+(.+)$") {
                    $target = $matches[1].Trim()
                    if ($target -eq "all" -or $target -eq $MyHost -or $target -eq $MyDiv -or $target -eq $MyAsset -or $MyUser -match [regex]::Escape($target)) {
                        Start-Sleep -Seconds (Get-Random -Minimum 1 -Maximum 20)
                        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$BaseDir\Audit-Silent.ps1`"" -WindowStyle Hidden
                    }
                }
                elseif ($text -match "^/clean\s+(.+)$") {
                    $target = $matches[1].Trim()
                    if ($target -eq "all" -or $target -eq $MyHost -or $target -eq $MyDiv -or $target -eq $MyAsset -or $MyUser -match [regex]::Escape($target)) {
                        Start-Sleep -Seconds (Get-Random -Minimum 1 -Maximum 20)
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
