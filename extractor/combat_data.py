"""Project audited combat writes into bridge inputs. No gameplay code, samples or defaults."""

import json
import re
import subprocess
from pathlib import Path

from jsonschema import ValidationError

from bundle import require_local
from combat_reference import reference_tables
from timelines import nashorn, read_json, schema_check, write_json


INDEX = 'combat_data/index.json'
STORY = (*range(1, 29), *range(31, 59))
SHADOW = (1, 2, 3, 8, 9, 15, 16, 22, 23)
UNIT = {'uname': 'label', 'uelement': 'element', 'uskill': 'active', 'upassive': 'passive',
        'uhp': 'hp', 'uatk': 'atk', 'udef': 'def'}
BANK = {'rndene': 'normal', 'rndenex': 'high', 'rnddjene': 'special', 'rnddjenex': 'special_high'}


def external_waves(pick):
    grade = (pick - 1) % 4 + 1 if pick <= 12 else pick
    return (2, 3) if grade == 1 else (1,) if grade in (3, 4) else (1, 2, 3)


def put(mapping, key, value):
    if key in mapping:
        raise ValueError(f'combat_data: asignacion duplicada para {key}')
    mapping[key] = value


def selector(ctx, name):
    values = ctx.get(name)
    if not isinstance(values, list) or len(values) != 1 or type(values[0]) is not int:
        raise ValueError(f'combat_data: guarda no resuelta: {name}')
    return values[0]


def recipe_entry(value, pick, wave, slot):
    if type(value) is int:
        return value
    match = re.fullmatch(r'(rnd(?:dj)?enex?)([1-6])', value['read'])
    if not match:
        raise ValueError('combat_data: referencia de banco desconocida')
    bank, suffix = BANK[match[1]], int(match[2])
    fault = pick is not None and pick <= 12 and (pick - 1) % 4 >= 2 and wave == 3 and slot == 5
    if value['lexical'] != fault or (suffix == 6) != fault or (fault and bank != 'special_high'):
        raise ValueError('combat_data: referencia lexica o sufijo inesperado')
    return {'bank': bank, 'suffix': suffix}


def project(source, checksum):
    story, waves, backgrounds, recipes, bosses, units = {}, {}, {}, {}, {}, {}
    for ctx, field, value in source['cards']:
        chapter, part, stage = (selector(ctx, key) for key in ('chp', 'chapterpart', 'stagepart'))
        if chapter not in (1, 2) or not 1 <= part <= 7 or not 1 <= stage <= 4:
            raise ValueError('combat_data: selector de ficha fuera de dominio')
        key = (chapter - 1) * 30 + (part - 1) * 4 + stage
        put(story.setdefault(key, {}), {'stagelevel': 'level', 'stagewaves': 'count', 'bxp': 'xp'}[field], value)
    for ctx, field, value in source['encounters']:
        mode = selector(ctx, 'battlemode')
        if mode == 4:
            put(bosses.setdefault(selector(ctx, 'battlepick'), {}), field, value)
        elif mode == 1:
            key = (selector(ctx, 'chp') - 1) * 30 + selector(ctx, 'battlepick')
            if field == 'bgbattle':
                put(backgrounds, key, value)
            else:
                put(waves.setdefault((key, selector(ctx, 'wave')), {}), field, value)
        elif mode == 3:
            wave = selector(ctx, 'wave')
            for pick in ctx['battlepick']:
                put(recipes.setdefault((pick, wave), {}), field, recipe_entry(value, pick, wave, int(field[-1])))
        else:
            raise ValueError('combat_data: modo no proyectable')
    for ctx, field, value in source['bosses']:
        pick = selector(ctx, 'battlepick')
        if pick in SHADOW:
            put(bosses.setdefault(pick, {}), field, value)
    for ctx, field, value in source['units']:
        col, sep, suffix = field.partition('x')
        if ctx or not sep:
            raise ValueError('combat_data: asignacion de unidad condicional o sin ID')
        put(units.setdefault(int(suffix), {}), UNIT[col], value)

    def slots(rows, key):
        row = rows.pop(key)
        return [row[f'enemy{i}'] for i in range(1, 6)]

    result = dict(schema_version=1, source_swf_sha256=checksum, story={}, training={}, shadow={}, units=[])
    for key in STORY:
        row = story.pop(key)
        row['waves'] = [slots(waves, (key, w)) for w in range(1, row.pop('count') + 1)]
        if key in backgrounds:
            row['background'] = backgrounds.pop(key)
        result['story'][str(key)] = row
    for pick in range(1, 16):
        row = result['training'][str(pick)] = {}
        for w in range(1, 4):
            recipe = slots(recipes, (pick, w))
            if w in external_waves(pick):
                row[str(w)] = recipe
    for pick in SHADOW:
        b = bosses.pop(pick)
        row = result['shadow'][str(pick)] = {'name': b['bossname'], 'element': b['bossele'], 'portrait': b['bossnum'],
                                              'actions': [b[f'bossattack{i}'] for i in range(1, 5)]}
        for target, prefix in [('increase', 'bossbuff'), ('decrease', 'bossdebuff')]:
            row[target] = [b[prefix + tail] for tail in ('atk', 'def', 'critrate', 'critdmg')]
    result['units'] = [dict(id=i, **units.pop(i)) for i in range(1, 278)]
    if any((story, waves, backgrounds, recipes, bosses, units)):
        raise ValueError('combat_data: selectores adicionales sin resolver')
    result.update(reference_tables(source, result, recipe_entry))
    return result


def validate(doc, checksum):
    try:
        schema_check(doc, 'combat-data.schema.json')
    except ValidationError as exc:
        raise ValueError(f'combat_data: estructura invalida en {exc.json_path}') from None
    if doc['source_swf_sha256'] != checksum:
        raise ValueError('combat_data: el indice corresponde a otro SWF')
    for key in STORY:
        row = doc['story'][str(key)]
        count = 1 if key in (28, 58) else 2 if key < 31 else 3
        levels, xp, ids = ((range(1, 21), range(10, 46), {*range(19), 49, 61}) if key < 31 else
                           (range(21, 41), range(50, 101), {*range(19), *range(25, 43), 50, 62}))
        if (row['level'] not in levels or row['xp'] not in xp or len(row['waves']) != count or
                any(not any(w) or not ids.issuperset(w) for w in row['waves'])):
            raise ValueError(f'combat_data: ficha u ondas incompatibles, story/{key}')
    for key, row in doc['training'].items():
        if set(row) != set(map(str, external_waves(int(key)))):
            raise ValueError(f'combat_data: falta receta o se sobrescribe una onda interna, training/{key}')
        if int(key) >= 13 and any(isinstance(v, dict) and v['bank'] not in ('normal', 'high')
                                  for wave in row.values() for v in wave):
            raise ValueError(f'combat_data: banco incompatible, training/{key}')
    if any(row['id'] != i for i, row in enumerate(doc['units'], 1)):
        raise ValueError('combat_data: se requieren 277 IDs de unidad consecutivos en orden')
    domains = dict(story=STORY, training=range(1, 16), shadow=SHADOW, tower=range(1, 7), gate=(101, 102), secret=(1,))
    def keys(rows, expected):
        if set(rows) != set(map(str, expected)):
            raise ValueError('combat_data: seleccion ausente o no acreditada en tablas auxiliares')
    for name, domain in domains.items():
        keys(doc['arenas'][name], domain)
        keys(doc['rewards'][name], range(1, 21) if name == 'tower' else domain)
    keys(doc['arenas'], domains)
    keys(doc['enemies'], (*range(1, 54), 61, 62, 71, 72, 121))
    for name, domain in [('routes', domains['tower']), ('floors', range(1, 21)), ('gates', domains['gate'])]:
        keys(doc['tower'][name], domain)
    for key, row in doc['story'].items():
        frame = doc['arenas']['story'][key]
        if row.get('background', frame) != frame or row['xp'] != doc['rewards']['story'][key]['xp']:
            raise ValueError('combat_data: metadata de Historia contradictoria')
    for group, mode, count in [('floors', 'tower', 3), ('gates', 'gate', 1)]:
        for key, row in doc['tower'][group].items():
            if len(row['waves']) != count or row['xp'] != doc['rewards'][mode][key]['xp']:
                raise ValueError('combat_data: ficha de Torre contradictoria')
            for slot in (v for wave in row['waves'] for v in wave):
                if isinstance(slot, dict) and (mode == 'gate' or slot['bank'] not in ('normal', 'high')):
                    raise ValueError('combat_data: banco incompatible con Torre')
    for banks in doc['tower']['routes'].values():
        for limits in banks.values():
            if any(not 1 <= lo <= hi <= 51 for lo, hi in limits):
                raise ValueError('combat_data: rango de banco invalido')
    return doc


def read_writes(swf, ffdec, jjs, scratch):
    here = Path(__file__).resolve().parent
    cmd = nashorn(ffdec, jjs) + [str(here / 'ffdec.js'), '--', str(swf), str(scratch), '_', 'combat_data',
                                 str(here / 'combat_data.js')]
    return json.loads(subprocess.run(cmd, check=True, stdout=subprocess.PIPE).stdout)


def export_combat_data(swf, ffdec, jjs, scratch, stage, checksum, audited):
    if not audited:
        raise ValueError('combat_data requiere el SHA-256 auditado')
    try:
        doc = project(read_writes(swf, ffdec, jjs, scratch), checksum)
    except (KeyError, IndexError, TypeError):
        raise ValueError('combat_data: lectura de asignaciones incompleta o incompatible') from None
    validate(doc, checksum)
    (stage / INDEX).parent.mkdir()
    write_json(stage / INDEX, doc)
    return {'index': INDEX}


def verify_bundle_combat_data(root):
    root = root.resolve(strict=True)
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    if 'combat_data' in manifest['modules']:
        path = root / manifest['modules']['combat_data']['index']
        require_local(path, root)
        return validate(read_json(path), manifest['source_swf_sha256'])
