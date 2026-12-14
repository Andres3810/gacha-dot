"""Project first-game reserve templates from literal SWF writes; never log private contents."""

import json
import subprocess
from pathlib import Path

from jsonschema import ValidationError

from bundle import require_local
from timelines import nashorn, read_json, schema_check, write_json


INDEX = 'extra_slots/index.json'


def read_writes(swf, ffdec, jjs, scratch):
    args = [str(Path(__file__).with_name('ffdec.js')), '--', str(swf), str(scratch), '_', 'extra_slots']
    return json.loads(subprocess.run(nashorn(ffdec, jjs) + args, check=True, stdout=subprocess.PIPE).stdout)


def project(writes, checksum):
    rows = {'extraname': {}, 'extraslot': {}}
    indices = {str(i) for i in range(1, 91)}
    for kind, key, text in writes:
        if kind not in rows or key not in indices or key in rows[kind] or not isinstance(text, str):
            raise ValueError('extra_slots: asignación inválida, fuera de rango o duplicada')
        rows[kind][key] = text
    if any(entries.keys() != indices for entries in rows.values()):
        raise ValueError('extra_slots: faltan asignaciones iniciales')
    names, tail = [], None
    for i in range(1, 91):
        k = str(i)
        name, separator, suffix = rows['extraslot'][k].partition('|')
        if not separator or name != rows['extraname'][k] or tail is not None and tail != suffix:
            raise ValueError(f'extra_slots: el nombre o la plantilla no coincide en la reserva {i}')
        names.append(name)
        tail = suffix
    return validate(dict(schema_version=1, source_swf_sha256=checksum, names=names, template_tail=tail), checksum)


def validate(doc, checksum):
    try:
        schema_check(doc, 'extra-slots.schema.json')
    except ValidationError as exc:
        raise ValueError(f'extra_slots: estructura inválida en {exc.json_path}') from None
    if doc['source_swf_sha256'] != checksum:
        raise ValueError('extra_slots: origen distinto del bundle')
    if any(not -(2**31) <= int(v) < 2**31 for v in doc['template_tail'].split('|')[9:278]):
        raise ValueError('extra_slots: entero fuera del rango int32')
    return doc


def export_extra_slots(swf, ffdec, jjs, scratch, stage, checksum, audited):
    if not audited:
        raise ValueError('extra_slots requiere el SHA-256 auditado')
    doc = project(read_writes(swf, ffdec, jjs, scratch), checksum)
    (stage / INDEX).parent.mkdir()
    write_json(stage / INDEX, doc)
    return {'index': INDEX}


def verify_bundle_extra_slots(root):
    root = root.resolve(strict=True)
    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    if 'extra_slots' in manifest['modules']:
        path = root / manifest['modules']['extra_slots']['index']
        require_local(path, root)
        return validate(read_json(path), manifest['source_swf_sha256'])
