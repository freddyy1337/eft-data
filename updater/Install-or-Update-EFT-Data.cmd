@echo off
setlocal DisableDelayedExpansion
title EFT Data Install or Update
echo EFT DATA INSTALL OR UPDATE
echo Close the loader before updating. Run normally under the same Windows account.
echo The script stays in your loader. Only data assets are installed or updated.
echo.
set "EFT_UPDATER_FILE=%~dp0Update-EFTData.ps1"
set "EFT_UPDATER_POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%EFT_UPDATER_FILE%" (
 echo Extract all updater files into the same folder, then run this again.
 pause
 exit /b 1
)
if not exist "%EFT_UPDATER_POWERSHELL%" (
 echo Windows PowerShell is not available. No data has been changed.
 pause
 exit /b 1
)
"%EFT_UPDATER_POWERSHELL%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; try { $bytes=[IO.File]::ReadAllBytes($env:EFT_UPDATER_FILE); $hash=[Security.Cryptography.SHA256]::Create(); try { $actual=[BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','').ToLowerInvariant() } finally { $hash.Dispose() }; if ($actual -ne 'b185db7031ca8ae885f7cf667248c7331b0c73f72ddb456b5bd5d9d2d8e19f3b') { throw 'The updater files are damaged or incomplete. Download and extract them again.' }; & ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString($bytes))) } catch { [Console]::WriteLine('Updater failed: '+$_.Exception.Message); exit 1 }"
if errorlevel 1 (
 echo.
 pause
 exit /b 1
)
echo.
pause
exit /b 0
