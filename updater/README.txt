EFT DATA INSTALL OR UPDATE

1. Extract all files from this small download into one folder.
2. Close EFT and the loader, then double-click Install-or-Update-EFT-Data.cmd.
3. Wait for success, then reload the latest EFT script through your loader.

Use the same Windows account as your loader. No administrator access is needed.
An internet connection is needed to check the public GitHub data manifest.

First installation downloads the complete data pack automatically. Later runs
reuse matching assets and download only missing or changed files. The verified
data is rebuilt into one local eft_assets.zip. Working data is replaced only
after the complete new pack has passed verification. No backup is created.

Run the same CMD again whenever you want to check for a data update.

The data folder and your profiles/settings are not deleted. The EFT script is
provided by your loader and is not included here. This updater runs only when
you launch it; it does not add a background service or startup task.

Installed data: %APPDATA%\scripts\data\EFT-Loot\eft_assets.zip
Public data: https://github.com/freddyy1337/eft-data

If a file is locked, close the loader or other program using it and run again.
Use at least the EFT script version required by the downloaded manifest.
