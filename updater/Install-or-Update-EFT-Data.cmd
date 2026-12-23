@echo off
setlocal DisableDelayedExpansion
title EFT Data Install or Update
echo EFT DATA INSTALL OR UPDATE
echo Close EFT and the loader before updating. Use your normal Windows account.
echo This checks your installed data against GitHub and repairs missing or changed files.
echo Your script continues to come through the loader. No administrator access is needed.
echo Run this same file again whenever you want to check for updates.
echo.
set "EFT_UPDATER_SELF=%~f0"
set "EFT_UPDATER_POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%EFT_UPDATER_POWERSHELL%" (
 echo Windows PowerShell is not available. No data has been changed.
 pause
 exit /b 1
)
"%EFT_UPDATER_POWERSHELL%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; try { $text=[Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($env:EFT_UPDATER_SELF)); $marker=([string][char]13)+[char]10+'# EFT_UPDATER_PAYLOAD_BEGIN'+[char]13+[char]10; $offset=$text.IndexOf($marker,[StringComparison]::Ordinal); if ($offset -lt 0) { throw 'The installer is incomplete. Download it again.' }; $bytes=[Text.Encoding]::UTF8.GetBytes($text.Substring($offset+$marker.Length)); $hash=[Security.Cryptography.SHA256]::Create(); try { $actual=[BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','').ToLowerInvariant() } finally { $hash.Dispose() }; if ($actual -ne 'b185db7031ca8ae885f7cf667248c7331b0c73f72ddb456b5bd5d9d2d8e19f3b') { throw 'The installer is damaged or incomplete. Download it again.' }; & ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString($bytes))) } catch { [Console]::WriteLine('Updater failed: '+$_.Exception.Message); exit 1 }"
if errorlevel 1 (
 echo.
 pause
 exit /b 1
)
echo.
pause
exit /b 0

# EFT_UPDATER_PAYLOAD_BEGIN
$ErrorActionPreference='Stop'
$ManifestUri='https://raw.githubusercontent.com/freddyy1337/eft-data/main/manifest.json'
$BaseUri='https://raw.githubusercontent.com/freddyy1337/eft-data/main/'
$AppData=[Environment]::GetFolderPath('ApplicationData')
$MaxBytes=67108864
$Temporary=$null

function Hash-Bytes([byte[]]$Bytes) {
 $Hasher=[Security.Cryptography.SHA256]::Create()
 try { return [BitConverter]::ToString($Hasher.ComputeHash($Bytes)).Replace('-','').ToLowerInvariant() }
 finally { $Hasher.Dispose() }
}
function Hash-File([string]$Path) {
 $InputStream=[IO.File]::OpenRead($Path); $Hasher=[Security.Cryptography.SHA256]::Create()
 try { return [BitConverter]::ToString($Hasher.ComputeHash($InputStream)).Replace('-','').ToLowerInvariant() }
 finally { $InputStream.Dispose(); $Hasher.Dispose() }
}
function No-Links-Up([string]$Path) {
 $Walk=[IO.Path]::GetFullPath($Path)
 while($Walk) {
  try { $Attributes=[IO.File]::GetAttributes($Walk) }
  catch [IO.FileNotFoundException] { $Attributes=0 }
  catch [IO.DirectoryNotFoundException] { $Attributes=0 }
  if(($Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'A linked data path cannot be updated safely. Use the normal AppData data folder.' }
  $Parent=[IO.Path]::GetDirectoryName($Walk)
  if(!$Parent -or $Parent -eq $Walk) { break }; $Walk=$Parent
 }
}
function Read-Limited([IO.Stream]$Stream,[long]$Limit,[long]$Exact=-1) {
 $Memory=[IO.MemoryStream]::new(); $Buffer=[byte[]]::new(65536)
 try {
  while(($Read=$Stream.Read($Buffer,0,$Buffer.Length)) -gt 0) {
   if($Memory.Length+$Read -gt $Limit) { throw 'A downloaded or cached file exceeds its allowed size.' }
   $Memory.Write($Buffer,0,$Read)
  }
  if($Exact -ge 0 -and $Memory.Length -ne $Exact) { throw 'A downloaded or cached file has an unexpected size.' }
  return ,$Memory.ToArray()
 } finally { $Memory.Dispose() }
}
function Download([string]$Uri,[long]$Limit,[long]$Exact=-1) {
 $Request=[Net.HttpWebRequest]::Create($Uri)
 $Request.Method='GET'; $Request.UserAgent='EFT-Data-Updater/1.0'; $Request.Timeout=30000; $Request.ReadWriteTimeout=30000
 $Response=$null; $Body=$null
 try {
  $Response=$Request.GetResponse()
  if($Response.ContentLength -gt $Limit) { throw 'The server returned a file larger than expected.' }
  $Body=$Response.GetResponseStream(); return ,(Read-Limited $Body $Limit $Exact)
 } finally { if($null -ne $Body) { $Body.Dispose() }; if($null -ne $Response) { $Response.Dispose() } }
}
function Download-Verified([string]$Relative,[long]$Size,[string]$Expected) {
 for($Attempt=0;$Attempt -lt 3;$Attempt++) {
  try {
   $Bytes=Download ($BaseUri+$Relative) $Size $Size
   if((Hash-Bytes $Bytes) -ne $Expected) { throw 'A downloaded file failed verification.' }
   return ,$Bytes
  } catch { if($Attempt -eq 2) { throw }; [Threading.Thread]::Sleep(500*($Attempt+1)) }
 }
}
function Integer([object]$Value,[long]$Minimum,[long]$Maximum) {
 if(!($Value -is [int] -or $Value -is [long] -or $Value -is [decimal] -or $Value -is [double])) { throw 'The update manifest has a non-numeric size or checksum.' }
 $Number=[decimal]$Value
 if($Number -lt $Minimum -or $Number -gt $Maximum -or [decimal]::Truncate($Number) -ne $Number) { throw 'The update manifest has an invalid size or checksum.' }
 return [long]$Number
}
function Write-StoredZip([string]$Path,[object[]]$Files,[Collections.Generic.Dictionary[string,byte[]]]$Payloads) {
 $Stream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 $Writer=[IO.BinaryWriter]::new($Stream,[Text.Encoding]::ASCII)
 $Offsets=[Collections.Generic.List[long]]::new()
 try {
  foreach($File in $Files) {
   [void]$Offsets.Add($Stream.Position); $Name=[Text.Encoding]::ASCII.GetBytes([string]$File.name); $Data=$Payloads[[string]$File.name]
   $Writer.Write([uint32]0x04034b50); $Writer.Write([uint16]20); $Writer.Write([uint16]0); $Writer.Write([uint16]0)
   $Writer.Write([uint16]0); $Writer.Write([uint16]33); $Writer.Write([uint32]$File.crc32)
   $Writer.Write([uint32]$Data.Length); $Writer.Write([uint32]$Data.Length); $Writer.Write([uint16]$Name.Length); $Writer.Write([uint16]0)
   $Writer.Write($Name); $Writer.Write($Data)
  }
  $Central=$Stream.Position
  for($Index=0;$Index -lt $Files.Length;$Index++) {
   $File=$Files[$Index]; $Name=[Text.Encoding]::ASCII.GetBytes([string]$File.name); $Data=$Payloads[[string]$File.name]
   $Writer.Write([uint32]0x02014b50); $Writer.Write([uint16]20); $Writer.Write([uint16]20)
   $Writer.Write([uint16]0); $Writer.Write([uint16]0); $Writer.Write([uint16]0); $Writer.Write([uint16]33)
   $Writer.Write([uint32]$File.crc32); $Writer.Write([uint32]$Data.Length); $Writer.Write([uint32]$Data.Length)
   $Writer.Write([uint16]$Name.Length); $Writer.Write([uint16]0); $Writer.Write([uint16]0); $Writer.Write([uint16]0)
   $Writer.Write([uint16]0); $Writer.Write([uint32]0); $Writer.Write([uint32]$Offsets[$Index]); $Writer.Write($Name)
  }
  $CentralSize=$Stream.Position-$Central
  $Writer.Write([uint32]0x06054b50); $Writer.Write([uint16]0); $Writer.Write([uint16]0)
  $Writer.Write([uint16]$Files.Length); $Writer.Write([uint16]$Files.Length)
  $Writer.Write([uint32]$CentralSize); $Writer.Write([uint32]$Central); $Writer.Write([uint16]0); $Writer.Flush()
 } finally { $Writer.Dispose(); $Stream.Dispose() }
}

try {
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 [void][Reflection.Assembly]::LoadWithPartialName('System.Web.Extensions')
 [void][Reflection.Assembly]::LoadWithPartialName('System.IO.Compression')
 [Console]::WriteLine('Checking the latest EFT data manifest...')
 $ManifestBytes=Download $ManifestUri 1048576
 $Parser=[Web.Script.Serialization.JavaScriptSerializer]::new(); $Parser.MaxJsonLength=1048576; $Parser.RecursionLimit=16
 $Manifest=$Parser.DeserializeObject([Text.Encoding]::UTF8.GetString($ManifestBytes))
 if($null -eq $Manifest -or (Integer $Manifest.schema 1 1) -ne 1) { throw 'Unsupported EFT data manifest.' }
 $PackHash=[string]$Manifest.pack_sha256; $PackSize=Integer $Manifest.pack_size 64 $MaxBytes
 if($PackHash -cnotmatch '^[0-9a-f]{64}$' -or [string]$Manifest.version -notmatch '^\d+\.\d+\.\d+$' -or [string]$Manifest.min_script_version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid EFT data release metadata.' }
 if($Manifest.ContainsKey('pack_path') -and [string]$Manifest.pack_path -cne ('packs/'+$PackHash+'.zip')) { throw 'The initial data archive address is invalid.' }
 $Files=@($Manifest.files)
 if($Files.Length -lt 7 -or $Files.Length -gt 1024) { throw 'Unexpected number of EFT data files.' }
 $Names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase); $Previous=''; $Total=[long]0
 $Required=@('eft-data-pack.txt','eft-data-index.json','eft_icons_cache.zip','tarkov-loot-548ebb2d.zip','tarkov-static-548ebb2d.zip','ech0-menu-regular.ttf','ech0-menu-bold.ttf')
 foreach($File in $Files) {
  $Name=[string]$File.name; $Hash=[string]$File.sha256
  if($Name -cnotmatch '^[a-zA-Z0-9_.-]{1,96}$' -or !($Required -ccontains $Name) -and $Name -cnotmatch '^usec-idle-[0-9]{3}\.png$') { throw 'The manifest contains an unexpected data filename.' }
  if(!$Names.Add($Name) -or ($Previous -and [StringComparer]::Ordinal.Compare($Previous,$Name) -ge 0)) { throw 'The manifest contains duplicate or unsorted filenames.' }
  $Previous=$Name; $File.size=Integer $File.size 1 $MaxBytes; $File.crc32=Integer $File.crc32 0 4294967295
  if($Hash -cnotmatch '^[0-9a-f]{64}$' -or [string]$File.path -cne ('objects/'+$Hash+'/'+$Name)) { throw 'The manifest contains an invalid asset address.' }
  $Total+=$File.size; if($Total -gt $MaxBytes) { throw 'The EFT data release is too large.' }
 }
 foreach($Name in $Required) { if(!$Names.Contains($Name)) { throw 'A required EFT data file is missing from the manifest.' } }
 for($Frame=0;$Frame -lt 180;$Frame++) { if(!$Names.Contains(('usec-idle-{0:D3}.png' -f $Frame))) { throw 'An EFT preview angle is missing from the manifest.' } }
 $AppRoot=[IO.Path]::GetFullPath($AppData); $Folder=[IO.Path]::GetFullPath([IO.Path]::Combine($AppRoot,'scripts\data\EFT-Loot'))
 $Destination=[IO.Path]::Combine($Folder,'eft_assets.zip'); No-Links-Up $Destination
 if([IO.Directory]::Exists($Destination)) { throw 'An eft_assets.zip folder blocks installation. Keep the data archive zipped.' }
 if([IO.File]::Exists($Destination) -and (Hash-File $Destination) -eq $PackHash) {
  [Console]::WriteLine('EFT data is already up to date. No files downloaded.'); exit 0
 }
 [void][IO.Directory]::CreateDirectory($Folder); No-Links-Up $Destination
 $Temporary=[IO.Path]::Combine($Folder,('eft-assets-update-'+[Guid]::NewGuid().ToString('N')+'.tmp'))
 $Downloaded=0; $Reused=0
 $ReadableZip=$false
 if([IO.File]::Exists($Destination)) {
  $ProbeStream=$null; $ProbeZip=$null
  try { $ProbeStream=[IO.File]::OpenRead($Destination); $ProbeZip=[IO.Compression.ZipArchive]::new($ProbeStream,[IO.Compression.ZipArchiveMode]::Read,$false); $ReadableZip=$ProbeZip.Entries.Count -gt 0 }
  catch { $ReadableZip=$false }
  finally { if($null -ne $ProbeZip) { $ProbeZip.Dispose() }; if($null -ne $ProbeStream) { $ProbeStream.Dispose() } }
 }
 if(!$ReadableZip -and $Manifest.ContainsKey('pack_path')) {
  [Console]::WriteLine('Installing the complete EFT data pack...')
  $FullPack=Download-Verified ([string]$Manifest.pack_path) $PackSize $PackHash
  [IO.File]::WriteAllBytes($Temporary,$FullPack); $Downloaded=1
 } else {
  $Payloads=[Collections.Generic.Dictionary[string,byte[]]]::new([StringComparer]::Ordinal)
  $ExistingStream=$null; $ExistingZip=$null
  try {
   if([IO.File]::Exists($Destination)) {
    try { $ExistingStream=[IO.File]::OpenRead($Destination); $ExistingZip=[IO.Compression.ZipArchive]::new($ExistingStream,[IO.Compression.ZipArchiveMode]::Read,$false) }
    catch { if($null -ne $ExistingStream) { $ExistingStream.Dispose(); $ExistingStream=$null }; $ExistingZip=$null }
   }
   foreach($File in $Files) {
    $Name=[string]$File.name; $Bytes=$null
    if($null -ne $ExistingZip) {
     try {
      $Entry=$ExistingZip.GetEntry($Name)
      if($null -ne $Entry -and $Entry.Length -eq $File.size) {
       $EntryStream=$Entry.Open()
       try { $Candidate=Read-Limited $EntryStream $File.size $File.size } finally { $EntryStream.Dispose() }
       if((Hash-Bytes $Candidate) -eq [string]$File.sha256) { $Bytes=$Candidate; $Reused++ }
      }
     } catch { $Bytes=$null }
    }
    if($null -eq $Bytes) {
     [Console]::WriteLine('Downloading changed asset: '+$Name)
     $Bytes=Download-Verified ([string]$File.path) $File.size ([string]$File.sha256); $Downloaded++
    }
    $Payloads.Add($Name,$Bytes)
   }
  } finally { if($null -ne $ExistingZip) { $ExistingZip.Dispose() }; if($null -ne $ExistingStream) { $ExistingStream.Dispose() } }
  Write-StoredZip $Temporary $Files $Payloads
 }
 if((Hash-File $Temporary) -ne $PackHash -or ([IO.FileInfo]::new($Temporary)).Length -ne $PackSize) { throw 'The rebuilt data pack failed verification. The previous pack has been kept.' }
 No-Links-Up $Destination; No-Links-Up $Temporary
 if([IO.File]::Exists($Destination)) { [IO.File]::Replace($Temporary,$Destination,[System.Management.Automation.Language.NullString]::Value) }
 else { [IO.File]::Move($Temporary,$Destination) }
 $Temporary=$null
 if((Hash-File $Destination) -ne $PackHash) { throw 'Installed pack verification failed.' }
 [Console]::WriteLine(('EFT data {0} installed and verified. Downloaded {1}; reused {2} assets.' -f $Manifest.version,$Downloaded,$Reused))
 [Console]::WriteLine('Reload EFT script '+$Manifest.min_script_version+' or newer through your usual loader.'); exit 0
} catch {
 [Console]::WriteLine('Update failed: '+$_.Exception.Message)
 [Console]::WriteLine('Your previous data pack was kept if installation did not complete. Close any app using it and retry.'); exit 1
} finally {
 if($null -ne $Temporary -and [IO.File]::Exists($Temporary)) {
  try { No-Links-Up $Temporary; [IO.File]::Delete($Temporary) } catch { [Console]::WriteLine('A temporary update file could not be removed.') }
 }
}
