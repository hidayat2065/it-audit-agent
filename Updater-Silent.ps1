$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir      = "C:\ProgramData\IT_Audit_Agent"
$LocalVerFile = "$BaseDir\version.txt"
$ZipUrl       = "https://codeload.github.com/hidayat2065/it-audit-agent/zip/refs/heads/main"
$TmpZip       = "$env:TEMP\it_audit_main.zip"
$TmpExtract   = "$env:TEMP\it_audit_extract"
$Headers      = @{ "User-Agent" = "IT-Audit-Updater"; "Cache-Control" = "no-cache" }

try {
    if (Test-Path $TmpZip) { Remove-Item $TmpZip -Force }
    if (Test-Path $TmpExtract) { Remove-Item $TmpExtract -Recurse -Force }

    # Unduh 1 paket ZIP langsung dari codeload.github.com (bebas API rate-limit & selalu real-time)
    Invoke-WebRequest -Uri $ZipUrl -OutFile $TmpZip -Headers $Headers -UseBasicParsing -TimeoutSec 25

    if ((Test-Path $TmpZip) -and ((Get-Item $TmpZip).Length -gt 2000)) {
        Expand-Archive -Path $TmpZip -DestinationPath $TmpExtract -Force
        $RepoFolder = Get-ChildItem -Path $TmpExtract -Directory | Select-Object -First 1

        if ($RepoFolder -and (Test-Path "$($RepoFolder.FullName)\version.txt")) {
            $RemoteVer = (Get-Content "$($RepoFolder.FullName)\version.txt" -Raw).Trim()
            $LocalVer  = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "0.0" }

            if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
                $TargetFiles = @("Audit-Silent.ps1", "Bot-Listener.ps1", "Updater-Silent.ps1", "Install-Agent.bat", "version.txt")
                foreach ($f in $TargetFiles) {
                    $src = "$($RepoFolder.FullName)\$f"
                    if (Test-Path $src) {
                        Copy-Item -Path $src -Destination "$BaseDir\$f" -Force
                    }
                }
                schtasks /change /tn "Microsoft\Windows\Maintenance\SysHealthSync" /ri 1 >nul 2>&1
            }
        }
    }
} finally {
    if (Test-Path $TmpZip) { Remove-Item $TmpZip -Force }
    if (Test-Path $TmpExtract) { Remove-Item $TmpExtract -Recurse -Force }
}
