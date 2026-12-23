# EFT data

Public data assets for the loader-supplied EFT script. The game script, user
profiles, saved filters, credentials and helper state are not included here.

## Install or update

1. [Download EFT-Data-Updater.zip](https://github.com/freddyy1337/eft-data/raw/refs/heads/main/EFT-Data-Updater.zip).
2. Extract all its files to one folder.
3. Run **Install-or-Update-EFT-Data.cmd**, then reload EFT through your loader.

Use the updater ZIP above; downloading the entire repository is unnecessary.
A first installation downloads one complete verified data archive.
Later updates check this repository's manifest, reuse matching installed files,
download only missing or changed assets, verify their hashes, and rebuild the
single local `eft_assets.zip` archive required by the script.

Use EFT script v0.4.125 or a compatible newer version through your usual loader.
Your profiles, saved filters and loader-owned script are not replaced.

## Data layout

- `manifest.json` identifies the release and every runtime data file.
- `objects/<sha256>/<name>` contains immutable content-addressed data files.
- `packs/<sha256>.zip` provides the verified full archive for first installation.
- The installed archive has 187 flat entries: 180 USEC views, the icon archive,
  two fonts, two bundled database archives, and the marker/index files.
- The nested icon archive contains 5,230 item icons. It is currently one update
  unit; if it changes, that archive is downloaded again. Other unchanged assets
  are reused from the existing installed pack.

## Publishing data changes

Use the portable publisher to regenerate changed objects, the manifest, and the
canonical pack hash:

```text
python tools/publish-data.py --source path/to/eft_assets.zip --version 0.4.127 --min-script-version 0.4.125
```

It validates the pack marker, index, checksums and safe data-only names. It does
not upload anything or modify installed files. Publish the generated objects,
pack and manifest together in one commit.
Keep old content-addressed objects available for clients finishing an older
manifest download. Do not edit object contents in place.

The repository data is for installation and interoperability. Ownership of the
underlying game assets remains with their respective owners.
