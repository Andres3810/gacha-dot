"""Export untinted dictionary leaves, never frames of their placed instances."""

import math
import os
import re
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

from apk import RAW, ROOT, digest
from report import intervals
from timelines import nashorn, read_json, read_tree_v2, replay, scan, schema_check, write_json


def drawlist_ids(doc):
    if (not isinstance(doc, dict) or type(doc.get('schemaVersion')) is not int or doc['schemaVersion'] != 1
            or not isinstance(doc.get('items'), list) or not isinstance(doc.get('masks'), list)):
        raise ValueError('Se esperaba un DrawList v1 con items y masks')
    ids = set()
    for group in [doc['items'], *doc['masks']]:
        if not isinstance(group, list):
            raise ValueError('Grupo de geometria de mascara invalido')
        for item in group:
            i = item.get('symbol_id') if isinstance(item, dict) else None
            if type(i) is not int or not 1 <= i <= 65535:
                raise ValueError(f'symbol_id invalido en DrawList: {i!r}')
            ids.add(i)
    return ids


def reachable_ids(roots, timelines):
    pending, visited = list(roots), set()
    while pending:
        i = pending.pop()
        if i in visited:
            continue
        visited.add(i)
        if i in timelines:
            pending.extend(p['symbolId'] for f in timelines[i]['frames'] for p in f['placements'])
    return visited


def reachable_leaves(roots, timelines):
    return reachable_ids(roots, timelines) - timelines.keys()


def timeline_ids(tree):
    timelines = {t['symbolId']: t for t in tree['timelines']}
    root = tree['rootSymbolId']
    if root not in timelines or len(timelines) != len(tree['timelines']):
        raise ValueError('Raiz ausente o symbolId de timeline duplicado')
    return reachable_leaves([root], timelines)


def png_size(asset, scale):
    density = scale if asset['type'] == 'shape' else 1
    return math.ceil(asset['width'] * density), math.ceil(asset['height'] * density)


def normalize_png(source, dest, asset, scale):
    expected = png_size(asset, scale)
    with Image.open(source, formats=['PNG']) as image:
        if image.size != expected:
            raise ValueError(f'{source.name}: PNG {image.size} != ceil(bounds * density) {expected}')
        image.load()
        if image.mode != 'RGBA':
            image.convert('RGBA').save(dest)
            return
    source.replace(dest)


def collect_batch(folder, stage, batch, assets, scale):
    remaining = set(batch)
    for path in folder.rglob('*.png'):
        # With class-only names disabled, FFDec uses ID or ID_linkage, never an ordinal.
        match = re.fullmatch(r'([1-9][0-9]*)(?:_.+)?', path.stem)
        i = int(match[1]) if match else None
        if i not in remaining:
            raise ValueError(f'PNG sin CharacterID esperado, o duplicado: {path.relative_to(folder)}')
        asset = assets[str(i)]
        kind = 'shapes' if asset['type'] == 'shape' else 'images'
        if path.parent != folder / kind:
            raise ValueError(f'CharacterID {i}: se esperaba un PNG de {kind}')
        normalize_png(path, stage / asset['png'], asset, scale)
        remaining.remove(i)
    if remaining:
        raise ValueError(f'FFDec no exporto los CharacterID: {intervals(remaining)}')


def validate_index(index, requested, folder):
    schema_check(index, 'leaf-assets.schema.json')
    assets, unsupported = index['assets'].keys(), index['unsupported'].keys()
    if assets & unsupported or assets | unsupported != {str(i) for i in requested}:
        raise ValueError('Cobertura de CharacterID incompleta, duplicada o inesperada')
    for i, asset in index['assets'].items():
        if asset['png'] != f'leaves/{i}.png' or not (folder / asset['png']).is_file():
            raise ValueError(f'CharacterID {i}: ruta incorrecta o PNG ausente')


def leaf_index(ids, rows, checksum, scale):
    assets, unsupported = {}, {}
    for i in sorted(ids):
        row = rows[i]
        if 'geometry' in row:
            assets[str(i)] = {**row['geometry'], 'png': f'leaves/{i}.png'}
        else:
            unsupported[str(i)] = row['kind']
    return {'schemaVersion': 1, 'swfSha256': checksum, 'scale': scale, 'assets': assets, 'unsupported': unsupported}


def export_leaves(swf, output, ffdec, jjs, *, timelines=None, from_drawlist=None, root_ids=None,
                  scale=1.0, frame_map=None, back_id=None, back_frame=None):
    if not math.isfinite(scale) or scale <= 0:
        raise ValueError('--scale debe ser un numero finito mayor que cero')
    if sum(x is not None for x in (timelines, from_drawlist, root_ids)) != 1:
        raise ValueError('Indicar exactamente una fuente: timelines v2, DrawList o --root-id')
    names = ['leaf-assets.json', 'leaves']
    if frame_map is not None:
        if root_ids is None:
            raise ValueError('--frame-map requiere --root-id')
        if (not re.fullmatch(r'[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*\.json', frame_map)
                or frame_map.lower() in ('leaf-assets.json', 'frame-map-report.json')
                or (hasattr(os.path, 'isreserved') and os.path.isreserved(frame_map))):
            raise ValueError('--frame-map requiere un nombre JSON local no reservado')
        names.extend([frame_map, 'frame-map-report.json'])
    elif back_id is not None:
        raise ValueError('--back-id requiere --frame-map')
    if back_frame is not None and (back_id is None or type(back_frame) is not int or back_frame < 1):
        raise ValueError('--back-frame requiere --back-id y un frame desde 1')
    if root_ids is not None:
        roots = list(root_ids)
        if not roots:
            raise ValueError('--root-id requiere al menos un CharacterID')
        if back_id is not None:
            roots.append(back_id)
        if any(type(i) is not int or not 1 <= i <= 65535 for i in roots):
            raise ValueError('CharacterID fuera del rango 1..65535')
    swf = swf.resolve(strict=True)
    checksum = digest(swf)
    if root_ids is None:
        doc = read_json(from_drawlist) if timelines is None else read_tree_v2(timelines)
        ids = drawlist_ids(doc) if timelines is None else timeline_ids(doc)
        if doc.get('swfSha256') != checksum:
            raise ValueError('swfSha256 de la fuente no coincide con el SWF')
        del doc
    output = output.resolve()
    if output.is_relative_to(ROOT) and not output.is_relative_to(RAW):
        raise ValueError('La salida debe estar fuera del arbol publicable')
    output.mkdir(parents=True, exist_ok=True)
    if any(os.path.lexists(output / name) for name in names):
        raise ValueError(f'Elegir una salida sin {", ".join(names)}; no se mezclan lotes')

    with tempfile.TemporaryDirectory(dir=output) as tmp:
        stage = Path(tmp)
        (stage / 'leaves').mkdir()
        if root_ids is None:
            _, rows = scan(swf, ffdec, stage / 'tags', jjs=jjs, leaf_ids=ids)
        else:
            _, rows = scan(swf, ffdec, stage / 'tags', jjs=jjs, root_ids=set(roots))
            clips = {i: replay(row, rows, checksum, v2=True) for i, row in rows.items() if row['kind'] == 'DefineSprite'}
            ids = reachable_leaves(roots, clips)
            if frame_map is not None:
                from frame_map import build_frame_map
                mapping, report = build_frame_map(roots[0], back_id, back_frame or 1, clips, rows, checksum)
            else:
                for i in clips:
                    if rows[i].get('unknownControls'):
                        raise ValueError(f'Clip {i}: controles no soportados: {rows[i]["unknownControls"]}')
        if timelines is not None:
            for i in ids:
                if rows[i]['kind'] == 'DefineSprite':
                    raise ValueError(f'Falta la timeline del sprite alcanzable {i}')
        index = leaf_index(ids, rows, checksum, scale)
        assets = index['assets']

        runner = Path(nashorn(ffdec, jjs)[0]).resolve().with_name('java.exe' if os.name == 'nt' else 'java')
        cli = [str(runner), '-Djava.awt.headless=true', '-jar', str((Path(ffdec) / 'ffdec.jar').resolve()),
               '-onerror', 'abort', '-config', 'as3ExportNamesUseClassNamesOnly=false,useMsaaForExport=false']
        ordered = sorted(map(int, assets))
        # 512 UI16s take at most 3071 selection characters even without compact ranges.
        for start in range(0, len(ordered), 512):
            batch = ordered[start:start+512]
            folder = stage / f'batch-{start}'
            subprocess.run(cli + ['-selectid', intervals(batch), '-zoom', str(scale), '-format', 'shape:png,image:png',
                                  '-export', 'shape,image', str(folder), str(swf)], check=True)
            collect_batch(folder, stage, batch, assets, scale)
        validate_index(index, ids, stage)
        write_json(stage / 'leaf-assets.json', index)
        if frame_map is not None:
            write_json(stage / frame_map, mapping)
            write_json(stage / 'frame-map-report.json', report)
        (stage / 'leaves').rename(output / 'leaves')
        for name in names[2:]:
            (stage / name).rename(output / name)
        (stage / 'leaf-assets.json').rename(output / 'leaf-assets.json')
    return index
