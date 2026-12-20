"""Local projection of the audited draw branches. No unit catalogue or authored text."""

import json
import subprocess
from pathlib import Path

from jsonschema import ValidationError

from bundle import require_local
from timelines import nashorn, read_json, schema_check, write_json


INDEX = 'gacha_data/index.json'
ELEMENTS = ('water', 'wind', 'fire', 'light', 'dark')
SPECIAL = ('corrupt', 'dj')


def intervals(predicates, denominator):
    """Keep a lower guard paired with its upper guard; reject holes and overlaps."""
    ends, lower, next_value = [], None, 1
    for side, value in predicates:
        if not 1 <= value <= denominator:
            raise ValueError('gacha_data: limite de sorteo fuera de dominio')
        if side == 'lo' and lower is None and value == next_value:
            lower = value
        elif value >= next_value and ((side == 'hi' and lower is not None) or
                                      (side == 'first' and next_value == 1 and lower is None)):
            ends.append(value)
            lower, next_value = None, value + 1
        else:
            raise ValueError('gacha_data: hueco o solapamiento en tasas')
    if lower is None:
        raise ValueError('gacha_data: falta la ultima rama abierta')
    return [*ends, denominator]


def project(raw, checksum):
    pools, offers, banners = {}, {}, []
    keys = {**{f'maxgacha{x}': x for x in (*ELEMENTS, *SPECIAL)}, 'maxpet': 'pet', 'maxlpet': 'rare_pet'}
    if raw['starts'].keys() != keys.keys() or raw['widths'].keys() != keys.keys():
        raise ValueError('gacha_data: bancos incompletos')
    for k, key in keys.items():
        pools[key] = dict(kind='pet' if key.endswith('pet') else 'unit', first=raw['starts'][k], count=raw['widths'][k])
    for tier in range(3):
        pools[f'material_{tier+1}'] = dict(kind='material', first=tier*3+1, count=3)
    pools['ticket'] = dict(kind='ticket', fixed=1)
    for key, row in raw['offers'].items():
        mode = int(key)
        currency = 'o1' if mode in (1, 2, 3, 6, 7, 8) else 'o3' if mode in (4, 5) else 'o2'
        count = row['gachagopulls']
        if (row.keys() != ({currency, 'gachagopulls', 'o5'} if mode < 9 else {currency, 'gachagopulls'}) or
                row.get('o5', count) != count):
            raise ValueError('gacha_data: cargo o contador incompatible')
        offers[mode] = dict(mode=mode, pulls=count, currency={'o1': 'gems', 'o2': 'gold', 'o3': 'tickets'}[currency],
                            cost=row[currency], counter=row.get('o5', 0))
    if set(offers) != set(range(1, 12)) or set(raw['pages']) != set(map(str, range(1, 19))):
        raise ValueError('gacha_data: faltan selectores de pago o banner')
    rolls = raw['rolls']
    if set(rolls) != {'gpull1', 'gpull2', 'gpull3', 'gpull4'} or any(r['denominator'] != 1000 for r in rolls.values()):
        raise ValueError('gacha_data: dominio RNG incompatible')
    predicates = rolls['gpull3']['bounds']
    starts = [i for i, (side, _) in enumerate(predicates) if side == 'first']
    if len(starts) != 2 or starts[0] != 0:
        raise ValueError('gacha_data: no se distinguen las dos familias de rate-up')
    cuts = {k: intervals(r['bounds'], 1000) for k, r in rolls.items() if k != 'gpull3'}
    cuts['elemental'] = intervals(predicates[:starts[1]], 1000)
    cuts['featured'] = intervals(predicates[starts[1]:], 1000)
    for page in range(1, 19):
        row = raw['pages'][str(page)]
        if row.keys() != {'featurednum', *(f'fc{i}' for i in range(1, 6))} or not 0 <= row['featurednum'] <= 5:
            raise ValueError('gacha_data: vista previa incompleta')
        preview = [row[f'fc{i+1}'] for i in range(row['featurednum'])]
        if page == 1:
            family, mode, end, targets = 'standard', (1, 2, 3), cuts['gpull1'], [('pet',), ('rare_pet',), ELEMENTS, SPECIAL]
        elif page == 7:
            family, mode, end, targets = 'ticket', (4, 5), cuts['gpull2'], [ELEMENTS, SPECIAL]
        elif page == 8:
            family, mode, end = 'gold', (9, 10, 11), cuts['gpull4']
            targets = [(f'material_{i}',) for i in (1, 2, 3)] + [('ticket',)]
        else:
            family = 'elemental' if page <= 6 else 'featured'
            mode, end = (6, 7, 8), cuts[family]
            fixed = f'featured_{page}_first'
            pools[fixed] = dict(kind='unit', fixed=row['fc1'])
            if family == 'elemental':
                focus = ELEMENTS[page-2]
            else:
                focus = f'featured_{page}_three'
                pools[focus] = dict(kind='unit', choices=[row[f'fc{i}'] for i in (2, 3, 4)])
            targets = [('pet',), ('rare_pet',), ELEMENTS, (focus,), (fixed,), SPECIAL]
        banners.append(dict(page=page, family=family, preview=preview, offers=[offers[i] for i in mode],
                            bands=[dict(through=hi, pools=list(group)) for hi, group in zip(end, targets, strict=True)]))
    return dict(schema_version=1, source_swf_sha256=checksum, denominator=1000, pools=pools, banners=banners,
                overflow_gold={kind: raw['overflow'][f'gachagold{i}'] for i, kind in enumerate(('pet', 'rare_pet', 'unit'), 1)})


def validate(doc, checksum):
    try:
        schema_check(doc, 'gacha-data.schema.json')
    except ValidationError as exc:
        raise ValueError(f'gacha_data: estructura invalida en {exc.json_path}') from None
    if doc['source_swf_sha256'] != checksum or [b['page'] for b in doc['banners']] != list(range(1, 19)):
        raise ValueError('gacha_data: paginas u origen incompatibles')
    refs = set()
    families = ['standard', *(['elemental'] * 5), 'ticket', 'gold', *(['featured'] * 10)]
    modes = {'standard': [1, 2, 3], 'elemental': [6, 7, 8], 'ticket': [4, 5], 'gold': [9, 10, 11], 'featured': [6, 7, 8]}
    for b, family in zip(doc['banners'], families, strict=True):
        ends = [r['through'] for r in b['bands']]
        if ends != sorted(set(ends)) or ends[-1] != doc['denominator']:
            raise ValueError('gacha_data: umbrales incompletos o desordenados')
        for r in b['bands']:
            refs.update(r['pools'])
        currency = {'ticket': 'tickets', 'gold': 'gold'}.get(family, 'gems')
        if (b['family'] != family or [o['mode'] for o in b['offers']] != modes[family] or
                [o['pulls'] for o in b['offers']] != [1, 10, 40][:len(b['offers'])] or
                any(o['currency'] != currency or o['counter'] != (0 if currency == 'gold' else o['pulls']) for o in b['offers'])):
            raise ValueError('gacha_data: ofertas incompatibles')
    if refs != doc['pools'].keys():
        raise ValueError('gacha_data: referencia a pool ausente o pool sin uso')
    for pool in doc['pools'].values():
        limit = {'unit': 277, 'pet': 150, 'material': 9, 'ticket': 1}[pool['kind']]
        hi = pool['first']+pool['count']-1 if 'first' in pool else pool['fixed'] if 'fixed' in pool else max(pool['choices'])
        if hi > limit:
            raise ValueError('gacha_data: ID de premio fuera de dominio')
    return doc


def read_facts(swf, ffdec, jjs, scratch):
    here = Path(__file__).resolve().parent
    cmd = nashorn(ffdec, jjs) + [str(here / 'ffdec.js'), '--', str(swf), str(scratch), '_', 'gacha_data', str(here / 'gacha_data.js')]
    return json.loads(subprocess.run(cmd, check=True, stdout=subprocess.PIPE).stdout)


def export_gacha_data(swf, ffdec, jjs, scratch, stage, checksum, audited):
    if not audited:
        raise ValueError('gacha_data requiere el SHA-256 auditado')
    try:
        doc = project(read_facts(swf, ffdec, jjs, scratch), checksum)
    except (KeyError, TypeError, IndexError) as exc:
        raise ValueError('gacha_data: asignaciones ABC incompletas') from exc
    validate(doc, checksum)
    (stage / INDEX).parent.mkdir()
    write_json(stage / INDEX, doc)
    return {'index': INDEX}


def verify_bundle_gacha_data(root):
    root = root.resolve(strict=True)
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    if 'gacha_data' in manifest['modules']:
        path = root / manifest['modules']['gacha_data']['index']
        require_local(path, root)
        return validate(read_json(path), manifest['source_swf_sha256'])
