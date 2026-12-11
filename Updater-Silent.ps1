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
$CacheBuster = Get-Date -Format "yyyyMMddHHmmss"

try {
    $RemoteVer = (Invoke-RestMethod -Uri "$RawBaseUrl/version.txt?t=$CacheBuster" -TimeoutSec 15).Trim()
} catch {
    exit
}

if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
    try {
        # Ambil daftar SEMUA file di repository GitHub secara otomatis
        $Headers  = @{ "User-Agent" = "IT-Audit-Agent" }
        $RepoTree = Invoke-RestMethod -Uri "$ApiUrl&t=$CacheBuster" -Headers $Headers -TimeoutSec 15
        $AllSuccess = $true

        foreach ($item in $RepoTree) {
            # Hanya unduh file (abaikan folder dan README.md / version.txt / config.json)
            if ($item.type -ne "file") { continue }
            if ($item.name -in @("README.md", "version.txt", "config.json")) { continue }

            $TmpFile  = "$BaseDir\$($item.name).tmp"
            $DestFile = "$BaseDir\$($item.name)"
            & curl.exe -s -f -L "$($item.download_url)?t=$CacheBuster" -o $TmpFile

            if ((Test-Path $TmpFile) -and ((Get-Item $TmpFile).Length -gt 50)) {
                Move-Item -Path $TmpFile -Destination $DestFile -Force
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
