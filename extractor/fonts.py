"""Static font export and on-disk validation. No text rendering or ActionScript VM."""

import struct
import subprocess
from collections import Counter
from pathlib import Path

from apk import digest
from catalog import tsv
from timelines import nashorn, read_json, schema_check, write_json


DEFINITIONS = ('DefineFont', 'DefineFont2', 'DefineFont3', 'DefineFont4')
REQUIRED = ('cmap', 'glyf', 'head', 'hhea', 'hmtx', 'loca', 'maxp')


class CmapOverflow(ValueError):
    """The exported format 4 subtable is larger than its own 16-bit length and offsets can express."""


def check_ttf(data, label):
    """Return unitsPerEm, {code point: glyph} and the advance of every glyph of a TrueType file."""
    try:
        return parse_ttf(data, label)
    except struct.error as exc:
        raise ValueError(f'TTF {label}: tabla truncada') from exc


def parse_ttf(data, label):
    def fail(reason):
        raise ValueError(f'TTF {label}: {reason}')

    def u16(offset):
        return struct.unpack_from('>H', data, offset)[0]

    if data[:4] != b'\0\1\0\0':
        fail('firma TrueType invalida')
    tables = {}
    for i in range(u16(4)):
        tag, _, offset, length = struct.unpack_from('>4sIII', data, 12 + 16 * i)
        if offset + length > len(data) or tag in tables:
            fail('directorio de tablas invalido')
        tables[tag] = offset, length
    # FFDec does not write the standard table sums; loaders ignore them and they are not required here.
    missing = [name for name in REQUIRED if name.encode() not in tables]
    if missing:
        fail('faltan tablas: ' + ', '.join(missing))
    head = tables[b'head'][0]
    units, long_loca = u16(head + 18), u16(head + 50)
    if struct.unpack_from('>I', data, head + 12)[0] != 0x5F0F3CF5 or not 16 <= units <= 16384 or long_loca > 1:
        fail('tabla head invalida')
    glyphs, metrics = u16(tables[b'maxp'][0] + 4), u16(tables[b'hhea'][0] + 34)
    hmtx, size = tables[b'hmtx']
    if not 1 <= metrics <= glyphs or size < 4 * metrics + 2 * (glyphs - metrics):
        fail('metricas horizontales incompletas')
    advances = struct.unpack_from(f'>{2 * metrics}H', data, hmtx)[::2]
    advances += advances[-1:] * (glyphs - metrics)
    loca, size = tables[b'loca']
    if size < (glyphs + 1) * (4 if long_loca else 2):
        fail('tabla loca incompleta')
    offsets = struct.unpack_from(f'>{glyphs + 1}{"I" if long_loca else "H"}', data, loca)
    if any(a > b for a, b in zip(offsets, offsets[1:])) or offsets[-1] * (1 if long_loca else 2) > tables[b'glyf'][1]:
        fail('loca y glyf no coinciden')

    cmap, size = tables[b'cmap']
    limit = cmap + size
    base = next((cmap + offset for platform, encoding, offset in struct.iter_unpack('>HHI', data[cmap + 4:cmap + 4 + 8 * u16(cmap + 2)])
                 if platform == 0 or (platform, encoding) == (3, 1)), None)
    if base is None or base + 16 > limit or u16(base) != 4:
        fail('se esperaba una subtabla cmap Unicode de formato 4')
    declared, count = u16(base + 2), u16(base + 6) // 2
    arrays = base + 16 + 6 * count
    if not count or u16(base + 6) % 2 or arrays + 2 * count > limit:
        fail('segmentos cmap invalidos')
    ends = struct.unpack_from(f'>{count}H', data, base + 14)
    starts = struct.unpack_from(f'>{count}H', data, base + 16 + 2 * count)
    deltas = struct.unpack_from(f'>{count}H', data, base + 16 + 4 * count)
    ranges = struct.unpack_from(f'>{count}H', data, arrays)
    for k, (first, last, offset) in enumerate(zip(starts, ends, ranges)):
        if offset and arrays + 2 * k + offset + 2 * (last - first + 1) > base + declared:
            # Larger than a UI16: the offsets of later segments wrapped around and select other glyphs.
            if limit - base > 0xFFFF:
                raise CmapOverflow(f'TTF {label}: la subtabla cmap de formato 4 supera 65535 bytes')
            fail('segmento cmap fuera de la subtabla')
    if ends[-1] != 0xFFFF or any(a > b for a, b in zip(starts, ends)) or any(a >= b for a, b in zip(ends, starts[1:])):
        fail('segmentos cmap desordenados')
    mapping = {}
    for k, (first, last, delta, offset) in enumerate(zip(starts, ends, deltas, ranges)):
        if offset:
            values = struct.unpack_from(f'>{last - first + 1}H', data, arrays + 2 * k + offset)
        for code in range(first, last + 1):
            glyph = values[code - first] if offset else code
            if glyph or not offset:
                glyph = (glyph + delta) & 0xFFFF
            if glyph:
                if glyph >= glyphs:
                    fail(f'cmap apunta al glifo inexistente {glyph}')
                mapping[code] = glyph
    if not mapping:
        fail('cmap sin codigos')
    return units, mapping, advances


def check_coverage(font, codes, advances, units, mapping, widths):
    """Compare the file with the code and advance tables of the tag; return the tag codes it does not map."""
    # The exporter never maps control codes and may add a space. Any other extra code is a wrong glyph.
    expected = {code for code in codes if code >= 32}
    if mapping.keys() - expected - {32}:
        raise ValueError(f'Fuente {font}: el TTF asigna codigos ajenos a la tabla del tag')
    if advances is not None:
        for code, advance in dict(reversed(list(zip(codes, advances)))).items():
            if code in mapping and abs(widths[mapping[code]] - advance * units / 1024) > 1:
                raise ValueError(f'Fuente {font}: avance distinto del tag en U+{code:04X}')
    return sorted(expected - mapping.keys())


def referenced_file(root, name):
    path = (root / name).resolve(strict=True)
    if not path.is_relative_to(root.resolve()) or not path.is_file():
        raise ValueError(f'Referencia de fuente fuera del directorio o no regular: {name}')
    return path


def verify_bundle_fonts(root):
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    if 'fonts' not in manifest['modules']:
        return None
    path = referenced_file(root, manifest['modules']['fonts']['index'])
    index = read_json(path)
    schema_check(index, 'fonts-manifest.schema.json')
    if index['source_swf_sha256'] != manifest['source_swf_sha256']:
        raise ValueError('El indice de fuentes pertenece a otro SWF')
    counts, fonts = index['tag_counts'], index['fonts']
    tags = Counter(row['tag'] for row in fonts)
    if any(counts[name] != tags[name] for name in DEFINITIONS) or len({row['id'] for row in fonts}) != len(fonts):
        raise ValueError('Inventario de fuentes incompleto o ID duplicado')
    exported = set()
    for row in fonts:
        if 'diagnostic' in row:
            continue
        if row['file'] != f'{row["id"]}.ttf':
            raise ValueError(f'Archivo de fuente incorrecto para ID {row["id"]}')
        asset = referenced_file(path.parent, row['file'])
        if digest(asset) != row['sha256']:
            raise ValueError(f'SHA-256 de fuente incorrecto: {row["file"]}')
        units, mapping, _ = check_ttf(asset.read_bytes(), row['id'])
        if (units, len(mapping)) != (row['units_per_em'], row['codepoints']) or mapping.keys() & set(row['unmapped_codes']):
            raise ValueError(f'TTF {row["id"]}: cobertura distinta del indice')
        exported.add(row['id'])
    for role, font in index['roles'].items():
        if font not in exported:
            raise ValueError(f'Rol tipografico sin archivo exportado: {role}')
    return index


def audited_fields(row):
    layout = row['layout'] or dict.fromkeys(('ascent', 'descent', 'leading'), '-')
    return [row['symbol'] or '-', row['name'], int(row['bold']), int(row['italic']), row['glyph_count'],
            layout['ascent'], layout['descent'], layout['leading'], row['static_text_refs'], row['edit_text_refs'],
            row.get('diagnostic', 'ttf'), ','.join(map(str, row.get('unmapped_codes', ()))) or '-']


def export_fonts(swf, ffdec, jjs, scratch, stage, checksum, audited):
    folder, report = stage / 'fonts', scratch / 'font-tags.json'
    folder.mkdir()
    subprocess.run(nashorn(ffdec, jjs) + [str(Path(__file__).with_name('ffdec.js')), '--', str(swf),
                   str(folder), '_', 'fonts', str(report)], check=True)
    index = read_json(report)
    index.update(schema_version=1, source_swf_sha256=checksum, roles={})
    inventory = {int(r['id']): r for r in tsv('fonts-inventory.tsv')} if audited else {}
    index['fonts'].sort(key=lambda row: row['id'])
    for row in index['fonts']:
        codes, advances = row.pop('codes', None), row.pop('advances', None)
        if 'file' in row:
            path = folder / row['file']
            try:
                units, mapping, widths = check_ttf(path.read_bytes(), row['id'])
            except CmapOverflow:
                # Known limit of the exporter for very large fonts: keep the inventory row, publish no file.
                path.unlink()
                del row['file'], row['format']
                row['diagnostic'] = 'cmap_overflow'
            else:
                row.update(sha256=digest(path), codepoints=len(mapping), units_per_em=units,
                           unmapped_codes=check_coverage(row['id'], codes, advances, units, mapping, widths))
        ref = inventory.pop(row['id'], None)
        if audited:
            columns = ('symbol', 'name', 'bold', 'italic', 'glyphs', 'ascent', 'descent', 'leading',
                       'static_refs', 'edit_refs', 'export', 'unmapped')
            if not ref or [str(value) for value in audited_fields(row)] != [ref[key] for key in columns]:
                raise ValueError(f'Fuente distinta del inventario auditado: {row["id"]}')
            for role in ref['roles'].split(',') if ref['roles'] != '-' else ():
                index['roles'][role] = row['id']
    if inventory:
        raise ValueError(f'Faltan fuentes auditadas: {sorted(inventory)}')
    write_json(folder / 'index.json', index)
    return {'index': 'fonts/index.json'}
