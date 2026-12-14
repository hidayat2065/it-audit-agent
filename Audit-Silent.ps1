<#
.SYNOPSIS
    Silent Background IT Audit Agent v6.2 (Genuine Windows & Office Verification + Full Hardware Specs + Safe Clean)
#>

param(
    [switch]$SkipSync,
    [switch]$ForceClean
)

$ErrorActionPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir      = "C:\ProgramData\IT_Audit_Agent"
$ToolsDir     = "$BaseDir\Tools"
$ConfigFile   = "$BaseDir\config.json"
$LocalVerFile = "$BaseDir\version.txt"
$ApiUrl       = "https://api.github.com/repos/hidayat2065/it-audit-agent/contents?ref=main"
$RawBaseUrl   = "https://raw.githubusercontent.com/hidayat2065/it-audit-agent/main"
$Headers      = @{ "User-Agent" = "IT-Audit-Agent"; "Cache-Control" = "no-cache, no-store"; "Pragma" = "no-cache" }

attrib -h -s "$BaseDir" 2>$null

# --- 0. AUTO-SYNC SEMUA FILE DARI GITHUB (RAW CDN + BASE64 API FALLBACK) ---
if (-not $SkipSync) {
    $LocalVer    = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "0.0" }
    $CacheBuster = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $RemoteVer   = ""

    try {
        $RemoteVer = (Invoke-RestMethod -Uri "$RawBaseUrl/version.txt?cb=$CacheBuster" -Headers $Headers -TimeoutSec 15).Trim()
    } catch {
        try {
            $VerMeta   = Invoke-RestMethod -Uri "https://api.github.com/repos/hidayat2065/it-audit-agent/contents/version.txt?ref=main&cb=$CacheBuster" -Headers $Headers -TimeoutSec 15
            $RemoteVer = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($VerMeta.content -replace '\s',''))).Trim()
        } catch {}
    }

    if ($RemoteVer -match '^\d+(\.\d+)+$' -and $RemoteVer -ne $LocalVer) {
        $TargetFiles  = @("Audit-Silent.ps1", "Bot-Listener.ps1", "Updater-Silent.ps1", "Install-Agent.bat")
        $AuditUpdated = $false
        $AllSuccess   = $true

        foreach ($fileName in $TargetFiles) {
            $rawText = ""
            try {
                $rawText = Invoke-RestMethod -Uri "$RawBaseUrl/$fileName?cb=$CacheBuster" -Headers $Headers -TimeoutSec 15
            } catch {
                try {
                    $fileData = Invoke-RestMethod -Uri "https://api.github.com/repos/hidayat2065/it-audit-agent/contents/$fileName?ref=main&cb=$CacheBuster" -Headers $Headers -TimeoutSec 15
                    $rawText  = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($fileData.content -replace '\s','')))
                } catch {}
            }

            if ($rawText -and $rawText.Length -gt 20) {
                [System.IO.File]::WriteAllText("$BaseDir\$fileName", "$rawText", [System.Text.UTF8Encoding]::new($false))
                if ($fileName -eq "Audit-Silent.ps1") { $AuditUpdated = $true }
            } else {
                $AllSuccess = $false
            }
        }

        if ($AllSuccess) {
            [System.IO.File]::WriteAllText($LocalVerFile, $RemoteVer, [System.Text.UTF8Encoding]::new($false))
        }

        if ($AuditUpdated) {
            $argList = @("-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", "$BaseDir\Audit-Silent.ps1", "-SkipSync")
            if ($ForceClean) { $argList += "-ForceClean" }
            & powershell.exe @argList
            exit
        }
    }
}

if (-not (Test-Path $ConfigFile)) { exit }
$Config = Get-Content $ConfigFile -Raw | ConvertFrom-Json

$Divisi   = $Config.Divisi
$NamaUser = $Config.NamaUser
$KodeAset = $Config.KodeAset
$BotToken = $Config.TelegramBotToken
$ChatID   = "$($Config.TelegramChatID)"

$SafeUserName = $NamaUser -replace '[^a-zA-Z0-9_-]', '_'
$Hostname     = $env:COMPUTERNAME
$AgentVer     = if (Test-Path $LocalVerFile) { (Get-Content $LocalVerFile -Raw).Trim() } else { "6.2" }

# --- FUNGSI SAFE TEMP & CACHE CLEAN (HANYA JALAN SAAT PERINTAH /clean) ---
function Invoke-SafeTempCacheClean {
    $BeforeFree = (Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'").FreeSpace
    $CutoffTime = (Get-Date).AddHours(-24)

    $TempTargets = @(
        "C:\Windows\Temp\*",
        "C:\ProgramData\Microsoft\Windows\WER\ReportQueue\*",
        "C:\ProgramData\Microsoft\Windows\WER\ReportArchive\*",
        "C:\Windows\Minidump\*"
    )
    Get-ChildItem "C:\Users" -Directory | Where-Object { $_.Name -notin @("Public", "Default", "Default User", "All Users") } | ForEach-Object {
        $TempTargets += "$($_.FullName)\AppData\Local\Temp\*"
    }

    foreach ($pattern in $TempTargets) {
        Get-ChildItem -Path $pattern -Force -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt $CutoffTime } | ForEach-Object {
            Remove-Item -Path $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $WuDownload = "C:\Windows\SoftwareDistribution\Download"
    if (Test-Path $WuDownload) {
        $wuSize = (Get-ChildItem $WuDownload -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
        if ($wuSize -gt 500MB) {
            Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
            Get-ChildItem -Path "$WuDownload\*" -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            Start-Service -Name wuauserv -ErrorAction SilentlyContinue
        }
    }

    $AfterFree  = (Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'").FreeSpace
    $FreedBytes = [math]::Max(0, ($AfterFree - $BeforeFree))
    return [math]::Round($FreedBytes / 1MB, 0)
}

$CleanedMB = 0
$CleanNote = ""

if ($ForceClean) {
    $CleanedMB = Invoke-SafeTempCacheClean
    if ($CleanedMB -ge 1024) {
        $CleanNote = "Temp/Cache Clean: Bebas +$([math]::Round($CleanedMB / 1024, 2)) GB"
    } elseif ($CleanedMB -gt 0) {
        $CleanNote = "Temp/Cache Clean: Bebas +$CleanedMB MB"
    } else {
        $CleanNote = "Temp/Cache Clean: Sudah Bersih (0 MB)"
    }
}

# --- DETEKSI SID USER YANG SEDANG LOGIN ---
$ActiveUserSID = $null
$LoggedUser = (Get-CimInstance Win32_ComputerSystem).UserName
if ($LoggedUser) {
    try {
        $ntAccount = New-Object System.Security.Principal.NTAccount($LoggedUser)
        $ActiveUserSID = $ntAccount.Translate([System.Security.Principal.SecurityIdentifier]).Value
    } catch {}
}
$UserRegRoot = if ($ActiveUserSID -and (Test-Path "Registry::HKEY_USERS\$ActiveUserSID")) {
    "Registry::HKEY_USERS\$ActiveUserSID"
} else {
    "HKCU:"
}

# --- 1. STORAGE ALA HDD SENTINEL + DETEKSI SSD / NVMe / HDD ---
$CdiExe = "$ToolsDir\CrystalDiskInfo\DiskInfo64.exe"
$CdiTxt = "$ToolsDir\CrystalDiskInfo\DiskInfo.txt"
$DiskSentinelList = @()
$DiskTypesFound   = @()
$MinDiskHealth = 100; $MinDiskPerf = 100; $MaxDiskTemp = 0; $HasBadDisk = $false

if (Test-Path $CdiExe) {
    if (Test-Path $CdiTxt) { Remove-Item $CdiTxt -Force }
    Start-Process -FilePath $CdiExe -ArgumentList "/CopyExit" -Wait -WindowStyle Hidden
    
    if (Test-Path $CdiTxt) {
        $CdiRaw = Get-Content $CdiTxt -Raw
        $DriveBlocks = ($CdiRaw -split "\r?\n\s*Model\s*:") | Select-Object -Skip 1
        
        foreach ($block in $DriveBlocks) {
            $Lines = $block -split "\r?\n"
            $ModelName = $Lines[0].Trim()
            $CapText = if ($block -match "Disk Size\s*:\s*([\d.]+\s*[GM]B)") { $matches[1] } else { "-" }
            $InterfaceText = if ($block -match "Interface\s*:\s*([^\r\n]+)") { $matches[1].Trim() } else { "-" }
            $RotRateText   = if ($block -match "Rotation Rate\s*:\s*([^\r\n]+)") { $matches[1].Trim() } else { "" }

            $IsNVMe = ($InterfaceText -match "NVM Express|NVMe")
            $IsSSD  = $IsNVMe -or ($RotRateText -match "SSD") -or ($ModelName -match "SSD|NVMe")

            $MediaLabel = if ($IsNVMe) {
                "NVMe SSD"
            } elseif ($IsSSD) {
                "SATA SSD"
            } elseif ($RotRateText -match "(\d+\s*RPM)") {
                "HDD ($($matches[1]))"
            } else {
                "HDD"
            }
            $DiskTypesFound += if ($IsNVMe) { "NVMe SSD" } elseif ($IsSSD) { "SSD" } else { "HDD" }

            $RawHealth  = if ($block -match "Health Status\s*:\s*([^\r\n]+)") { $matches[1].Trim() } else { "Unknown" }
            $TempVal    = if ($block -match "Temperature\s*:\s*(\d+)\s*C") { [int]$matches[1] } else { 0 }
            $PowerHours = if ($block -match "Power On Hours\s*:\s*(\d+)") { [int]$matches[1] } else { 0 }
            $HostWrites = if ($block -match "Total Host Writes\s*:\s*([^\r\n]+)") { $matches[1].Trim() } else { "-" }

            $HealthPct = 100; $PerfPct = 100; $SmartNotes = @()
            if ($RawHealth -match "\((\d+)\s*%\)") { $HealthPct = [int]$matches[1] }
            elseif ($RawHealth -match "Caution") { $HealthPct = 50; $HasBadDisk = $true }
            elseif ($RawHealth -match "Bad") { $HealthPct = 15; $HasBadDisk = $true }

            if ($block -match "\b05\b\s+\d+\s+\d+\s+\d+\s+([0-9A-Fa-f]{12})") {
                $realloc = [Convert]::ToInt64($matches[1], 16)
                if ($realloc -gt 0) { $HasBadDisk = $true; $SmartNotes += "$realloc Reallocated Sectors"; if ($HealthPct -gt 60) { $HealthPct = [math]::Max(20, 100 - ($realloc * 5)) } }
            }
            if ($block -match "\bC5\b\s+\d+\s+\d+\s+\d+\s+([0-9A-Fa-f]{12})") {
                $pending = [Convert]::ToInt64($matches[1], 16)
                if ($pending -gt 0) { $HasBadDisk = $true; $SmartNotes += "$pending Pending Sectors"; if ($HealthPct -gt 55) { $HealthPct = [math]::Max(15, 100 - ($pending * 8)) } }
            }
            if ($block -match "\bC7\b\s+\d+\s+\d+\s+\d+\s+([0-9A-Fa-f]{12})") {
                $crcErr = [Convert]::ToInt64($matches[1], 16)
                if ($crcErr -gt 0) { $PerfPct = [math]::Max(60, 100 - [math]::Min(40, [math]::Floor($crcErr / 5))); $SmartNotes += "$crcErr CRC Errors" }
            }

            $HealthLabel = if ($HealthPct -ge 80) { "SEHAT" } elseif ($HealthPct -ge 60) { "NORMAL" } elseif ($HealthPct -ge 40) { "USANG" } else { "KRITIS" }
            if ($SmartNotes.Count -gt 0) { $HealthLabel += " - " + ($SmartNotes -join ", ") }

            $PowerDays = [math]::Floor($PowerHours / 24); $RemHours = $PowerHours % 24
            $PowerTimeStr = if ($PowerHours -gt 0) { "$PowerHours jam ($PowerDays hari, $RemHours jam)" } else { "N/A" }

            $EstLifeStr = "N/A"
            if ($PowerHours -gt 0) {
                if ($IsSSD) {
                    $WearUsed = 100 - $HealthPct
                    if ($WearUsed -le 0) { $EstLifeStr = "> 1.000 hari" }
                    else { $EstDays = [math]::Round(($HealthPct * ($PowerHours / $WearUsed)) / 24, 0); $EstLifeStr = if ($EstDays -gt 1000) { "> 1.000 hari" } else { "~$EstDays hari" } }
                } else {
                    $EstDays = [math]::Round(([math]::Max(0, 28000 - $PowerHours) / 24) * ($HealthPct / 100), 0)
                    $EstLifeStr = if ($EstDays -gt 1000) { "> 1.000 hari" } else { "~$EstDays hari" }
                }
            }

            if ($HealthPct -lt $MinDiskHealth) { $MinDiskHealth = $HealthPct }
            if ($PerfPct -lt $MinDiskPerf) { $MinDiskPerf = $PerfPct }
            if ($TempVal -gt $MaxDiskTemp) { $MaxDiskTemp = $TempVal }

            $TempStr = if ($TempVal -gt 0) { "$($TempVal)C" } else { "-" }
            $WriteStr = if ($HostWrites -ne "-") { " | Total Write: $HostWrites" } else { "" }
            $DiskSentinelList += "[$MediaLabel] $ModelName [$CapText] | Perf: $PerfPct% | Health: $HealthPct% ($HealthLabel) | Suhu: $TempStr | Power On: $PowerTimeStr | Sisa Umur: $EstLifeStr$WriteStr"
        }
        Remove-Item $CdiTxt -Force
    }
}
if ($DiskSentinelList.Count -eq 0) {
    foreach ($disk in (Get-PhysicalDisk)) {
        $bus = if ($disk.BusType -eq "NVMe") { "NVMe " } else { "" }
        $mType = "$bus$($disk.MediaType)"
        $DiskTypesFound += $mType
        $DiskSentinelList += "[$mType] $($disk.FriendlyName) [$([math]::Round($disk.Size/1GB,0))GB] | Status: $($disk.HealthStatus)"
    }
}
$StorageSummary = $DiskSentinelList -join " ; "
$StorageTypeTag = if ($DiskTypesFound.Count -gt 0) { ($DiskTypesFound | Select-Object -Unique) -join "+" } else { "Disk" }

# --- 2. SUHU CPU / MOTHERBOARD / DISK FALLBACK ---
$LhmDll = "$ToolsDir\LibreHardwareMonitor\LibreHardwareMonitorLib.dll"
$CpuTempText = "N/A"; $MaxCpuTemp = 0
if (Test-Path $LhmDll) {
    try {
        Unblock-File -Path "$ToolsDir\LibreHardwareMonitor\*" -ErrorAction SilentlyContinue
        Add-Type -Path $LhmDll -ErrorAction Stop
        $comp = New-Object LibreHardwareMonitor.Hardware.Computer
        $comp.IsCpuEnabled = $true
        $comp.IsGpuEnabled = $true
        $comp.IsMotherboardEnabled = $true
        $comp.Open()
        $TempReadings = @()
        foreach ($hw in $comp.Hardware) {
            $hw.Update()
            foreach ($sub in $hw.SubHardware) { $sub.Update() }
            $allSensors = @($hw.Sensors) + @($hw.SubHardware | ForEach-Object { $_.Sensors })
            foreach ($sensor in $allSensors) {
                if ($sensor.SensorType -eq "Temperature" -and $null -ne $sensor.Value -and $sensor.Value -gt 5 -and $sensor.Value -lt 125) {
                    if ($sensor.Name -match "Package|Core|Tctl|Tdie|CPUTIN|CPU|GPU|System|Ambient") {
                        $val = [math]::Round($sensor.Value, 1)
                        $TempReadings += "$($sensor.Name): $($val)C"
                        if ($val -gt $MaxCpuTemp) { $MaxCpuTemp = $val }
                    }
                }
            }
        }
        $comp.Close()
        if ($TempReadings.Count -gt 0) {
            $CpuTempText = ($TempReadings | Select-Object -Unique | Select-Object -First 2) -join " | "
        }
    } catch {}
}
if ($CpuTempText -eq "N/A") {
    $AcpiTemp = Get-CimInstance -Namespace "root\wmi" -ClassName "MSAcpi_ThermalZoneTemperature" | Select-Object -First 1
    if ($AcpiTemp) {
        $Celsius = [math]::Round(($AcpiTemp.CurrentTemperature / 10) - 273.15, 1)
        if ($Celsius -gt 5 -and $Celsius -lt 125) { $CpuTempText = "ACPI: $($Celsius)C"; $MaxCpuTemp = $Celsius }
    }
}
if ($CpuTempText -eq "N/A") {
    if ($MaxDiskTemp -gt 0) {
        $CpuTempText = "Disk: $($MaxDiskTemp)C (No CPU Sensor)"
    } else {
        $WinDiskTemp = (Get-PhysicalDisk | Get-StorageReliabilityCounter | Where-Object { $_.Temperature -gt 0 } | Select-Object -First 1).Temperature
        if ($WinDiskTemp -gt 0) { $CpuTempText = "Disk: $($WinDiskTemp)C (No CPU Sensor)" }
        else { $CpuTempText = "Tidak Didukung BIOS" }
    }
}

# --- 3. HARDWARE LENGKAP: CPU SERI, SEMUA GPU, RAM DDR & SLOT, MOTHERBOARD, BATERAI ---
$cs    = Get-CimInstance Win32_ComputerSystem
$bios  = Get-CimInstance Win32_BIOS
$board = Get-CimInstance Win32_BaseBoard
$os    = Get-CimInstance Win32_OperatingSystem
$cpu   = Get-CimInstance Win32_Processor | Select-Object -First 1
$gpus  = Get-CimInstance Win32_VideoController

$BrandModel   = "$($cs.Manufacturer) $($cs.Model)"
$BoardInfo    = "$($board.Manufacturer) $($board.Product)".Trim()
$SerialNumber = $bios.SerialNumber

$CpuCleanName = ($cpu.Name -replace '\(R\)|\(TM\)|CPU\s*@.*|Processor|with Radeon Graphics', '').Trim() -replace '\s+', ' '
$CpuSummary   = "$CpuCleanName ($($cpu.NumberOfCores)C/$($cpu.NumberOfLogicalProcessors)T)"

$GpuList = @()
foreach ($g in $gpus) {
    $gName = ($g.Name -replace '\(R\)|\(TM\)', '').Trim()
    if ($gName -and $gName -notmatch "Microsoft Basic Display") {
        $vramGB = [math]::Round($g.AdapterRAM / 1GB, 0)
        if ($vramGB -ge 2 -and $gName -match "NVIDIA|AMD Radeon RX|GTX|RTX|Quadro|Arc") {
            $GpuList += "$gName ($($vramGB)GB)"
        } else {
            $GpuList += $gName
        }
    }
}
$GpuSummary = if ($GpuList.Count -gt 0) { ($GpuList | Select-Object -Unique) -join " + " } else { "Tidak Terdeteksi" }

$RamSticks     = Get-CimInstance Win32_PhysicalMemory
$MemArray      = Get-CimInstance Win32_PhysicalMemoryArray | Select-Object -First 1
$TotalSlots    = if ($MemArray.MemoryDevices -gt 0) { $MemArray.MemoryDevices } else { $RamSticks.Count }
$UsedSlots     = ($RamSticks | Measure-Object).Count

$TotalRAM_GB   = [math]::Round(($RamSticks | Measure-Object -Property Capacity -Sum).Sum / 1GB, 0)
if ($TotalRAM_GB -eq 0) { $TotalRAM_GB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1) }

$FirstStick    = $RamSticks | Select-Object -First 1
$MemCode       = if ($FirstStick.SMBIOSMemoryType -gt 0) { $FirstStick.SMBIOSMemoryType } else { $FirstStick.MemoryType }
$AvgSpeed      = ($RamSticks | Measure-Object -Property Speed -Maximum).Maximum

$DdrType = switch ($MemCode) {
    20 { "DDR" }
    21 { "DDR2" }
    24 { "DDR3" }
    26 { "DDR4" }
    34 { "DDR5" }
    35 { "LPDDR5" }
    default {
        if ($AvgSpeed -ge 4800) { "DDR5" }
        elseif ($AvgSpeed -ge 2133) { "DDR4" }
        elseif ($AvgSpeed -ge 800) { "DDR3" }
        else { "DDR" }
    }
}

$StickSizes    = ($RamSticks | ForEach-Object { "$([math]::Round($_.Capacity/1GB,0))GB" }) -join "+"
$RamSlotDetail = ($RamSticks | ForEach-Object { "$([math]::Round($_.Capacity/1GB,0))GB $DdrType ($($_.Speed)MHz)" }) -join " + "
$SpeedTag      = if ($AvgSpeed -gt 0) { " $($AvgSpeed)MHz" } else { "" }
$SlotTag       = if ($TotalSlots -gt $UsedSlots) { "$UsedSlots/$TotalSlots Slot Kosong" } else { "$UsedSlots/$TotalSlots Slot" }

$FreeRAM_GB    = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
$UsableRAM_GB  = [math]::Round($cs.TotalPhysicalMemory / 1GB, 2)
$RAM_Usage_Pct = [math]::Round((($UsableRAM_GB - $FreeRAM_GB) / $UsableRAM_GB) * 100, 1)
$RamShortLine  = "$TotalRAM_GB GB $DdrType$SpeedTag [$StickSizes | $SlotTag] (Terpakai $RAM_Usage_Pct%)"

$ColdBootTime = $os.LastBootUpTime
$WakeEvent    = Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-Power-Troubleshooter'; Id=1} -MaxEvents 1
$ActiveStart  = $ColdBootTime
if ($WakeEvent -and $WakeEvent.TimeCreated -gt $ColdBootTime) {
    $ActiveStart = $WakeEvent.TimeCreated
}
$ActiveSpan   = (Get-Date) - $ActiveStart
$LastBootStr  = $ActiveStart.ToString("dd/MM HH:mm")

$LastOffEvent = Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(6006, 1074, 42)} -MaxEvents 1
$LastOffStr   = if ($LastOffEvent) { $LastOffEvent.TimeCreated.ToString("dd/MM HH:mm") } else { "N/A" }

$FullShutdownEvent = Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(6006, 1074)} -MaxEvents 1
$DaysSinceFullRestart = if ($FullShutdownEvent) { [math]::Floor(((Get-Date) - $FullShutdownEvent.TimeCreated).TotalDays) } else { [math]::Floor(((Get-Date) - $ColdBootTime).TotalDays) }

$AllDrives = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3"
$DriveDetails = @(); $DriveC_FreePct = 100; $DriveC_Summary = "N/A"
foreach ($d in $AllDrives) {
    $tot = [math]::Round($d.Size / 1GB, 1); $free = [math]::Round($d.FreeSpace / 1GB, 1)
    $pct = if ($tot -gt 0) { [math]::Round(($free / $tot) * 100, 1) } else { 0 }
    if ($d.DeviceID -eq "C:") {
        $DriveC_FreePct = $pct
        $DriveC_Summary = "$free / $tot GB ($pct%)"
    }
    $DriveDetails += "$($d.DeviceID) Free $free/$tot GB ($pct%)"
}
$AllDrivesSummary = $DriveDetails -join " | "

$Battery = Get-CimInstance Win32_Battery
$BatHealthPct = "PC Desktop"; $DesignCap = 0; $FullCap = 0; $CycleCount = "-"
if ($Battery) {
    $BatStatic = Get-CimInstance -Namespace "root\wmi" -ClassName "BatteryStaticData" | Select-Object -First 1
    $BatFull   = Get-CimInstance -Namespace "root\wmi" -ClassName "BatteryFullChargedCapacity" | Select-Object -First 1
    $BatCycle  = Get-CimInstance -Namespace "root\wmi" -ClassName "BatteryCycleCount" | Select-Object -First 1
    if ($BatStatic.DesignedCapacity -gt 0 -and $BatFull.FullChargedCapacity -gt 0) {
        $DesignCap = [int]$BatStatic.DesignedCapacity; $FullCap = [int]$BatFull.FullChargedCapacity
        if ($BatCycle.CycleCount -gt 0) { $CycleCount = $BatCycle.CycleCount }
    }
    if ($DesignCap -eq 0 -or $FullCap -eq 0) {
        $TempXml = "$env:TEMP\bat_silent.xml"
        powercfg /batteryreport /xml /output $TempXml 2>$null | Out-Null
        if (Test-Path $TempXml) {
            [xml]$BatXml = Get-Content $TempXml
            $BatNode = $BatXml.BatteryReport.Batteries.Battery | Select-Object -First 1
            if ($BatNode) { $DesignCap = [int]$BatNode.DesignCapacity; $FullCap = [int]$BatNode.FullChargeCapacity; if ($BatNode.CycleCount -and $BatNode.CycleCount -ne "0") { $CycleCount = $BatNode.CycleCount } }
            Remove-Item $TempXml -Force
        }
    }
    if ($DesignCap -gt 0 -and $FullCap -gt 0) {
        $BatHealthPct = [math]::Round(($FullCap / $DesignCap) * 100, 1)
        $BatKondisi = if ($BatHealthPct -ge 80) { "SEHAT" } elseif ($BatHealthPct -ge 60) { "NORMAL" } elseif ($BatHealthPct -ge 40) { "USANG" } else { "KRITIS" }
        $BatteryStatus = "Health: $BatHealthPct% [$BatKondisi] | $FullCap / $DesignCap mWh | Cycle: $CycleCount | Charge: $($Battery.EstimatedChargeRemaining)%"
    } else {
        $BatteryStatus = "Health: N/A | Status: $($Battery.Status) | Charge: $($Battery.EstimatedChargeRemaining)%"
    }
} else {
    $BatteryStatus = "Tidak Ada Baterai (PC Desktop)"
}

# --- 4. AKUN WINDOWS, VERIFIKASI KEASLIAN LISENSI WINDOWS & OFFICE (ASLI VS CRACK) ---
$MsAccounts = @()
$IdRegPath = "$UserRegRoot\Software\Microsoft\IdentityCRL\UserExtendedProperties"
if (Test-Path $IdRegPath) {
    $Emails = Get-ChildItem $IdRegPath | Select-Object -ExpandProperty PSChildName
    if ($Emails) { $MsAccounts += $Emails }
}
if ($MsAccounts.Count -eq 0) {
    $StoredIds = Get-ChildItem "HKLM:\SOFTWARE\Microsoft\IdentityStore\Cache" -Recurse | Get-ItemProperty | Where-Object { $_.UserName -match "@" } | Select-Object -ExpandProperty UserName -Unique
    if ($StoredIds) { $MsAccounts += $StoredIds }
}
$TipeLoginWindows = if ($MsAccounts.Count -gt 0) { "Akun Microsoft ($($MsAccounts -join ', '))" } else { "Akun Lokal ($LoggedUser)" }

$OfficeVersionList = @()
$C2RConfigPath = "HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration"
if (Test-Path $C2RConfigPath) {
    $c2r = Get-ItemProperty -Path $C2RConfigPath
    if ($c2r.ProductReleaseIds) {
        $rawId = "$($c2r.ProductReleaseIds)"
        $friendlyOffice = switch -Regex ($rawId) {
            "O365|365"          { "Office 365" }
            "HomeStudent2024"   { "Office H&S 2024" }
            "HomeBusiness2024"  { "Office H&B 2024" }
            "ProPlus2024"       { "Office ProPlus 2024" }
            "HomeStudent2021"   { "Office H&S 2021" }
            "HomeBusiness2021"  { "Office H&B 2021" }
            "ProPlus2021"       { "Office ProPlus 2021" }
            "HomeStudent2019"   { "Office H&S 2019" }
            "HomeBusiness2019"  { "Office H&B 2019" }
            "ProPlus2019"       { "Office ProPlus 2019" }
            "2016"              { "Office 2016" }
            default             { "Office ($rawId)" }
        }
        $OfficeVersionList += "$friendlyOffice ($($c2r.Platform))"
    }
}
if ($OfficeVersionList.Count -eq 0) {
    $InstalledOffices = Get-ItemProperty @("HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*") |
                        Where-Object { $_.DisplayName -match "^Microsoft (Office|365)" -and $_.DisplayName -notmatch "MUI|Language|Viewer|Update|Component|Tools|OneNote" } |
                        Select-Object -ExpandProperty DisplayName -Unique
    if ($InstalledOffices) { $OfficeVersionList += $InstalledOffices }
}
$VersiOfficeInfo = if ($OfficeVersionList.Count -gt 0) { ($OfficeVersionList | Select-Object -Unique) -join " | " } else { "Tidak Terdeteksi" }

# Cek Kunci OEM Tertanam di BIOS Motherboard (MSDM Table)
$SlsService  = Get-CimInstance -ClassName SoftwareLicensingService | Select-Object -First 1
$BiosOemKey  = if ($SlsService) { "$($SlsService.OA3xOriginalProductKey)".Trim() } else { "" }
$HasBiosKey  = ($BiosOemKey.Length -ge 25)
$BiosKeyTail = if ($HasBiosKey) { $BiosOemKey.Substring($BiosOemKey.Length - 5) } else { "" }

# Cek Status & Channel Aktivasi Windows
$WinSlp = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' and PartialProductKey IS NOT NULL" | Select-Object -First 1
$WinLicType   = "Belum Aktif"
$IsCrackedWin = $false

if ($WinSlp -and $WinSlp.LicenseStatus -eq 1) {
    $desc      = "$($WinSlp.Description)"
    $kmsHost   = "$($WinSlp.KeyManagementServiceName)"
    $graceDays = [math]::Round($WinSlp.GracePeriodRemaining / 1440, 0)

    if ($desc -match "OEM_DM|OEM_COA") {
        $WinLicType = if ($HasBiosKey) { "Asli (OEM BIOS ...$BiosKeyTail)" } else { "Asli (OEM Bawaan)" }
    } elseif ($desc -match "RETAIL") {
        $WinLicType = if ($HasBiosKey) { "Asli (Retail + OEM BIOS ...$BiosKeyTail)" } else { "Asli (Retail / Digital)" }
    } elseif ($desc -match "VOLUME_KMSCLIENT") {
        $IsCrackedWin = $true
        $biosHint     = if ($HasBiosKey) { " | Ada Key BIOS ...$BiosKeyTail" } else { "" }
        $WinLicType   = if ($kmsHost) { "Crack/KMS ($kmsHost | Sisa $graceDays hr$biosHint)" } else { "Crack/KMS (Volume | Sisa $graceDays hr$biosHint)" }
    } elseif ($desc -match "VOLUME_MAK") {
        $WinLicType = "Volume MAK ($($WinSlp.PartialProductKey))"
    } else {
        $WinLicType = "Aktif ($($WinSlp.PartialProductKey))"
    }
}

# Pindai Jejak Service / Scheduled Task / File Aktivator
$CrackIndicators = @()
$SuspectServices = Get-Service | Where-Object { $_.Name -match "KMS|AutoKMS|ServiceKMSELDI" -or $_.DisplayName -match "KMSpico|AutoKMS" }
if ($SuspectServices) { $CrackIndicators += "Service KMS" }

$SuspectTasks = Get-ScheduledTask | Where-Object { $_.TaskName -match "AutoKMS|KMSpico|R@1n" }
if ($SuspectTasks) { $CrackIndicators += "Task KMS" }

if ((Test-Path "C:\Windows\SECOH-QAD.exe") -or (Test-Path "C:\Windows\AutoKMS")) {
    $CrackIndicators += "File Aktivator"
}

# Cek Status & Channel Aktivasi Office + Injeksi OHook
$OfficeLicType   = "Tidak Terdeteksi"
$IsCrackedOffice = $false
$OffSlp = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='0ff1ce15-a989-479d-af46-f275c6370663' and PartialProductKey IS NOT NULL" | Select-Object -First 1
if ($OffSlp -and $OffSlp.LicenseStatus -eq 1) {
    $offDesc = "$($OffSlp.Description)"
    if ($offDesc -match "RETAIL|OEM") {
        $OfficeLicType = "Asli (Retail/OEM)"
    } elseif ($offDesc -match "VOLUME_KMSCLIENT") {
        $IsCrackedOffice = $true
        $OfficeLicType   = "Crack/KMS (Volume)"
    } elseif ($offDesc -match "VOLUME_MAK") {
        $OfficeLicType   = "Volume MAK"
    } else {
        $OfficeLicType   = "Aktif ($($OffSlp.PartialProductKey))"
    }
}

$OhookPaths = @(
    "C:\Program Files\Microsoft Office\root\vfs\System\sppc.dll",
    "C:\Program Files (x86)\Microsoft Office\root\vfs\System\sppc.dll"
)
foreach ($p in $OhookPaths) {
    if (Test-Path $p) {
        $IsCrackedOffice = $true
        $OfficeLicType   = "Crack (OHook Patch)"
        $CrackIndicators += "OHook DLL"
    }
}

if ($CrackIndicators.Count -gt 0 -and -not $IsCrackedWin -and -not $IsCrackedOffice) {
    $IsCrackedWin = $true
    $WinLicType  += " [Jejak: $($CrackIndicators -join ', ')]"
}

$NetAdapter = Get-NetAdapter | Where-Object { $_.Status -eq "Up" -and $_.InterfaceDescription -notmatch "Virtual|Loopback|Bluetooth|Tailscale" } | Select-Object -First 1
$IPAddress  = (Get-NetIPAddress -InterfaceIndex $NetAdapter.ifIndex -AddressFamily IPv4).IPAddress
$NetInfo    = if ($NetAdapter) { "$($NetAdapter.Name) ($($NetAdapter.LinkSpeed)) - IP: $IPAddress" } else { "Offline" }

$Tpm = Get-Tpm; $TpmStatus = if ($Tpm.TpmPresent -and $Tpm.TpmReady) { "Aktif" } else { "Off" }
$BitLocker = Get-BitLockerVolume -MountPoint "C:"; $BitLockerStatus = if ($BitLocker -and $BitLocker.ProtectionStatus -eq "On") { "On" } else { "Off" }
$AV = Get-CimInstance -Namespace "root\SecurityCenter2" -ClassName "AntiVirusProduct"; $AVStatus = if ($AV) { ($AV.displayName -join ", ") } else { "Tidak Terdeteksi" }

$LastHotfix = Get-HotFix | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending | Select-Object -First 1
$DaysSinceUpdate = 999
$LastUpdateStr   = "Tidak Terdeteksi"
if ($LastHotfix) {
    $DaysSinceUpdate = [math]::Floor(((Get-Date) - $LastHotfix.InstalledOn).TotalDays)
    $LastUpdateStr   = "$($LastHotfix.InstalledOn.ToString('dd/MM/yyyy')) ($DaysSinceUpdate hari lalu)"
}

$BootEvent   = Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Diagnostics-Performance/Operational'; ID=100} -MaxEvents 1
$BootTimeSec = 0; $BootInfo = "N/A"
if ($BootEvent) {
    [xml]$BootXml = $BootEvent.ToXml()
    $BootTimeMs   = ($BootXml.Event.EventData.Data | Where-Object {$_.Name -eq 'BootTime'}).'#text'
    $BootTimeSec  = [math]::Round($BootTimeMs / 1000, 1); $BootInfo = "$BootTimeSec detik"
}

$EnabledStartupList = @()
$StartupPairs = @(
    @{ Run = "$UserRegRoot\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"; App = "$UserRegRoot\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" },
    @{ Run = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"; App = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" },
    @{ Run = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run"; App = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run" }
)
foreach ($pair in $StartupPairs) {
    if (Test-Path $pair.Run) {
        $runProps = Get-ItemProperty -Path $pair.Run
        $appProps = if (Test-Path $pair.App) { Get-ItemProperty -Path $pair.App } else { $null }
        $runProps.PSObject.Properties | Where-Object { $_.Name -notmatch "^PS" } | ForEach-Object {
            $itemName = $_.Name; $isEnabled = $true
            if ($appProps -and ($appProps.PSObject.Properties.Name -contains $itemName)) {
                $bytes = $appProps.$itemName
                if ($bytes -is [byte[]] -and $bytes.Length -gt 0 -and ($bytes[0] % 2 -ne 0)) { $isEnabled = $false }
            }
            if ($isEnabled) {
                $exeName = if ($_.Value -match '([^\\/" ]+\.exe)') { $matches[1] } else { $itemName }
                $EnabledStartupList += $exeName
            }
        }
    }
}
$EnabledStartupCount = $EnabledStartupList.Count
$EnabledStartupNames = if ($EnabledStartupCount -gt 0) { $EnabledStartupList -join ", " } else { "Tidak ada" }
$TopRamApps = (Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 5 | ForEach-Object { "$($_.ProcessName) ($([math]::Round($_.WorkingSet64/1MB,0))MB)" }) -join ", "

# --- 5. LOG ERROR 14 HARI TERAKHIR ---
$StartDate      = (Get-Date).AddDays(-14)
$CriticalEvents = @()

$SysCrashes = Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(41, 1001); StartTime=$StartDate}
$CrashCount = ($SysCrashes | Measure-Object).Count
if ($CrashCount -gt 0) { $CriticalEvents += "BSOD/Mati Mendadak: $($CrashCount)x" }

$DiskErrors     = Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(7, 11, 51, 153); StartTime=$StartDate}
$HardDiskErrors = ($DiskErrors | Where-Object { $_.Id -in @(7, 11, 51) } | Measure-Object).Count
$IoRetryCount   = ($DiskErrors | Where-Object { $_.Id -eq 153 } | Measure-Object).Count

if ($HardDiskErrors -gt 0 -and $IoRetryCount -gt 0) {
    $CriticalEvents += "Disk Error: $($HardDiskErrors)x (IO Retry: $($IoRetryCount)x)"
} elseif ($HardDiskErrors -gt 0) {
    $CriticalEvents += "Disk Error: $($HardDiskErrors)x"
} elseif ($IoRetryCount -gt 0) {
    $CriticalEvents += "Disk IO Retry: $($IoRetryCount)x"
}

$AppErrors   = Get-WinEvent -FilterHashtable @{LogName='Application'; Id=@(1000, 1002); StartTime=$StartDate}
$AppErrCount = ($AppErrors | Measure-Object).Count
if ($AppErrCount -gt 0) {
    $TopCrashedApp = $AppErrors | ForEach-Object {
        $msgFirstLine = ($_.Message -split "\r?\n")[0]
        if ($msgFirstLine -match "application name:\s*([^,\r\n]+)" -or $msgFirstLine -match "program\s+([^\s,\r\n]+)") { $matches[1].Trim() } else { $null }
    } | Where-Object { $_ } | Group-Object | Sort-Object Count -Descending | Select-Object -First 1

    if ($TopCrashedApp) {
        $CriticalEvents += "App Crash: $($AppErrCount)x (Utama: $($TopCrashedApp.Name))"
    } else {
        $CriticalEvents += "App Crash/Hang: $($AppErrCount)x"
    }
}
$LogErrorSummary = if ($CriticalEvents.Count -gt 0) { $CriticalEvents -join " | " } else { "Aman (0 Critical Error)" }

# --- 6. ANALISIS REKOMENDASI OTOMATIS ---
$Catatan = @()
if ($TotalRAM_GB -lt 8) { $Catatan += "RAM < 8GB (Wajib Upgrade $DdrType)" }
elseif ($TotalRAM_GB -lt 16 -and ($Divisi -eq "Keuangan" -or $Divisi -eq "Media")) { $Catatan += "RAM $($TotalRAM_GB)GB $DdrType kurang ideal untuk $Divisi" }
if ($StorageSummary -match "\[HDD" -and $StorageSummary -notmatch "SSD|NVMe") { $Catatan += "OS masih di HDD (Wajib Upgrade SSD)" }
if ($DriveC_FreePct -lt 15) { $Catatan += "Sisa Drive C kritis ($DriveC_Summary)" }
if ($HasBadDisk -or $MinDiskHealth -lt 40) { $Catatan += "Storage KRITIS (Health $MinDiskHealth%)" }
elseif ($MinDiskHealth -lt 60) { $Catatan += "Storage USANG (Health $MinDiskHealth%)" }
if ($MaxCpuTemp -gt 85) { $Catatan += "CPU/GPU Overheat ($($MaxCpuTemp)C - Wajib Ganti Pasta/Bersihkan Fan)" }
elseif ($MaxCpuTemp -ge 80) { $Catatan += "Suhu CPU Tinggi ($($MaxCpuTemp)C - Perlu Cek Fan/Debu)" }
if ($BatHealthPct -is [double]) {
    if ($BatHealthPct -lt 40) { $Catatan += "Baterai KRITIS ($BatHealthPct%)" }
    elseif ($BatHealthPct -lt 60) { $Catatan += "Baterai USANG ($BatHealthPct%)" }
}
if ($os.Caption -notmatch "Windows 11") { $Catatan += "Belum Windows 11" }
if ($WinLicType -eq "Belum Aktif") { $Catatan += "Lisensi Windows belum aktif" }
elseif ($IsCrackedWin) { $Catatan += "Lisensi Windows Crack/KMS ($WinLicType)" }
if ($IsCrackedOffice) { $Catatan += "Lisensi Office Crack/Tidak Resmi ($OfficeLicType)" }
if ($DaysSinceUpdate -gt 90) { $Catatan += "Windows lama tidak update ($DaysSinceUpdate hari)" }
if ($DaysSinceFullRestart -ge 7) { $Catatan += "Belum full restart selama $DaysSinceFullRestart hari" }
if ($EnabledStartupCount -gt 8) { $Catatan += "Startup aktif banyak ($EnabledStartupCount app)" }
if ($CrashCount -ge 2) { $Catatan += "Sering BSOD/Mati mendadak ($($CrashCount)x)" }
if ($HardDiskErrors -ge 5) { $Catatan += "Disk Controller/Bad Block Error ($($HardDiskErrors)x - Cek Kabel/SSD)" }
elseif ($IoRetryCount -ge 50) { $Catatan += "Disk IO Retry Tinggi ($($IoRetryCount)x - Cek Driver Storage/SSD)" }

$StatusKelayakan = if ($Catatan.Count -eq 0) { "LAYAK PAKAI (OPTIMAL)" } else { "PERLU TINDAKAN / UPGRADE" }
$Rekomendasi     = if ($Catatan.Count -eq 0) { "Semua indikator prima." } else { $Catatan -join " ; " }

# --- 7. SIMPAN FILE LOKAL & KIRIM KE TELEGRAM BOT ---
$ReportObject = [PSCustomObject]@{
    Tanggal_Audit    = (Get-Date -Format "yyyy-MM-dd HH:mm")
    Versi_Agen       = $AgentVer
    Divisi           = $Divisi
    Nama_User        = $NamaUser
    Kode_Aset        = $KodeAset
    Hostname         = $Hostname
    Akun_Windows     = $TipeLoginWindows
    Merk_Model       = $BrandModel
    Motherboard      = $BoardInfo
    Serial_Number    = $SerialNumber
    OS_Lisensi       = "$($os.Caption) [Build $($os.BuildNumber)] - $WinLicType"
    Office_Lisensi   = "$VersiOfficeInfo - $OfficeLicType"
    Windows_Update   = $LastUpdateStr
    Prosesor         = $CpuSummary
    GPU_Terdeteksi   = $GpuSummary
    Suhu_CPU_GPU     = $CpuTempText
    RAM_Detail       = "$TotalRAM_GB GB $DdrType [$RamSlotDetail | $SlotTag] (Terpakai: $RAM_Usage_Pct%)"
    Tipe_Storage     = $StorageTypeTag
    Storage_Sentinel = $StorageSummary
    Partisi_Disk     = $AllDrivesSummary
    Clean_Result     = if ($CleanNote) { $CleanNote } else { "Tidak Dijalankan" }
    Baterai          = $BatteryStatus
    Jaringan         = $NetInfo
    Keamanan         = "TPM: $TpmStatus | BitLocker C: $BitLockerStatus | AV: $AVStatus"
    Riwayat_Hidup    = "Aktif Sejak: $LastBootStr ($($ActiveSpan.Days)h $($ActiveSpan.Hours)j) | Mati Sblmnya: $LastOffStr | Full Restart: $DaysSinceFullRestart hari lalu | Booting: $BootInfo | Startup: $EnabledStartupCount app"
    Log_Error_14Hari = $LogErrorSummary
    Top_5_RAM_App    = $TopRamApps
    Status_Kelayakan = $StatusKelayakan
    Rekomendasi_IT   = $Rekomendasi
}

$OutDir = "$BaseDir\Logs"
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$ReportTxtPath = "$OutDir\$($Divisi)_$($SafeUserName)_$($Hostname).txt"

$ReportObject | Format-List | Out-File -FilePath $ReportTxtPath -Encoding UTF8
"`n--- STARTUP AKTIF ($EnabledStartupCount) ---`n$EnabledStartupNames" | Out-File -FilePath $ReportTxtPath -Append -Encoding UTF8

if (-not [string]::IsNullOrWhiteSpace($BotToken) -and $BotToken -ne "ISI_TOKEN_BOT_TELEGRAM_ANDA") {
    $Esc = { param($s) "$s" -replace '&','&amp;' -replace '<','&lt;' -replace '>','&gt;' }

    $IconStatus  = if ($Catatan.Count -eq 0) { "&#9989;" } else { "&#9888;&#65039;" }
    $CleanBrand  = if ($BrandModel -match "System manufacturer|To Be Filled") { "PC Rakitan ($BoardInfo)" } else { $BrandModel }
    $CatatanList = if ($Catatan.Count -eq 0) { "&#10004; Semua indikator prima." } else { ($Catatan | ForEach-Object { "&#9656; " + (& $Esc $_) }) -join "`n" }
    $CleanLine   = if ($CleanNote) { "`n&#129529; <b>Clean:</b> $(& $Esc $CleanNote)" } else { "" }

    $Caption = "$IconStatus <b>LAPORAN AUDIT IT (v$AgentVer) &#8212; $(& $Esc $Divisi)</b>`n" +
               "&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;`n" +
               "&#128100; <b>User:</b> $(& $Esc $NamaUser) (<code>$(& $Esc $Hostname)</code>)`n" +
               "&#127991; <b>Aset:</b> <code>$(& $Esc $KodeAset)</code> | $(& $Esc $CleanBrand)`n" +
               "&#9201; <b>Aktif:</b> Sejak $LastBootStr ($($ActiveSpan.Days)h $($ActiveSpan.Hours)j) | <b>Mati Sblm:</b> $LastOffStr$CleanLine`n`n" +
               "<b>&#128202; SPESIFIKASI &amp; KONDISI SISTEM</b>`n" +
               "&#8226; <b>CPU:</b> $(& $Esc $CpuSummary)`n" +
               "&#8226; <b>GPU:</b> $(& $Esc $GpuSummary)`n" +
               "&#8226; <b>RAM:</b> $(& $Esc $RamShortLine)`n" +
               "&#8226; <b>Storage:</b> [<b>$(& $Esc $StorageTypeTag)</b>] Health <b>$MinDiskHealth%</b> | C: Free $DriveC_Summary`n" +
               "&#8226; <b>Suhu:</b> $(& $Esc $CpuTempText)`n" +
               "&#8226; <b>Baterai:</b> $(& $Esc $BatteryStatus)`n" +
               "&#8226; <b>Lisensi:</b> Win: $(& $Esc $WinLicType) | $(& $Esc $VersiOfficeInfo) [$(& $Esc $OfficeLicType)] | BitLocker: $BitLockerStatus`n" +
               "&#8226; <b>Log 14h:</b> $(& $Esc $LogErrorSummary)`n`n" +
               "<b>&#128203; STATUS: $(& $Esc $StatusKelayakan)</b>`n" +
               "$CatatanList"

    $CapFile = "$OutDir\caption_tmp.txt"
    [System.IO.File]::WriteAllText($CapFile, $Caption, [System.Text.UTF8Encoding]::new($false))

    $Uri = "https://api.telegram.org/bot$BotToken/sendDocument"
    & curl.exe -s -X POST $Uri -F "chat_id=$ChatID" -F "parse_mode=HTML" -F "caption=<$CapFile" -F "document=@$ReportTxtPath" | Out-Null

    if (Test-Path $CapFile) { Remove-Item $CapFile -Force }
}

# --- 8. KIRIM DATA REKAP OTOMATIS KE GOOGLE SHEETS CLOUD ---
$SheetWebhookUrl = "https://script.google.com/macros/s/AKfycbwQeHTsNjnpb7U4P764K8vhNAU_SEpDjfaWJUUcYQU/exec"
if ($SheetWebhookUrl -match "^https://script\.google\.com/") {
    try {
        $JsonPayload = $ReportObject | ConvertTo-Json -Compress
        $Utf8Bytes   = [System.Text.Encoding]::UTF8.GetBytes($JsonPayload)
        Invoke-RestMethod -Uri $SheetWebhookUrl -Method Post -Body $Utf8Bytes -ContentType "application/json; charset=utf-8" -TimeoutSec 20 | Out-Null
    } catch {}
}
