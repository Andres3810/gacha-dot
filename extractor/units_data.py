"""Read the audited unit defaults, XP boundaries and material prices without executing ABC."""

import json
import subprocess
from pathlib import Path

from jsonschema import ValidationError

from bundle import require_local
from timelines import nashorn, read_json, schema_check, write_json


INDEX = 'units_data/index.json'


def read_facts(swf, ffdec, jjs, scratch):
    here = Path(__file__).resolve().parent
    args = [str(here / 'ffdec.js'), '--', str(swf), str(scratch), '_', 'units_data', str(here / 'units_data.js')]
    return json.loads(subprocess.run(nashorn(ffdec, jjs) + args, check=True, stdout=subprocess.PIPE).stdout)


def project(raw, checksum):
    def ordered(rows, keys):
        keys = list(map(str, keys))
        if set(keys) != rows.keys():
            raise ValueError('units_data: selectores incompletos o inesperados')
        return [rows[k] for k in keys]

    def price(row):
        a, b, c, gold = ordered(row, (1, 2, 3, 'gold'))
        return {'materials': [a, b, c], 'gold': gold}

    defaults = raw['defaults'].copy()
    initial = {key: [defaults.pop(f'{prefix}{i}') for i in range(1, count + 1)]
               for key, prefix, count in [('copies', 'c', 277), ('xp', 'xp', 277), ('active', 'sk', 277),
                                           ('passive', 'pa', 277), ('stock', 'p', 150)]}
    for key, prefix, count, width in [('parties', 'unit', 10, 7), ('pet_parties', 'pet', 6, 10)]:
        initial[key] = [[defaults.pop(f'{prefix}{s}x{t}') for s in range(1, width + 1)] for t in range(1, count + 1)]
    initial.update(party=defaults.pop('party'), pet_party=defaults.pop('petparty'))
    if defaults:
        raise ValueError('units_data: defaults fuera del dominio')
    levels = [dict(start=r['xphigh'], width=r['xpneed']) for r in ordered(raw['levels'], range(1, 101))]
    prices = raw['prices']
    skills = {key: [price(r) for r in ordered(prices[prefix], range(1, 6))]
              for key, prefix in [('active', 'sk'), ('passive', 'pa')]}
    limits = sorted(map(int, prices['awaken']))
    destinations = [*ordered(raw['awakenXp'], limits[:-1]), None]
    awaken = [dict(level=level, cap_xp=cap, next_xp=dest, **price(prices['awaken'][str(level)]))
              for level, cap, dest in zip(limits, raw['caps'], destinations, strict=True)]
    return dict(schema_version=1, source_swf_sha256=checksum, initial=initial, levels=levels, skills=skills,
                enhance=dict(xp=ordered(raw['gains'], (1, 2, 3)), gold_each=raw['gold'], max_items=raw['batch']),
                awaken=awaken)


def validate(doc, checksum):
    try:
        schema_check(doc, 'units-data.schema.json')
    except ValidationError as exc:
        raise ValueError(f'units_data: estructura invalida en {exc.json_path}') from None
    if doc['source_swf_sha256'] != checksum:
        raise ValueError('units_data: origen distinto del bundle')
    levels = doc['levels']
    if levels[0]['start'] != 0 or any(a['start'] + a['width'] != b['start'] for a, b in zip(levels, levels[1:])):
        raise ValueError('units_data: curva XP discontinua')
    limits = [r['level'] for r in doc['awaken']]
    if limits != sorted(set(limits)) or limits[-1] != len(levels):
        raise ValueError('units_data: tramos de despertar incompatibles')
    for r in doc['awaken']:
        i = r['level']
        if r['cap_xp'] != levels[i-1]['start'] or r['next_xp'] != (levels[i]['start'] if i < len(levels) else None):
            raise ValueError('units_data: tope o salto incompatible con XP')
    profile = doc['initial']
    for key, stock, threshold in [('parties', 'copies', 0), ('pet_parties', 'stock', 1)]:
        for team in profile[key]:
            ids = [i for i in team if i]
            if not team[0] or len(ids) != len(set(ids)) or any(profile[stock][i-1] < threshold for i in ids):
                raise ValueError(f'units_data: formacion inicial incompatible en {key}')
    return doc


def export_units_data(swf, ffdec, jjs, scratch, stage, checksum, audited):
    if not audited:
        raise ValueError('units_data requiere el SHA-256 auditado')
    try:
        doc = project(read_facts(swf, ffdec, jjs, scratch), checksum)
    except (KeyError, IndexError, TypeError) as exc:
        raise ValueError('units_data: asignaciones ABC incompletas') from exc
    validate(doc, checksum)
    (stage / INDEX).parent.mkdir()
    write_json(stage / INDEX, doc)
    return {'index': INDEX}


def verify_bundle_units_data(root):
    root = root.resolve(strict=True)
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    if 'units_data' in manifest['modules']:
        path = root / manifest['modules']['units_data']['index']
        require_local(path, root)
        return validate(read_json(path), manifest['source_swf_sha256'])
