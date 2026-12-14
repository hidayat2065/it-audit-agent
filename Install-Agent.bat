@echo off
title Setup Silent Audit Agent v6.3
mkdir "C:\ProgramData\IT_Audit_Agent" >nul 2>&1
attrib -h -s "C:\ProgramData\IT_Audit_Agent" >nul 2>&1
xcopy "%~dp0*" "C:\ProgramData\IT_Audit_Agent\" /E /Y /I >nul

del /f /q "C:\ProgramData\IT_Audit_Agent\last_update.txt" >nul 2>&1
rmdir /s /q "C:\ProgramData\IT_Audit_Agent\Logs" >nul 2>&1

schtasks /create /tn "Microsoft\Windows\Maintenance\SysHealthAudit" /tr "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\ProgramData\IT_Audit_Agent\Audit-Silent.ps1" /sc daily /st 10:00 /ru SYSTEM /rl HIGHEST /f >nul
schtasks /create /tn "Microsoft\Windows\Maintenance\SysHealthSync" /tr "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\ProgramData\IT_Audit_Agent\Bot-Listener.ps1" /sc minute /mo 1 /ru SYSTEM /rl HIGHEST /f >nul

powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\ProgramData\IT_Audit_Agent\Updater-Silent.ps1
schtasks /run /tn "Microsoft\Windows\Maintenance\SysHealthAudit" >nul

echo Setup selesai! Agent v6.3 terpasang (Polling 1 Menit + Slot Antrean 20 PC).
timeout /t 3 >nul
