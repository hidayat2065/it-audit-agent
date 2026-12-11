$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir      = "C:\ProgramData\IT_Audit_Agent"
$LocalVerFile = "$BaseDir\version.txt"
$RepoUrl      = "https://raw.githubusercontent.com/hidayat2065/it-audit-agent/main"

$LocalVer = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "0.0" }
$CacheBuster = Get-Date -Format "yyyyMMddHHmmss"

try {
    $RemoteVer = (Invoke-RestMethod -Uri "$RepoUrl/version.txt?t=$CacheBuster" -TimeoutSec 15).Trim()
} catch {
    exit
}

if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
    $FilesToUpdate = @("Audit-Silent.ps1", "Bot-Listener.ps1")
    $AllSuccess = $true

    foreach ($file in $FilesToUpdate) {
        $TmpFile  = "$BaseDir\$file.tmp"
        $DestFile = "$BaseDir\$file"
        & curl.exe -s -f -L "$RepoUrl/$file?t=$CacheBuster" -o $TmpFile

        if ((Test-Path $TmpFile) -and ((Get-Item $TmpFile).Length -gt 500)) {
            Move-Item -Path $TmpFile -Destination $DestFile -Force
        } else {
            if (Test-Path $TmpFile) { Remove-Item $TmpFile -Force }
            $AllSuccess = $false
        }
    }

    if ($AllSuccess) {
        $RemoteVer | Out-File -FilePath $LocalVerFile -Encoding ASCII -Force
    }
}
