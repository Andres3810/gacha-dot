"""Offline assembler for the authorized lossless 2x bundle. Requires Python 3.12+."""

import argparse
from collections import Counter
from copy import copy
import hashlib
import json
from pathlib import Path
import re
import shutil
import stat
import struct
import tempfile
from zipfile import ZIP_STORED, ZipFile, ZipInfo

from ios_archive import (DATA, ENTRY, FORMAT, HEADER, MIB, ROOT, check_name, checksum,
                         pack_files, require, seal, sha, verify)

HD_COUNTS = {'.webp': 17099, '.mp3': 73, '.ttf': 31, '.json': 205}
HD_BYTES = 797447396
HD_SHA = 'abb69656ed26fb98c596904868dd8326e6e64a50823a97a777e6e95067f0b9e2'
OUTPUT = ROOT / 'dist/ios-release-bundled/gachadot-ios-bundled.ipa'


def hd_files(root):
    require(root.is_dir() and not root.is_symlink() and not root.is_junction(), 'Expected a local HD directory')
    paths = {}
    seen = set()
    for folder, dirs, files in root.walk():
        for name in dirs + files:
            path = folder / name
            require(not path.is_symlink() and not path.is_junction() and re.fullmatch(r'[A-Za-z0-9_-][A-Za-z0-9_.-]*', name),
                    'Link or unsupported HD path')
        for name in files:
            path = folder / name
            rel = path.relative_to(root).as_posix()
            check_name(rel, seen)
            require(path.suffix in HD_COUNTS and path.is_file() and 0 < path.stat().st_size <= 64 * MIB,
                    'Unexpected or empty HD file')
            paths[rel] = path
    counts = Counter(p.suffix for p in paths.values())
    require(counts == HD_COUNTS and 'bundle.json' in paths, 'Unexpected HD inventory')
    manifest = json.loads(paths['bundle.json'].read_bytes())
    require(manifest['scale'] == 2 and manifest['schema_version'] == 1 and manifest['modules'], 'Wrong manifest')
    digest = hashlib.sha256()
    total = trees = indices = 0
    for name, path in sorted(paths.items()):
        data = path.read_bytes()
        total += len(data)
        digest.update(name.encode() + b'\0' + hashlib.sha256(data).digest())
        if path.suffix == '.webp':
            require(data[:4] == b'RIFF' and data[8:16] == b'WEBPVP8L' and data[20:21] == b'/' and
                    int.from_bytes(data[4:8], 'little') == len(data) - 8, 'Expected lossless WebP')
        elif path.suffix == '.json':
            doc = json.loads(data)
            if isinstance(doc, dict) and doc.get('schemaVersion') == 2 and 'timelines' in doc:
                trees += 1
            if isinstance(doc, dict) and isinstance(doc.get('assets'), dict):
                require(doc['scale'] == 2 and doc['swfSha256'] == manifest['source_swf_sha256'], 'Mixed leaf sources')
                indices += 1
        yield 'embedded_data/' + name, data
    require((total, trees, indices) == (HD_BYTES, 188, 4) and digest.hexdigest() == HD_SHA,
            'Bundle differs from the approved lossless revision')
    print('HD inventory:', dict(counts), 'bytes:', total, 'timeline trees:', trees)


def write_pack(path, files):
    # Godot 4.7.2 PCK v4: file-relative offsets, aligned payloads, trailing directory.
    directory = bytearray()
    expected = {}
    with path.open('xb') as f:
        base = FORMAT[-1]
        f.write(bytes(base))
        for name, data in files:
            encoded = name.encode('utf-8')
            encoded += bytes(-len(encoded) % 4)
            directory.extend(struct.pack('<I', len(encoded)) + encoded)
            directory.extend(ENTRY.pack(f.tell() - base, len(data), hashlib.md5(data, usedforsecurity=False).digest(), 0))
            expected[name] = hashlib.sha256(data).digest()
            f.write(data)
            f.write(bytes(-len(data) % 16))
        offset = f.tell()
        f.write(struct.pack('<I', len(expected)))
        f.write(directory)
        f.seek(0)
        f.write(HEADER.pack(*FORMAT, offset))
    with path.open('rb') as f:
        for name, data in pack_files(f):
            require(expected.pop(name, None) == hashlib.sha256(data).digest(), 'Changed pack entry')
        require(not expected, 'Missing pack entries')


def assemble(clean, clean_sha, files, output):
    require(clean.resolve() not in (output.resolve(), output.with_name('SHA256SUMS.txt').resolve()), 'Input/output alias')
    require(sha(clean) == clean_sha.lower(), 'Wrong clean IPA SHA-256')
    before = verify(clean, allow_seals=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    require(shutil.disk_usage(output.parent).free > 2 * HD_BYTES + 400 * MIB, 'Insufficient staging space')
    with tempfile.TemporaryDirectory(dir=output.parent, prefix='ios-') as tmp:
        pack = Path(tmp) / 'embedded_data.pck'
        write_pack(pack, files)
        packed_sha = sha(pack)
        candidate = pack.with_name(output.name)
        with ZipFile(clean) as src, ZipFile(candidate, 'x', allowZip64=False) as dst:
            for item in src.infolist():
                if not seal(item.filename):
                    with src.open(item) as reader, dst.open(copy(item), 'w') as writer:
                        shutil.copyfileobj(reader, writer, MIB)
            info = ZipInfo(DATA, (1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = (stat.S_IFREG | 0o644) << 16
            info.compress_type = ZIP_STORED
            with pack.open('rb') as reader, dst.open(info, 'w') as writer:
                shutil.copyfileobj(reader, writer, MIB)
        require(verify(candidate, sidecar_sha=packed_sha) == before, 'Shell files or permissions changed')
        checksum(candidate)
        candidate.replace(output)
        candidate.with_name('SHA256SUMS.txt').replace(output.with_name('SHA256SUMS.txt'))
    print(output, output.stat().st_size, 'bytes')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--clean', type=Path, required=True, help='Downloaded clean IPA')
    parser.add_argument('--clean-sha', required=True, help='Trusted SHA-256 from the clean build log')
    parser.add_argument('--bundle', type=Path, required=True, help='Local HD root containing bundle.json')
    args = parser.parse_args()
    assemble(args.clean, args.clean_sha, hd_files(args.bundle), OUTPUT)


if __name__ == '__main__':
    main()
