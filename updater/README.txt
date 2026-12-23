EFT DATA INSTALL OR UPDATE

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

Installed data: %APPDATA%\scripts\data\EFT-Loot\eft_assets.zip
Public data: https://github.com/freddyy1337/eft-data

If a file is locked, close the loader or other program using it and run again.
Use at least the EFT script version required by the downloaded manifest.
