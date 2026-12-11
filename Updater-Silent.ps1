$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir      = "C:\ProgramData\IT_Audit_Agent"
$LocalVerFile = "$BaseDir\version.txt"
$ApiUrl       = "https://api.github.com/repos/hidayat2065/it-audit-agent/contents?ref=main"
$Headers      = @{ "User-Agent" = "IT-Audit-Agent"; "Cache-Control" = "no-cache, no-store"; "Pragma" = "no-cache" }

attrib -h -s "$BaseDir" 2>$null

$LocalVer    = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "0.0" }
$CacheBuster = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

try {
    $VerMeta   = Invoke-RestMethod -Uri "https://api.github.com/repos/hidayat2065/it-audit-agent/contents/version.txt?ref=main&t=$CacheBuster" -Headers $Headers -TimeoutSec 15
    $RemoteVer = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($VerMeta.content -replace '\s',''))).Trim()
} catch { exit }

if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
    try {
        $RepoTree   = Invoke-RestMethod -Uri "$ApiUrl&t=$CacheBuster" -Headers $Headers -TimeoutSec 15
        $AllSuccess = $true

        foreach ($item in $RepoTree) {
            if ($item.type -ne "file") { continue }
            if ($item.name -in @("README.md", "version.txt", "config.json")) { continue }

            try {
                $fileData = Invoke-RestMethod -Uri "$($item.url)&t=$CacheBuster" -Headers $Headers -TimeoutSec 15
                $rawText  = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($fileData.content -replace '\s','')))
                if ($rawText.Length -gt 20) {
                    [System.IO.File]::WriteAllText("$BaseDir\$($item.name)", $rawText, [System.Text.UTF8Encoding]::new($false))
                } else {
                    $AllSuccess = $false
                }
            } catch {
                $AllSuccess = $false
            }
        }

        if ($AllSuccess) {
            [System.IO.File]::WriteAllText($LocalVerFile, $RemoteVer, [System.Text.UTF8Encoding]::new($false))
        }
    } catch {}
}
