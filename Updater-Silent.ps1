$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir      = "C:\ProgramData\IT_Audit_Agent"
$LocalVerFile = "$BaseDir\version.txt"
$ApiBase      = "https://api.github.com/repos/hidayat2065/it-audit-agent/contents"
$RawBase      = "https://raw.githubusercontent.com/hidayat2065/it-audit-agent/main"
$Headers      = @{ "User-Agent" = "IT-Audit-Updater"; "Cache-Control" = "no-cache, no-store"; "Pragma" = "no-cache" }
$Nonce        = [Guid]::NewGuid().ToString("N")

function Get-GitHubFileText {
    param([string]$FileName)
    try {
        $meta = Invoke-RestMethod -Uri "$ApiBase/$FileName`?ref=main&nonce=$Nonce" -Headers $Headers -TimeoutSec 20
        if ($meta.content) {
            return [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($meta.content -replace '\s','')))
        }
    } catch {}
    try {
        return Invoke-RestMethod -Uri "$RawBase/$FileName`?nonce=$Nonce" -Headers $Headers -TimeoutSec 20
    } catch {}
    return $null
}

$LocalVer  = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "0.0" }
$RemoteVer = (Get-GitHubFileText -FileName "version.txt")
if ($RemoteVer) { $RemoteVer = $RemoteVer.Trim() }

if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
    $Files = @("Audit-Silent.ps1", "Bot-Listener.ps1", "Updater-Silent.ps1", "Install-Agent.bat")
    $AllOk = $true

    foreach ($f in $Files) {
        $content = Get-GitHubFileText -FileName $f
        if ($content -and $content.Length -gt 20) {
            [System.IO.File]::WriteAllText("$BaseDir\$f", "$content", [System.Text.UTF8Encoding]::new($false))
        } else {
            $AllOk = $false
        }
    }

    if ($AllOk) {
        [System.IO.File]::WriteAllText($LocalVerFile, $RemoteVer, [System.Text.UTF8Encoding]::new($false))
        # Pastikan jadwal Task Scheduler SysHealthSync berjalan tiap 1 menit
        schtasks /change /tn "Microsoft\Windows\Maintenance\SysHealthSync" /ri 1 >nul 2>&1
    }
}
