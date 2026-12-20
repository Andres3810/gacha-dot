"""Shared, fail-closed checks for the unsigned Godot 4.7.2 device archive."""

import hashlib
import io
from pathlib import Path
import plistlib
import re
import stat
import struct
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
APP = 'Payload/GachaDot.app/'
EXE = APP + 'GachaDot'
MAIN = EXE + '.pck'
DATA = APP + 'embedded_data.pck'
PUBLIC = {'data/news.json', 'data/arcade_stage.json', 'data/combat_stage.json'}
MIN_IOS = '15.0'
HEADER = struct.Struct('<4s5I2Q')
ENTRY = struct.Struct('<QQ16sI')
FORMAT = (b'GDPC', 4, 4, 7, 2, 2, 112)
MIB = 1024 * 1024
CREDENTIAL = re.compile(rb'-----BEGIN ((?:[A-Z0-9]+ )*)PRIVATE KEY-----|github_pat_\w{30,}|gh[pousr]_\w{30,}')
SEGMENT_64 = struct.Struct('<II16s4Q4I')
SECTION_64 = struct.Struct('<16s16s2Q8I')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def checksum(path):
    line = f'{sha(path)}  {path.name}\n'
    path.with_name('SHA256SUMS.txt').write_bytes(line.encode('ascii'))
    print(line.strip())


def check_name(name, seen):
    require(name.isascii() and all(part not in ('', '.', '..') and not part.endswith((' ', '.'))
                                  for part in name.split('/')) and re.fullmatch(r'[\w./@+~ -]+', name),
            'Unsafe member name')
    require(name.lower() not in seen, 'Duplicate or aliased member')
    seen.add(name.lower())


def pack_files(f):
    length = f.seek(0, 2)
    f.seek(0)
    *header, directory = HEADER.unpack(f.read(HEADER.size))
    require(tuple(header) == FORMAT and 112 <= directory <= length - 4, 'Unexpected Godot pack format')
    f.seek(directory)
    count, = struct.unpack('<I', f.read(4))
    require(0 < count <= 20000, 'Invalid PCK entry count')
    seen, entries = set(), []
    for _ in range(count):
        n, = struct.unpack('<I', f.read(4))
        require(0 < n <= 1024 and n % 4 == 0, 'Invalid PCK path length')
        name = f.read(n).rstrip(b'\0').decode('ascii')
        check_name(name, seen)
        offset, size, digest, flags = ENTRY.unpack(f.read(ENTRY.size))
        start = header[-1] + offset
        require(flags == 0 and start + size <= directory and size <= 64 * MIB, 'Unsafe PCK entry')
        entries.append((start, size, name, digest))
    require(f.tell() == length, 'Unexpected PCK trailer')
    end = header[-1]
    for start, size, name, digest in sorted(entries):
        require(start >= end, 'Overlapping PCK entries')
        f.seek(start)
        data = f.read(size)
        require(len(data) == size and hashlib.md5(data, usedforsecurity=False).digest() == digest,
                'PCK entry checksum mismatch')
        end = start + size
        yield name, data


def check_main(raw):
    files = dict(pack_files(io.BytesIO(raw)))
    descriptor = 'native/chara.gdextension'
    fixed = {'project.binary', '.godot/extension_list.cfg', '.godot/global_script_class_cache.cfg',
             '.godot/uid_cache.bin', descriptor} | PUBLIC
    for name in files:
        require(not {'embedded_data', 'tests', 'addons', 'oracle', 'dist'}.intersection(name.lower().split('/'))
                and (name in fixed or name.endswith(('.gdc', '.gd.remap', '.tscn.remap', '.scn', '.gdshader'))),
                'Unexpected non-public main PCK member')
    require({'project.binary', descriptor, '.godot/extension_list.cfg', 'title/title.tscn.remap', 'common/bundle.gdc',
             'common/ios_policy.gdc'} | PUBLIC <= files.keys(), 'Missing project, runtime, extension or public JSON')
    require(b'gachadot_ios_sidecar_v1' in files['project.binary'], 'Shell does not support this data pack')
    require(files['.godot/extension_list.cfg'].strip() == b'res://native/chara.gdextension'
            and b'ios.release.arm64 = "res://native/ios/Chara.xcframework"' in files[descriptor]
            and b'entry_symbol = "gdext_rust_init"' in files[descriptor], 'Wrong iOS extension')
    for name in PUBLIC:
        local = (ROOT / 'viewer' / name).read_bytes()
        require(files[name].replace(b'\r\n', b'\n') == local.replace(b'\r\n', b'\n'), 'Public JSON mismatch')
    return len(files)


def check_plist(raw):
    info = plistlib.loads(raw)
    expected = {'CFBundleIdentifier': 'com.gachadot.app', 'CFBundleExecutable': 'GachaDot',
                'CFBundleDisplayName': 'Gacha Dot', 'CFBundlePackageType': 'APPL',
                'CFBundleShortVersionString': '1.0', 'CFBundleVersion': '1',
                'MinimumOSVersion': MIN_IOS, 'UIDeviceFamily': [1, 2]}
    for key, value in expected.items():
        require(info.get(key) == value, 'Wrong ' + key)
    for key in ('UIFileSharingEnabled', 'LSSupportsOpeningDocumentsInPlace', 'UIRequiresFullScreen'):
        require(info.get(key) is True, 'Missing ' + key)
    for suffix in ('', '~ipad'):
        require(sorted(info.get('UISupportedInterfaceOrientations' + suffix, [])) ==
                ['UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight'], 'Not landscape only')
    require(set(info.get('UIRequiredDeviceCapabilities', [])) <= {'arm64', 'opengles-3'}, 'Restricted hardware')
    require(info.get('CFBundleSupportedPlatforms') == ['iPhoneOS'], 'Not a device app')


def packed_version(version):
    # LC_BUILD_VERSION encodes major, minor and patch in 16.8.8 bits.
    major, minor, patch = map(int, (version + '.0').split('.')[:3])
    return major << 16 | minor << 8 | patch


def check_macho(raw):
    require(len(raw) >= 32, 'Truncated Mach-O header')
    magic, cpu, subtype, kind, count, size = struct.unpack_from('<6I', raw)
    require((magic, cpu, subtype & 0xffffff, kind) == (0xfeedfacf, 0x100000c, 0, 2), 'Expected thin arm64 executable')
    pos, device = 32, False
    cstrings = []
    require(0 < count <= 4096 and pos + size <= len(raw), 'Invalid Mach-O commands')
    for _ in range(count):
        require(pos + 8 <= 32 + size, 'Truncated load command')
        cmd, n = struct.unpack_from('<II', raw, pos)
        require(n >= 8 and n % 8 == 0 and pos + n <= 32 + size, 'Invalid load command')
        require(cmd != 0x1d, 'Signed Mach-O: remove the signature on macOS first')
        if cmd == 0x32:  # LC_BUILD_VERSION: iOS device, not simulator or Catalyst.
            require(n >= 24 and struct.unpack_from('<II', raw, pos + 8) == (2, packed_version(MIN_IOS)),
                    'Wrong platform or minimum OS')
            device = True
        if cmd == 0x19:  # LC_SEGMENT_64 followed by nsects section_64 records.
            require(n >= SEGMENT_64.size, 'Truncated segment')
            _, _, segment, _, _, base, span, _, _, sections, _ = SEGMENT_64.unpack_from(raw, pos)
            require(n == SEGMENT_64.size + sections * SECTION_64.size, 'Invalid segment')
            if segment.rstrip(b'\0') == b'__TEXT':
                for section in range(pos + SEGMENT_64.size, pos + n, SECTION_64.size):
                    name, owner, _, length, offset, *_ = SECTION_64.unpack_from(raw, section)
                    if owner == segment and name.rstrip(b'\0') == b'__cstring':
                        require(max(32 + size, base) <= offset <= offset + length <= base + span <= len(raw),
                                'Invalid C string section')
                        cstrings.append((offset, offset + length))
        pos += n
    require(device and pos == 32 + size, 'Missing device build version')
    return cstrings


def check_credentials(name, raw, cstrings=()):
    require(not CREDENTIAL.search(name.encode('utf-8')), 'Credential marker in member name')
    for match in CREDENTIAL.finditer(raw):
        label = match[1]
        # Godot 4.7.2 bundles mbedTLS pkparse (NUL) and pkwrite (LF + NUL).
        # Only these complete delimiter literals are harmless, never a PEM body.
        if name == EXE and label in (b'', b'RSA ', b'EC ', b'ENCRYPTED '):
            endings = (b'\0',) if label == b'ENCRYPTED ' else (b'\0', b'\n\0')
            start = match.start()
            if any((start == lo or (lo < start and raw[start - 1] == 0))
                   and raw.startswith(endings, match.end(), hi) for lo, hi in cstrings):
                continue
        kind = 'PEM private key' if label is not None else 'GitHub token'
        raise ValueError(f'Credential marker in {name}: {kind} at byte {match.start()}')


def seal(name):
    parts = name.lower().rstrip('/').split('/')
    return '_codesignature' in parts or parts[-1] in ('embedded.mobileprovision', 'coderesources')


def verify(ipa, *, sidecar_sha=None, allow_seals=False):
    # Reading every member to EOF validates its CRC as well as the independent hashes.
    members, seen = {}, set()
    with ZipFile(ipa) as z:
        require(len(z.infolist()) <= 256 and not z.comment, 'Unexpected IPA inventory')
        require(sum(i.file_size for i in z.infolist() if i.filename != DATA) <= 320 * MIB, 'Oversized shell')
        for info in z.infolist():
            name = info.filename
            check_name(name.removesuffix('/'), seen)
            mode = info.external_attr >> 16
            require(name == info.orig_filename and (name == 'Payload/' or name.startswith(APP))
                    and not info.flag_bits & 1 and info.compress_type in (ZIP_STORED, ZIP_DEFLATED)
                    and stat.S_IFMT(mode) in (0, stat.S_IFDIR if info.is_dir() else stat.S_IFREG), 'Unsafe ZIP member')
            if seal(name):
                require(allow_seals, 'Residual signing material')
                z.read(info)
                continue
            if not info.is_dir() and name != EXE:
                require(not mode & 0o111, 'Unexpected executable resource')
            if name == DATA:
                require(sidecar_sha and info.compress_type == ZIP_STORED and info.file_size < 2**31, 'Unexpected sidecar')
                with z.open(info) as stream:
                    require(hashlib.file_digest(stream, 'sha256').hexdigest() == sidecar_sha, 'Changed data pack')
                continue
            if name == MAIN:
                require(info.file_size <= 32 * MIB, 'Oversized main PCK')
            raw = z.read(info)
            rel = name[len(APP):]
            check_credentials(name, raw, check_macho(raw) if name == EXE else ())
            if info.is_dir():
                require(not raw and (not rel or rel.endswith(('.storyboardc/', '.lproj/'))), 'Unexpected directory')
            elif name == EXE:
                require(info.create_system == 3 and mode & 0o111, 'Missing Unix execute permission')
            elif name == MAIN:
                print('Clean PCK entries:', check_main(raw))
            elif rel == 'Info.plist':
                check_plist(raw)
            else:
                require(rel in ('Assets.car', 'PrivacyInfo.xcprivacy', 'PkgInfo') or
                        re.fullmatch(r'AppIcon[\w@~-]*\.png|[\w -]+\.storyboardc/[\w -]+\.(plist|nib)|[\w-]+\.lproj/InfoPlist\.strings', rel),
                        'Unexpected app resource: ' + rel)
            members[name] = (hashlib.sha256(raw).hexdigest(), info.external_attr, info.compress_type)
    require({APP + 'Info.plist', EXE, MAIN} <= members.keys() and (DATA.lower() in seen) == bool(sidecar_sha),
            'Incomplete app or missing data pack')
    print('IPA members:', len(seen), 'arm64 iOS', MIN_IOS, 'unsigned; main PCK:', members[MAIN][0], 'Mach-O:', members[EXE][0])
    return members
