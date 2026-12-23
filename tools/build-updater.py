"""Build the standalone CMD installer and its one-file download ZIP.

Run from a repository containing updater/Update-EFTData.ps1. This tool only
builds local files; it never contacts GitHub or changes installed EFT data.
"""
from pathlib import Path
import argparse
import hashlib
import json
import zipfile


MARKER = '\r\n# EFT_UPDATER_PAYLOAD_BEGIN\r\n'
NAME = 'Install-or-Update-EFT-Data.cmd'


def build(repository):
    repository = Path(repository).resolve()
    updater = repository / 'updater'
    source = (updater / 'Update-EFTData.ps1').read_bytes()
    # Preserve source bytes exactly: the wrapper verifies this digest before use.
    source.decode('utf-8')
    digest = hashlib.sha256(source).hexdigest()
    command = (
        "$ErrorActionPreference='Stop'; try { "
        "$text=[Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($env:EFT_UPDATER_SELF)); "
        "$marker=([string][char]13)+[char]10+'# EFT_UPDATER_PAYLOAD_BEGIN'+[char]13+[char]10; "
        "$offset=$text.IndexOf($marker,[StringComparison]::Ordinal); "
        "if ($offset -lt 0) { throw 'The installer is incomplete. Download it again.' }; "
        "$bytes=[Text.Encoding]::UTF8.GetBytes($text.Substring($offset+$marker.Length)); "
        "$hash=[Security.Cryptography.SHA256]::Create(); "
        "try { $actual=[BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','').ToLowerInvariant() } "
        "finally { $hash.Dispose() }; "
        "if ($actual -ne '" + digest + "') { throw 'The installer is damaged or incomplete. Download it again.' }; "
        "& ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString($bytes))) "
        "} catch { [Console]::WriteLine('Updater failed: '+$_.Exception.Message); exit 1 }"
    )
    header = '''@echo off
setlocal DisableDelayedExpansion
title EFT Data Install or Update
echo EFT DATA INSTALL OR UPDATE
echo Close EFT and the loader before updating. Use your normal Windows account.
echo This checks your installed data against GitHub and repairs missing or changed files.
echo Your script continues to come through the loader. No administrator access is needed.
echo Run this same file again whenever you want to check for updates.
echo.
set "EFT_UPDATER_SELF=%~f0"
set "EFT_UPDATER_POWERSHELL=%SystemRoot%\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
if not exist "%EFT_UPDATER_POWERSHELL%" (
 echo Windows PowerShell is not available. No data has been changed.
 pause
 exit /b 1
)
"%EFT_UPDATER_POWERSHELL%" -NoLogo -NoProfile -NonInteractive -Command "COMMAND"
if errorlevel 1 (
 echo.
 pause
 exit /b 1
)
echo.
pause
exit /b 0
'''.replace('-Command "COMMAND"', '-Command "' + command + '"')
    content = header.replace('\n', '\r\n').encode('ascii') + MARKER.encode('ascii') + source
    assert content.count(MARKER.encode('ascii')) == 1
    assert content.split(MARKER.encode('ascii'), 1)[1] == source
    (repository / NAME).write_bytes(content)
    (updater / NAME).write_bytes(content)
    readme = '''EFT DATA INSTALL OR UPDATE

1. Download the installer CMD, or extract it from EFT-Data-Updater.zip.
2. Close EFT and the loader, then double-click Install-or-Update-EFT-Data.cmd.
3. Wait for success, then reload the latest EFT script through your loader.

The CMD is self-contained. Keep this one file and run it again to check for
updates. It compares installed data with the public GitHub manifest, reuses
matching assets and downloads only missing or changed assets. A first install
downloads the complete data pack. It verifies the replacement before installing
it. No backup is created, and your profiles/settings are not deleted.

Use the same Windows account as your loader. No administrator access is needed.
An internet connection is needed. The script is supplied through your loader.
The updater runs only when you launch it and adds no service or startup task.

Installed data: %APPDATA%\\scripts\\data\\EFT-Loot\\eft_assets.zip
Public data: https://github.com/freddyy1337/eft-data

If a file is locked, close the loader or other program using it and run again.
Use at least the EFT script version required by the downloaded manifest.
'''
    (updater / 'README.txt').write_text(readme, encoding='ascii', newline='\r\n')
    target = repository / 'EFT-Data-Updater.zip'
    with zipfile.ZipFile(target, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        entry = zipfile.ZipInfo(NAME, date_time=(1980, 1, 1, 0, 0, 0))
        entry.create_system = 0
        entry.external_attr = 32
        entry.compress_type = zipfile.ZIP_DEFLATED
        archive.writestr(entry, content, compresslevel=9)
    with zipfile.ZipFile(target) as archive:
        assert archive.testzip() is None and archive.namelist() == [NAME]
        assert archive.read(NAME) == content
    return dict(bytes=target.stat().st_size, sha256=hashlib.sha256(target.read_bytes()).hexdigest(),
                updater_sha256=digest, standalone_bytes=len(content),
                standalone_sha256=hashlib.sha256(content).hexdigest(), contents=[NAME],
                self_contained=True, no_as_script_or_assets_bundled=True,
                under_20mb=target.stat().st_size < 20_000_000)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repository', type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--report', type=Path, help='Optional local build-receipt JSON path')
    arguments = parser.parse_args()
    report = build(arguments.repository)
    if arguments.report:
        arguments.report.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))
