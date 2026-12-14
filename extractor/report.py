from collections import defaultdict


def intervals(numbers):
    out = []
    for n in sorted(set(numbers)):
        if out and n == out[-1][1]+1:
            out[-1][1] = n
        else:
            out.append([n, n])
    return ','.join(str(a) if a == b else f'{a}-{b}' for a, b in out) or '-'


def report(cat, results, manifest):
    g = cat.g
    lines = ['# Contraste local SWF / spec', '', f'SWF SHA-256: `{g.hash}`. Raiz `chara`: {g.root}.',
             'Profundidad creciente dentro del mismo padre/frame. Sin ejecutar AS3 ni rasterizar.', '',
             '## Verificaciones del paso 6', '']
    lines.extend(f'- PASO: {label}.' for label in results)
    frames = [f for t in g.timelines.values() for f in t['frames']]
    placements = [p for f in frames for p in f['placements']]
    masks = [(i, f['number'], p) for i, t in g.timelines.items() for f in t['frames']
             for p in f['placements'] if p['clipDepth'] is not None]
    lines.extend(['', '## Alcance y pendientes', '',
                  f'- Cerrado para este hash: {len(g.timelines)} sprites, {len(frames)} frames, '
                  f'{len(placements)} colocaciones efectivas, {sum(p["instanceName"] is None for p in placements)} '
                  'sin nombre. IDs, clases, matrices completas, color y orden: `timelines.json`.',
                  f'- Cerrado: {len(masks)} rangos autorales de clipDepth en los snapshots alcanzables. '
                  'No demuestra la ausencia de mascaras dinamicas.',
                  f'- Cerrado: {len(manifest["assets"])} entradas; pivotes relativos al rectangulo local '
                  'exportado (`crop-rects.json`), no al centro ni al contorno raster de AIR.',
                  '- Abierto: pixeles de borde, cobertura, antialiasing, alfa premultiplicado, '
                  'cuantizacion y resultado visual en AIR; efecto runtime de `q` en frame 10.',
                  '- Las comparaciones siguientes son de estructura estatica: una ruta encontrada '
                  'en algun contexto no tiene por que existir en todos. Un homonimo no identifica el receptor AS3.'])
    for i, n, p in masks:
        lines.append(f'  - parent={i} frame={n} depth={p["depth"]} clipDepth={p["clipDepth"]}')
    found = sum(bool(g.targets(p)) for p in cat.layers)
    lines.extend(['', f'## Rutas: {found}/{len(cat.layers)} encontradas; {len(cat.layers)-found} ausentes', '',
                  'Cada ID tiene al menos una cadena de placements. Las ausencias de un segmento en '
                  'determinados frames se agrupan por su padre inmediato; depth=no hay placement.', '',
                  '| Ruta literal | Resultado | IDs | Padre: frames sin el ultimo segmento |', '|---|---|---|---|'])
    for path in cat.layers:
        ids = g.targets(path)
        missing = []
        for parent in sorted(g.targets(path[:-1])):
            t = g.timelines.get(parent)
            if not t:
                missing.append(f'{parent}:no-sprite'); continue
            ns = [f['number'] for f in t['frames'] if path[-1] not in g.frame_names[parent, f['number']]]
            if ns:
                missing.append(f'{parent}:{intervals(ns)}')
        lines.append(f'| `{ ".".join(path) }` | {"encontrada" if ids else "ausente"} | {intervals(ids)} | {"; ".join(missing) or "-"} |')
    lines.extend(['', '## Maximos y frames fuera de rango', '',
                  'Los maximos derivados de totalFrames se muestran por variante del clip fuente. '
                  'Si hay varios, el contraste usa la union de valores posibles; no afirma cual leia el runtime.', '',
                  '| Maximo | Clip fuente | Longitudes observadas |', '|---|---|---|'])
    for path, row in cat.layers.items():
        if row['maxFromThisClip']:
            lines.append(f'| {row["maxFromThisClip"]} | `{".".join(path)}` | {sorted(cat.lengths(path))} |')
    lines.extend(['', 'Selectores sin maximo documentado: ' + (', '.join(sorted(cat.unbounded)) or 'ninguno') + '.', '',
                  '| Selector / ruta | ID | Un contexto de colocacion | Frames fisicos | Limite de contraste | Resultado |',
                  '|---|---:|---|---:|---:|---|'])
    for key, path, i, n, limit in cat.ranges:
        msg = f'{n+1}-{limit} sin frame' if n < limit else f'{limit+1}-{n} fisicos fuera del dominio'
        lines.append(f'| {key} / `{".".join(path)}` | {i} | {g.location(path, i)} | {n} | {limit} | {msg} |')
    lines.extend(['', 'Las demas variantes de los selectores directos coinciden en longitud con su limite.', '',
                  '## Nombres repetidos en el mismo padre/frame', '',
                  'Se conservan todas las profundidades. Los canales se registran una vez por ruta literal; '
                  'no se elige arbitrariamente una de dos instancias. Receptor runtime: NO VERIFICADO.', '',
                  '| Padre | Frame | Nombre | depth:symbolId |', '|---:|---:|---|---|'])
    for i, t in g.timelines.items():
        for f in t['frames']:
            by_name = defaultdict(list)
            for p in f['placements']:
                if p['instanceName'] is not None:
                    by_name[p['instanceName']].append(f'{p["depth"]}:{p["symbolId"]}')
            for name, values in by_name.items():
                if len(values) > 1:
                    lines.append(f'| {i} | {f["number"]} | `{name}` | {", ".join(values)} |')
    lines.extend(['', '## Bancos, cabeza y etiquetas', '',
                  'Banco F.frame -> instancia `char` (depth:ID, clase, cantidad de frames). '
                  'Para las 603 poses solo se requieren 3 frames del banco 25.', ''])
    for i in sorted(g.targets(('char',))):
        for f in g.timelines[i]['frames']:
            n = f['number']; children = [p for p in f['placements'] if p['instanceName'] == 'char']
            for p in children:
                child = g.timelines[p['symbolId']]; size = len(child['frames']); need = min(25, max(0,603-25*(n-1)))
                lines.append(f'- Banco {n}: {p["depth"]}:{p["symbolId"]}, `{child["className"]}`, {size} frames '
                             f'({"alcanza" if size >= need else "FALTAN frames"}; necesarios {need}).')
    for route in ('char.char.head', 'char.char.backhair', 'char.char.head.head'):
        lines.extend(['', f'`{route}` (orden real `depth:nombre#ID`; matriz de cada entrada en timelines):', ''])
        for i in sorted(g.targets(tuple(route.split('.')))):
            for f in g.timelines[i]['frames']:
                children = ', '.join(f'{p["depth"]}:{p["instanceName"] or "(anonimo)"}#{p["symbolId"]}' for p in f['placements'])
                lines.append(f'- {i}:{f["number"]}: {children or "(vacio)"}')
    lines.extend(['', 'Etiquetas de animacion (sin ejecutar saltos de scripts):', ''])
    for i, t in g.timelines.items():
        labels = [f'{name}={f["number"]}' for f in t['frames'] for name in f['labels']]
        if labels:
            lines.append(f'- {i} `{t["className"]}`: {", ".join(labels)}.')
    path = tuple('char.char.backhair.backhair.backhair.backhair'.split('.'))
    lines.extend(['', '## Pelo trasero: c3 sin binding', ''])
    for i in sorted(g.targets(path)):
        groups = defaultdict(list)
        for f in g.timelines[i]['frames']:
            hits = [p for p in f['placements'] if p['instanceName'] == 'c3']
            drawing = any(g.symbol_rect(p['symbolId']) is not None for p in hits)
            groups['con geometria de referencia' if drawing else 'sin geometria' if hits else 'sin c3'].append(f['number'])
        for status, numbers in groups.items():
            lines.append(f'- Clip {i}, {status}: frames {intervals(numbers)}.')
    lines.append('El TSV no asigna tinte a esta ruta. Presencia geometrica no prueba color visible final.')
    return '\n'.join(lines) + '\n'
