$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir      = "C:\ProgramData\IT_Audit_Agent"
$LocalVerFile = "$BaseDir\version.txt"
$RepoOwner    = "hidayat2065"
$RepoName     = "it-audit-agent"
$Branch       = "main"
$ApiUrl       = "https://api.github.com/repos/$RepoOwner/$RepoName/contents?ref=$Branch"
$RawBaseUrl   = "https://raw.githubusercontent.com/$RepoOwner/$RepoName/$Branch"
$Headers      = @{ "User-Agent" = "IT-Audit-Agent"; "Cache-Control" = "no-cache, no-store"; "Pragma" = "no-cache" }

attrib -h -s "$BaseDir" 2>$null
attrib -h -s "$BaseDir\*.*" 2>$null

$LocalVer    = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "0.0" }
$CacheBuster = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$RemoteVer   = ""

# 1. Cek versi terbaru (Prioritas GitHub API, fallback ke Raw CDN jika limit API habis)
try {
    $VerMeta   = Invoke-RestMethod -Uri "https://api.github.com/repos/$RepoOwner/$RepoName/contents/version.txt?ref=$Branch&t=$CacheBuster" -Headers $Headers -TimeoutSec 15
    $RemoteVer = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($VerMeta.content -replace '\s',''))).Trim()
} catch {
    try {
        $RemoteVer = (Invoke-RestMethod -Uri "$RawBaseUrl/version.txt?t=$CacheBuster" -Headers $Headers -TimeoutSec 15).Trim()
    } catch { exit }
}

if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
    $TargetFiles = @("Audit-Silent.ps1", "Bot-Listener.ps1", "Updater-Silent.ps1", "Install-Agent.bat")
    try {
        $RepoTree = Invoke-RestMethod -Uri "$ApiUrl&t=$CacheBuster" -Headers $Headers -TimeoutSec 15
        $ApiFiles = $RepoTree | Where-Object { $_.type -eq "file" -and $_.name -notin @("README.md", "version.txt", "config.json") } | Select-Object -ExpandProperty name
        if ($ApiFiles.Count -gt 0) { $TargetFiles = $ApiFiles }
    } catch {}

    $AllSuccess = $true
    foreach ($fileName in $TargetFiles) {
        $rawText = ""
        try {
            $fileData = Invoke-RestMethod -Uri "https://api.github.com/repos/$RepoOwner/$RepoName/contents/$fileName?ref=$Branch&t=$CacheBuster" -Headers $Headers -TimeoutSec 15
            $rawText  = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($fileData.content -replace '\s','')))
        } catch {
            try {
                $rawText = Invoke-RestMethod -Uri "$RawBaseUrl/$fileName?t=$CacheBuster" -Headers $Headers -TimeoutSec 15
            } catch {}
        }

        if ($rawText -and $rawText.Length -gt 20) {
            [System.IO.File]::WriteAllText("$BaseDir\$fileName", "$rawText", [System.Text.UTF8Encoding]::new($false))
        } else {
            $AllSuccess = $false
        }
    }

    if ($AllSuccess) {
        [System.IO.File]::WriteAllText($LocalVerFile, $RemoteVer, [System.Text.UTF8Encoding]::new($false))
    }
}
