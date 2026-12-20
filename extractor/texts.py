"""Read text definitions without rasterizing or changing the shared leaf index."""

import subprocess
from collections import Counter
from pathlib import Path

from fonts import referenced_file
from timelines import nashorn, read_json, schema_check, write_json


def export_arcade_messages(swf, ffdec, jjs, scratch, stage, checksum, audited):
    report = scratch / 'arcade-strings.json'
    rows = {'intro': [], 'roll': []}
    if audited:
        subprocess.run(nashorn(ffdec, jjs) + [str(Path(__file__).with_name('ffdec.js')), '--', str(swf),
                       str(scratch), '_', 'arcade_messages', str(report)], check=True)
        rows = read_json(report)
    rows.update(schema_version=1, source_swf_sha256=checksum)
    relative = 'arcade_messages/index.json'
    (stage / relative).parent.mkdir()
    write_json(stage / relative, rows)
    return {'index': relative}


def verify_arcade_messages(root):
    manifest = read_json(root / 'bundle.json')
    index = read_json(referenced_file(root, manifest['modules']['arcade_messages']['index']))
    schema_check(index, 'arcade-messages.schema.json')
    if index['source_swf_sha256'] != manifest['source_swf_sha256']:
        raise ValueError('El chat pertenece a otro SWF')


def verify_bundle_texts(root):
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    if 'texts' not in manifest['modules']:
        return None
    index = read_json(referenced_file(root, manifest['modules']['texts']['index']))
    schema_check(index, 'texts-manifest.schema.json')
    if index['source_swf_sha256'] != manifest['source_swf_sha256']:
        raise ValueError('El indice de textos pertenece a otro SWF')
    rows = index['texts']
    counts = Counter(r['tag'] for r in rows)
    if len({r['id'] for r in rows}) != len(rows) or any(counts[k] != n for k, n in index['tag_counts'].items()):
        raise ValueError('Inventario de textos incompleto o ID duplicado')
    for row in rows:
        x0, y0, x1, y1 = row['bounds']
        if (x1 < x0 or y1 < y0) != (row.get('diagnostic') == 'inverted_bounds'):
            raise ValueError(f'Caja invertida en texto {row["id"]}')
    return index


def export_texts(swf, ffdec, jjs, scratch, stage, checksum, audited):
    folder = stage / 'texts'
    folder.mkdir()
    report = scratch / 'text-tags.json'
    subprocess.run(nashorn(ffdec, jjs) + [str(Path(__file__).with_name('ffdec.js')), '--', str(swf),
                   str(folder), '_', 'texts', str(report)], check=True)
    index = read_json(report)
    index.update(schema_version=1, source_swf_sha256=checksum)
    index['texts'].sort(key=lambda row: row['id'])
    write_json(folder / 'index.json', index)
    return {'index': 'texts/index.json'}
