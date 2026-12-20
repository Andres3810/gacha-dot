"""Relational checks against fresh FFDec evidence, not just JSON shape."""

import json
from collections import Counter

from catalog import Catalog, Graph
from timelines import build_tree, digest, schema_check


def verify_v2(tree, tree_v2, definitions):
    """Check a schema-validated v2 against v1 and the adapter events, not replay()."""
    projection = {**tree_v2, 'schemaVersion': 1, 'timelines': [
        {**t, 'frames': [{**f, 'placements': [
            {k: v for k, v in p.items() if k not in ('visible', 'ratio', 'isImage')}
            for p in f['placements']]} for f in t['frames']]} for t in tree_v2['timelines']]}

    def canonical(doc):
        return json.dumps(doc, sort_keys=True, separators=(',', ':'), ensure_ascii=False, allow_nan=False).encode('utf-8')

    if canonical(projection) != canonical(tree):
        raise ValueError('FALLO: la proyeccion canonica v2 -> v1 difiere')

    writes, snapshots, replacements = Counter(), Counter(), Counter()
    ratios = image_adds = 0
    for t in tree_v2['timelines']:
        active, n = {}, 0
        for e in definitions[t['symbolId']]['events']:
            if e['op'] == 'place':
                d = e['depth']
                op = 'alta' if not e['move'] else 'reemplazo' if 'id' in e else 'Move'
                if op == 'reemplazo':
                    replacements['total'] += 1
                    replacements['previos'] += active[d] != (None, None, False)
                    replacements['escriben'] += any(k in e for k in ('visible', 'ratio', 'isImage'))
                    replacements.update(k for k in ('visible', 'ratio', 'isImage') if k in e)
                old = active[d] if op == 'Move' else (None, None, False)
                active[d] = (e.get('visible', old[0]), e.get('ratio', old[1]), e.get('isImage', old[2]))
                if 'visible' in e:
                    writes[op, e['visible']] += 1
                ratios += 'ratio' in e
                image_adds += op == 'alta' and e.get('isImage') is True
            elif e['op'] == 'remove':
                del active[e['depth']]
            elif e['op'] == 'show':
                frame = t['frames'][n]
                n += 1
                values = {p['depth']: (p['visible'], p['ratio'], p['isImage']) for p in frame['placements']}
                if values != active:
                    d = next(d for d in values.keys() | active.keys() if values.get(d) != active.get(d))
                    raise ValueError(f'parent={t["symbolId"]} frame={n} depth={d}: v2 {values.get(d)} != eventos {active.get(d)}')
                snapshots.update(v for v, _, _ in values.values())
    return ['Proyeccion v2 -> v1: identica byte a byte (JSON UTF-8 canonico, claves ordenadas).',
            'Campos v2 cotejados en cada ShowFrame contra los eventos del adaptador FFDec.',
            *(f'{op} visible 0/1: {writes[op, False]}/{writes[op, True]}' for op in ('alta', 'Move', 'reemplazo')),
            f'Escrituras visible: {writes.total()}; altas HasImage: {image_adds}; escrituras ratio: {ratios}.',
            f'Move+ID: {replacements["total"]}; escriben algun campo nuevo: {replacements["escriben"]} '
            f'(visible/ratio/isImage: {replacements["visible"]}/{replacements["ratio"]}/{replacements["isImage"]}); '
            f'con estado previo distinto del inicial: {replacements["previos"]}.',
            'Snapshots: sumar 1 por (sprite, frame, depth) con visible local exactamente igual al valor; '
            f'false/true/null: {snapshots[False]}/{snapshots[True]}/{snapshots[None]}.']


def verify(swf, hashfile, root, definitions, tree, manifest, crops, layers, colors):
    results = []

    def check(label, test):
        if not test:
            raise ValueError(f'FALLO: {label} (SWF={checksum})')
        results.append(label)

    checksum = digest(swf)
    check('SHA-256 del SWF, archivo de hash, timelines, manifiesto y rectangulos',
          checksum == hashfile.read_text(encoding='ascii').strip() == tree['swfSha256']
          == manifest['swfSha256'] == crops['swfSha256'])
    for doc, name in ((tree, 'layer-tree.schema.json'), (manifest, 'asset-manifest.schema.json')):
        schema_check(doc, name)
        results.append(name)
    graph = Graph(tree, definitions)
    check('IDs de timeline unicos y raiz SymbolClass exacta', len(graph.timelines) == len(tree['timelines'])
          and root == graph.root and definitions[root]['name'] == 'chara' and root in graph.timelines)
    graph.check_expansion()
    results.append('Diccionario incluidas hojas, alcanzabilidad y expansion sin ciclos')
    for t in tree['timelines']:
        i = t['symbolId']
        if len(t['frames']) != definitions[i]['count']:
            raise ValueError(f'SWF={checksum} parent={i}: frame count')
        for n, f in enumerate(t['frames'], 1):
            last = 0
            for p in f['placements']:
                d = p['depth']
                if d <= last or (p['clipDepth'] is not None and p['clipDepth'] <= d):
                    raise ValueError(f'SWF={checksum} parent={i} frame={n} depth={d}: depth/clipDepth')
                last = d
            if f['number'] != n:
                raise ValueError(f'SWF={checksum} parent={i} frame={n} depth=n/a: frame sequence')
    results.append('Frames contiguos, depths estrictamente crecientes y clipDepth por padre')
    reference = build_tree(root, definitions, checksum)
    by_id = {t['symbolId']: t for t in reference['timelines']}
    check('Cobertura exacta de sprites activos desde la raiz', graph.timelines.keys() == by_id.keys())
    for i, t in graph.timelines.items():
        ref = by_id[i]
        if ref['className'] != t['className']:
            raise ValueError(f'SWF={checksum} parent={i}: SymbolClass')
        for a, b in zip(ref['frames'], t['frames'], strict=True):
            if a != b:
                ap = {p['depth']: p for p in a['placements']}
                bp = {p['depth']: p for p in b['placements']}
                depth = next((d for d in ap.keys() | bp.keys() if ap.get(d) != bp.get(d)), 'n/a')
                raise ValueError(f'SWF={checksum} parent={i} frame={a["number"]} depth={depth}: snapshot/label')
    results.append('Snapshots, labels y clases coinciden con los tags del SWF')
    cat = Catalog(graph, layers, colors)
    seen, counts, rect_keys = set(), Counter(), set()
    for asset in manifest['assets']:
        src = asset['sourceSymbol']
        path, i, n = tuple(asset['layer']), src['symbolId'], src['frame']
        key = (asset['category'], path, i)
        ctx = f'SWF={checksum} {graph.location(path, i)} selector={asset["category"]} source={i}:{n}'
        sig = (key, asset['id'], n)
        if sig in seen:
            raise ValueError(f'{ctx}: duplicate composite asset key')
        seen.add(sig)
        if not (asset['id'] == n <= cat.expected.get(key, 0)) or src['className'] != graph.timelines[i]['className']:
            raise ValueError(f'{ctx}: invalid selector/path/symbol/frame')
        counts[key] += 1
        channels = asset['tintChannels']
        actual = {tuple(c['path']): (c['colorKey'], c['outlineToggle']) for c in channels}
        expected = {rel: (color, outline) for rel, color, outline in cat.bindings(path) if graph.has_path(i, n, rel)}
        if len(actual) != len(channels) or actual != expected:
            raise ValueError(f'{ctx}: unresolved/missing/duplicate tint channel')
        r = graph.frame_rect(i, n)
        if str(n) not in crops['rectangles'].get(str(i), {}):
            raise ValueError(f'{ctx}: missing exported crop rectangle')
        stored = crops['rectangles'][str(i)][str(n)]
        if (list(r) if r is not None else None) != stored or asset['pivot'] != (
                {'x': -r[0], 'y': -r[1]} if r is not None else None):
            raise ValueError(f'{ctx}: inconsistent crop/pivot')
        rect_keys.add((str(i), str(n)))
    check('Claves compuestas unicas; IDs, rutas y frames existentes; cobertura completa', dict(counts) == cat.expected)
    results.append('Rutas de tinte presentes en el frame, sin duplicados; claves RGB y outlineToggle del TSV')
    check('Pivotes relativos a las esquinas reales del inventario de rectangulos',
          rect_keys == {(i, n) for i, group in crops['rectangles'].items() for n in group})
    return cat, results
