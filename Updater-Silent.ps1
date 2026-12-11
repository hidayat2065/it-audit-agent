$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir      = "C:\ProgramData\IT_Audit_Agent"
$LocalVerFile = "$BaseDir\version.txt"
$RepoOwner    = "hidayat2065"
$RepoName     = "it-audit-agent"
$Branch       = "main"
$RawBaseUrl   = "https://raw.githubusercontent.com/$RepoOwner/$RepoName/$Branch"
$ApiUrl       = "https://api.github.com/repos/$RepoOwner/$RepoName/contents?ref=$Branch"

$LocalVer    = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "0.0" }
$CacheBuster = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$NoCacheHdr  = @{ "User-Agent" = "IT-Audit-Agent"; "Cache-Control" = "no-cache, no-store"; "Pragma" = "no-cache" }

try {
    $RemoteVer = (Invoke-RestMethod -Uri "$RawBaseUrl/version.txt?t=$CacheBuster" -Headers $NoCacheHdr -TimeoutSec 15).Trim()
} catch { exit }

if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
    try {
        $RepoTree = Invoke-RestMethod -Uri "$ApiUrl&t=$CacheBuster" -Headers $NoCacheHdr -TimeoutSec 15
        $AllSuccess = $true

        foreach ($item in $RepoTree) {
            if ($item.type -ne "file") { continue }
            if ($item.name -in @("README.md", "version.txt", "config.json")) { continue }

            $TmpFile  = "$BaseDir\$($item.name).tmp"
            $DestFile = "$BaseDir\$($item.name)"
            & curl.exe -s -f -L -H "Cache-Control: no-cache" "$($item.download_url)?t=$CacheBuster" -o $TmpFile

            if ((Test-Path $TmpFile) -and ((Get-Item $TmpFile).Length -gt 50)) {
                Copy-Item -Path $TmpFile -Destination $DestFile -Force
                Remove-Item -Path $TmpFile -Force
            } else {
                if (Test-Path $TmpFile) { Remove-Item $TmpFile -Force }
                $AllSuccess = $false
            }
        }

        if ($AllSuccess) {
            $RemoteVer | Out-File -FilePath $LocalVerFile -Encoding ASCII -Force
        }
    } catch {}
}
