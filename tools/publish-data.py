"""Stage an EFT data release without publishing or modifying installed data.

Example: python tools/publish-data.py --source eft_assets.zip --version 0.4.127
The source must be a valid flat EFT-DATA-PACK/1 archive, not a script/profile.
"""
from pathlib import Path
from io import BytesIO
import argparse,hashlib,json,re,struct,zipfile,zlib

MAX_BYTES=64*1024*1024
NAME=re.compile(r'[A-Za-z0-9_.-]{1,96}\Z')
VERSION=re.compile(r'\d+\.\d+\.\d+\Z')
ALLOWED={'.png','.ttf','.zip'}
METADATA={'eft-data-pack.txt','eft-data-index.json'}
REQUIRED=METADATA|{'eft_icons_cache.zip','tarkov-loot-548ebb2d.zip','tarkov-static-548ebb2d.zip',
                  'ech0-menu-regular.ttf','ech0-menu-bold.ttf'}|{f'usec-idle-{i:03}.png' for i in range(180)}
def allowed_name(name):
    return name in REQUIRED or re.fullmatch(r'usec-idle-\d{3}\.png',name) is not None
sha=lambda data:hashlib.sha256(data).hexdigest()

def canonical_stored_zip(files):
    """ZIP32, sorted ASCII names, STORED entries, DOS 1980-01-01, no metadata."""
    output=BytesIO();central=[];seen=set()
    assert 2<=len(files)<=1024,'Unexpected number of data files'
    assert [name for name,_ in files]==sorted(name for name,_ in files),'File order must be sorted'
    for name,data in files:
        assert NAME.fullmatch(name) and name not in {'.','..'} and name not in seen,'Invalid or repeated filename'
        seen.add(name);encoded=name.encode('ascii');size=len(data);crc=zlib.crc32(data);offset=output.tell()
        assert size<=MAX_BYTES and offset<2**32
        output.write(struct.pack('<IHHHHHIIIHH',0x04034B50,20,0,0,0,33,crc,size,size,len(encoded),0))
        output.write(encoded);output.write(data)
        central.append((encoded,crc,size,offset))
    central_offset=output.tell()
    for encoded,crc,size,offset in central:
        output.write(struct.pack('<IHHHHHHIIIHHHHHII',0x02014B50,20,20,0,0,0,33,crc,size,size,
                                 len(encoded),0,0,0,0,0,offset));output.write(encoded)
    output.write(struct.pack('<IHHHHIIH',0x06054B50,0,0,len(central),len(central),
                             output.tell()-central_offset,central_offset,0))
    result=output.getvalue();assert len(result)<=MAX_BYTES,'Runtime data pack exceeds 64 MiB'
    return result

def reject_executable_archive(data):
    """Check nested data ZIPs; never publish source scripts or executables."""
    with zipfile.ZipFile(BytesIO(data)) as archive:
        assert archive.testzip() is None,'A nested data archive failed CRC validation'
        for item in archive.infolist():
            name=item.filename
            assert not Path(name).is_absolute() and '..' not in Path(name).parts and '\\' not in name
            assert Path(name).suffix.lower() not in {'.as','.exe','.dll','.ps1','.cmd','.bat','.token','.dpapi'}
            if name.lower().endswith('.zip'):reject_executable_archive(archive.read(item))

def read_source(source,expected_sha=None):
    data=Path(source).read_bytes();assert len(data)<=MAX_BYTES,'Source archive exceeds 64 MiB'
    if expected_sha is not None:assert sha(data)==expected_sha,'Source SHA-256 mismatch'
    with zipfile.ZipFile(BytesIO(data)) as archive:
        entries=archive.infolist()
        assert 2<=len(entries)<=1024 and len({entry.filename for entry in entries})==len(entries)
        assert sum(entry.file_size for entry in entries)<=MAX_BYTES
        assert archive.testzip() is None,'Source archive failed CRC validation'
        payloads={}
        for item in entries:
            assert NAME.fullmatch(item.filename) and item.filename not in {'.','..'},'Source must have flat safe names'
            assert allowed_name(item.filename),'Source contains an unsupported data filename'
            payloads[item.filename]=archive.read(item)
    assert REQUIRED<=set(payloads),'Source is missing a required runtime asset'
    assert payloads.get('eft-data-pack.txt')==b'EFT-DATA-PACK/1\n','Missing data-pack marker'
    index=json.loads(payloads['eft-data-index.json'])
    assert isinstance(index,dict) and set(index)==set(payloads)-{'eft-data-index.json','eft-data-pack.txt'}
    for name,row in index.items():
        assert isinstance(row,dict) and type(row.get('bytes')) is int and type(row.get('crc32')) is int
        assert row['bytes']==len(payloads[name]) and row['crc32']==zlib.crc32(payloads[name]),'Data index mismatch'
    reject_executable_archive(data)
    return payloads

def stage(source,repository,version,min_script_version='0.4.125',expected_sha=None):
    """Write new immutable objects and a manifest; keep prior release objects."""
    assert VERSION.fullmatch(version) and VERSION.fullmatch(min_script_version),'Versions must be major.minor.patch'
    repository=Path(repository).resolve();payloads=read_source(source,expected_sha)
    files=[]
    for name in sorted(payloads):
        data=payloads[name];digest=sha(data);relative=f'objects/{digest}/{name}'
        destination=repository/relative;destination.parent.mkdir(parents=True,exist_ok=True)
        if destination.exists():assert destination.read_bytes()==data,'Existing immutable object was modified'
        else:destination.write_bytes(data)
        files.append(dict(name=name,size=len(data),sha256=digest,crc32=zlib.crc32(data),path=relative))
    canonical=canonical_stored_zip([(row['name'],payloads[row['name']]) for row in files])
    digest=sha(canonical);relative=f'packs/{digest}.zip';destination=repository/relative
    destination.parent.mkdir(parents=True,exist_ok=True)
    if destination.exists():assert destination.read_bytes()==canonical,'Existing immutable pack was modified'
    else:destination.write_bytes(canonical)
    manifest=dict(schema=1,version=version,min_script_version=min_script_version,pack_sha256=digest,
                  pack_size=len(canonical),pack_path=relative,files=files)
    manifest_bytes=(json.dumps(manifest,indent=2)+'\n').encode('utf-8')
    temporary=repository/'manifest.json.tmp';temporary.write_bytes(manifest_bytes);temporary.replace(repository/'manifest.json')
    return manifest

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',required=True,type=Path,help='Path to a validated flat eft_assets.zip')
    parser.add_argument('--version',required=True)
    parser.add_argument('--min-script-version',default='0.4.125')
    parser.add_argument('--repository',type=Path,default=Path(__file__).resolve().parents[1])
    parser.add_argument('--expected-sha',help='Optional expected SHA-256 of the input data archive')
    args=parser.parse_args()
    manifest=stage(args.source,args.repository,args.version,args.min_script_version,args.expected_sha)
    print(json.dumps(dict(staged=True,version=manifest['version'],assets=len(manifest['files']),
                          pack_sha256=manifest['pack_sha256'],pack_size=manifest['pack_size'],
                          published=False),indent=2))
