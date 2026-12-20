"""Read audited first-game character/object records and reachable Club Presets; never log private data."""

import json
import re
import subprocess
from pathlib import Path

from jsonschema import ValidationError

from bundle import require_local
from timelines import nashorn, read_json, schema_check, write_json


INDEX = 'presets/initial_slots.json'
CATALOG = 'presets/catalog.json'
OBJECTS = 'presets/objects.json'
OBJECT_FIELDS = {'objectx': 'modelo', 'objecttintx': 'intensidad del tinte', 'objectyx': 'desplazamiento Y',
                 'objectoutlinex': 'contorno', 'objectshadowx': 'sombra', 'objecttintcolorx': 'RGB del tinte',
                 **{f'objectcolor{i}x': f'color {i}' for i in range(1, 5)}}
ASSIGNED_HEAD = '1'  # Initial assignment in every slot; the offline importer writes [20] elsewhere.
INT32 = re.compile(r'[+-]?[0-9]{1,10}')
DECIMAL = re.compile(r'0|-?[1-9][0-9]{0,9}')
RGB = re.compile(r'[0-9A-Fa-f]{6}')


def slot_records(records, *, offline):
    if not isinstance(records, list) or len(records) != 10:
        raise ValueError('presets: se requieren diez slots en orden')
    result = []
    for slot, record in enumerate(records, 1):
        if not isinstance(record, str) or record.count('|') != 444:
            raise ValueError(f'presets: slot {slot}, se esperaban 445 tokens')
        tokens = record.split('|')
        for i, token in enumerate(tokens):
            where = f'presets: slot {slot}, [{i}]'
            if i < 10:
                if '¦' in token:
                    raise ValueError(f'{where}: delimitador de sesion en texto')
            elif i < 279:
                if not INT32.fullmatch(token) or not -(2**31) <= int(token) < 2**31:
                    raise ValueError(f'{where}: se esperaba un entero int32 decimal')
                canonical = str(int(token))
                if offline:
                    tokens[i] = ASSIGNED_HEAD if i == 20 else canonical
                elif token != canonical:
                    raise ValueError(f'{where}: entero no canonico')
                elif i == 20 and token != ASSIGNED_HEAD:
                    raise ValueError(f'{where}: orden de cabeza distinto de la asignacion')
            else:
                digits = token if offline else token[2:]
                if not RGB.fullmatch(digits) or (not offline and not token.startswith('0x')):
                    raise ValueError(f'{where}: RGB invalido para el formato de {"codigo" if offline else "guardado"}')
                if offline:
                    tokens[i] = '0x' + digits
        result.append('|'.join(tokens))
    return result


def check_catalog_code(code, club, pick, *, from_pool):
    where = f'presets: club {club}, pick {pick}'
    if not isinstance(code, str) or code.count('|') != 444:
        raise ValueError(f'{where}: se esperaban 445 tokens')
    tokens = code.split('|')
    usable = True
    for i, token in enumerate(tokens):
        if i < 10:
            valid = '¦' not in token
        elif i < 279:
            valid = DECIMAL.fullmatch(token) and -(2**31) <= int(token) < 2**31
        else:
            valid = RGB.fullmatch(token)
            # One confirmed malformed RGB in the audited dispatcher. Keep the position, not a repaired code.
            if (not valid and from_pool and (club, pick, i) == (1, 67, 402) and
                    token.startswith(' ') and RGB.fullmatch(token[1:])):
                usable = False
                continue
        if not valid:
            raise ValueError(f'{where}, [{i}]: token de codigo invalido')
    return usable


def check_clubs(clubs, *, from_pool=False):
    if not isinstance(clubs, list) or len(clubs) != 40:
        raise ValueError('presets: se requieren 40 clubes')
    for club_id, club in enumerate(clubs, 1):
        if (not isinstance(club, dict) or type(club.get('id')) is not int or club['id'] != club_id or
                (from_pool and not club.get('name'))):
            raise ValueError(f'presets: club {club_id} ausente, sin etiqueta verificada o desordenado')
        entries = club.get('entries')
        if not isinstance(entries, list) or len(entries) != (80 if club_id == 1 else 10):
            raise ValueError(f'presets: numero de picks incorrecto para club {club_id}')
        for pick, entry in enumerate(entries, 1):
            if not isinstance(entry, dict) or type(entry.get('pick')) is not int or entry['pick'] != pick:
                raise ValueError(f'presets: club {club_id}, pick {pick} ausente o desordenado')
            if (club_id, pick) == (1, 1):
                if entry != {'pick': 1, 'status': 'randomizer'}:
                    raise ValueError('presets: falta el aleatorizador en su posicion')
            elif 'code' in entry:
                if not check_catalog_code(entry['code'], club_id, pick, from_pool=from_pool):
                    entries[pick-1] = {'pick': pick, 'status': 'NO VERIFICADO'}
            elif from_pool or entry != {'pick': pick, 'status': 'NO VERIFICADO'}:
                raise ValueError(f'presets: club {club_id}, pick {pick} sin codigo o estado reconocido')


def object_records(writes):
    rows = [{} for _ in range(30)]
    for slot, field, value in writes:
        if type(slot) is not int or not 1 <= slot <= len(rows) or field not in OBJECT_FIELDS:
            raise ValueError('presets: destino de inicializacion de objeto desconocido')
        key = OBJECT_FIELDS[field]
        if key in rows[slot-1]:
            raise ValueError(f'presets: objeto {slot}, asignacion duplicada de {key}')
        rows[slot-1][key] = value
    for slot, row in enumerate(rows, 1):
        if len(row) != len(OBJECT_FIELDS):
            raise ValueError(f'presets: objeto {slot} sin inicializacion completa')
    return rows


def export_presets(swf, ffdec, jjs, scratch, stage, checksum, audited):
    if not audited:
        raise ValueError('presets requiere el SHA-256 auditado')
    reader = nashorn(ffdec, jjs) + [str(Path(__file__).with_name('ffdec.js')), '--', str(swf), str(scratch), '_', 'presets']
    data = json.loads(subprocess.run(reader, check=True, stdout=subprocess.PIPE).stdout)
    slots = slot_records(data['initial'], offline=True)
    check_clubs(data['clubs'], from_pool=True)
    path = stage / INDEX
    path.parent.mkdir()
    write_json(path, {'schema_version': 1, 'source_swf_sha256': checksum, 'slots': slots})
    write_json(stage / CATALOG, {'schema_version': 1, 'source_swf_sha256': checksum, 'clubs': data['clubs']})
    write_json(stage / OBJECTS, {'schema_version': 1, 'source_swf_sha256': checksum, 'objects': object_records(data['objectWrites'])})
    return {'index': INDEX, 'catalog': CATALOG, 'objects': OBJECTS}


def read_declared(root, relative_path, checksum, label):
    path = root / relative_path
    if not path.is_file():
        raise ValueError(f'presets: {label} anunciado ausente o no regular')
    require_local(path, root)
    try:
        doc = read_json(path)
    except ValueError:
        raise ValueError(f'presets: {label} JSON ilegible') from None
    if not isinstance(doc, dict) or doc.get('source_swf_sha256') != checksum:
        raise ValueError(f'presets: {label} sin origen o de otro SWF')
    return doc


def verify_bundle_presets(root):
    root = root.resolve(strict=True)
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    entry = manifest['modules'].get('presets')
    if entry is None:
        return None
    checksum = manifest['source_swf_sha256']
    index = read_declared(root, entry['index'], checksum, 'indice')
    slot_records(index.get('slots'), offline=False)
    try:
        schema_check(index, 'initial-slots.schema.json')
        if 'catalog' in entry:
            catalog = read_declared(root, entry['catalog'], checksum, 'catalogo')
            check_clubs(catalog.get('clubs'))
            schema_check(catalog, 'preset-catalog.schema.json')
        if 'objects' in entry:
            objects = read_declared(root, entry['objects'], checksum, 'objetos')
            schema_check(objects, 'preset-objects.schema.json')
    except ValidationError:
        # jsonschema's default message can contain the complete instance.
        raise ValueError('presets: version o estructura de indice/catalogo/objetos invalida') from None
    return index
