"""Copy only the AIR entry point of the local APK, never extension libraries."""

import hashlib
import os
import shutil
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path, PurePosixPath


ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / 'oracle' / 'raw'
SPEC = ROOT / 'spec'


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def air_entry(archive):
    descriptor = 'assets/META-INF/AIR/application.xml'
    names = archive.namelist()
    if names.count(descriptor) != 1:
        raise ValueError('Descriptor AIR ausente o ambiguo')
    try:
        content = ET.fromstring(archive.read(descriptor)).findtext('{*}initialWindow/{*}content')
    except ET.ParseError as exc:
        raise ValueError(f'Descriptor AIR invalido: {exc}') from exc
    entry = PurePosixPath(content or '')
    if entry.suffix.lower() != '.swf' or entry.is_absolute() or '..' in entry.parts or '\\' in str(entry):
        raise ValueError(f'Entrada SWF no reconocida en el descriptor: {content!r}')
    member = f'assets/{entry}'
    if names.count(member) != 1:
        raise ValueError(f'Entrada ausente o ambigua: {member}')
    return member


def extract(output=RAW):
    apks = list(RAW.glob('*.apk'))
    if len(apks) != 1:
        raise ValueError(f'Se esperaba un APK en {RAW}; encontrados: {len(apks)}')
    with zipfile.ZipFile(apks[0]) as archive:
        member = air_entry(archive)
        output.mkdir(exist_ok=True)
        target = output / 'actor-source.swf'
        with tempfile.NamedTemporaryFile(dir=output, delete=False) as tmp:
            pending = Path(tmp.name)
        try:
            with archive.open(member) as src, pending.open('wb') as dst:
                shutil.copyfileobj(src, dst, 1024 * 1024)
            with pending.open('rb') as stream:
                if stream.read(3) not in (b'FWS', b'CWS', b'ZWS'):
                    raise ValueError(f'Firma SWF no admitida: {member}')
            checksum = digest(pending)
            os.replace(pending, target)
            (output / 'swf-hash.txt').write_text(checksum + '\n', encoding='ascii')
            return target, checksum
        finally:
            pending.unlink(missing_ok=True)


if __name__ == '__main__':
    print(*extract(), sep='\n')
