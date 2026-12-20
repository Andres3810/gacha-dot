"""Static sound export and on-disk validation. No player or ActionScript VM."""

import io
import subprocess
import wave
from pathlib import Path

from apk import digest
from catalog import tsv
from timelines import nashorn, read_json, schema_check, write_json


def check_mp3(data, row):
    # FFDec emits MPEG frames, sometimes followed by an original ID3v1 tag.
    end = len(data) - 128 if data[-128:-125] == b'TAG' else len(data)
    pos = samples = 0
    while pos < end:
        h = int.from_bytes(data[pos:pos + 4], 'big')
        version, layer, bitrate, rate = h >> 19 & 3, h >> 17 & 3, h >> 12 & 15, h >> 10 & 3
        if h >> 21 != 2047 or version == 1 or layer != 1 or bitrate in (0, 15) or rate == 3:
            raise ValueError(f'MP3 {row["id"]}: cabecera MPEG Layer III invalida en {pos}')
        hz = (44100, 48000, 32000)[rate] // {3: 1, 2: 2, 0: 4}[version]
        channels = 1 if (h >> 6 & 3) == 3 else 2
        if (hz, channels) != (row['sample_rate'], row['channels']):
            raise ValueError(f'MP3 {row["id"]}: frecuencia/canales distintos del tag')
        kbps = ((0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320) if version == 3 else
                (0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160))[bitrate]
        pos += (144000 if version == 3 else 72000) * kbps // hz + (h >> 9 & 1)
        samples += 1152 if version == 3 else 576
    if not samples or pos != end or samples < row['sample_count']:
        raise ValueError(f'MP3 {row["id"]}: trama truncada o muestras insuficientes')


def check_wav(data, row):
    if data[:4] != b'RIFF' or data[8:12] != b'WAVE' or int.from_bytes(data[4:8], 'little') + 8 != len(data):
        raise ValueError(f'WAV {row["id"]}: RIFF/WAVE invalido')
    try:
        with wave.open(io.BytesIO(data)) as wav:
            n, ch, width = wav.getnframes(), wav.getnchannels(), wav.getsampwidth()
            if (wav.getframerate(), ch) != (row['sample_rate'], row['channels']) or width not in (1, 2):
                raise ValueError(f'WAV {row["id"]}: formato PCM distinto del esperado')
            if n != row['sample_count'] or not n or len(wav.readframes(n)) != n * width * ch:
                raise ValueError(f'WAV {row["id"]}: cantidad de muestras incorrecta')
    except (wave.Error, EOFError) as exc:
        raise ValueError(f'WAV {row["id"]}: cabecera ilegible') from exc


def stream_status(counts):
    if counts['SoundStreamBlock']:
        return 'unsupported_blocks'
    return 'headers_only' if counts['SoundStreamHead'] or counts['SoundStreamHead2'] else 'absent'


def referenced_file(root, name):
    path = (root / name).resolve(strict=True)
    if not path.is_relative_to(root.resolve()) or not path.is_file():
        raise ValueError(f'Referencia de audio fuera del directorio o no regular: {name}')
    return path


def verify_bundle_audio(root):
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    if 'audio' not in manifest['modules']:
        return None
    path = referenced_file(root, manifest['modules']['audio']['index'])
    index = read_json(path)
    schema_check(index, 'audio-manifest.schema.json')
    if index['source_swf_sha256'] != manifest['source_swf_sha256']:
        raise ValueError('El indice de audio pertenece a otro SWF')
    counts, sounds = index['tag_counts'], index['sounds']
    if counts['DefineSound'] != len(sounds) or len({row['id'] for row in sounds}) != len(sounds):
        raise ValueError('Inventario DefineSound incompleto o ID duplicado')
    if index['stream_status'] != stream_status(counts):
        raise ValueError('Diagnostico de streaming inconsistente')
    for row in sounds:
        if 'diagnostic' in row:
            continue
        if row['file'] != f'{row["id"]}.{row["format"]}':
            raise ValueError(f'Archivo de audio incorrecto para ID {row["id"]}')
        asset = referenced_file(path.parent, row['file'])
        if digest(asset) != row['sha256']:
            raise ValueError(f'SHA-256 de audio incorrecto: {row["file"]}')
        (check_mp3 if row['format'] == 'mp3' else check_wav)(asset.read_bytes(), row)
    return index


def export_audio(swf, ffdec, jjs, scratch, stage, checksum, audited):
    folder, report = stage / 'audio', scratch / 'audio-tags.json'
    folder.mkdir()
    subprocess.run(nashorn(ffdec, jjs) + [str(Path(__file__).with_name('ffdec.js')), '--', str(swf),
                   str(folder), '_', 'audio', str(report)], check=True)
    index = read_json(report)
    index.update(schema_version=1, source_swf_sha256=checksum, stream_status=stream_status(index['tag_counts']))
    inventory = {(int(r['id']), r['symbol']): r for r in tsv('audio-inventory.tsv')} if audited else {}
    index['sounds'].sort(key=lambda row: row['id'])
    for row in index['sounds']:
        key = row['id'], row['symbol']
        ref = inventory.pop(key, None)
        if audited and (not ref or any(row[k] != int(ref[k]) for k in ('channels', 'sample_rate', 'sample_count'))):
            raise ValueError(f'Sonido distinto del inventario auditado: {key}')
        row['category'], row['role'] = (ref['category'], ref['role']) if ref and ref['role'] != '-' else (None, None)
        if 'file' in row:
            row['sha256'] = digest(folder / row['file'])
    if inventory:
        raise ValueError(f'Faltan sonidos auditados: {sorted(inventory)}')
    write_json(folder / 'index.json', index)
    return {'index': 'audio/index.json'}
