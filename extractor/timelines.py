"""Effective direct children at each ShowFrame, in local depth order."""

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from jsonschema import Draft202012Validator

from apk import SPEC, digest


def read_json(path):
    with path.open(encoding='utf-8') as f:
        return json.load(f)


def write_json(path, document):
    with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=path.parent, delete=False) as f:
        tmp = Path(f.name)
        try:
            json.dump(document, f, separators=(',', ':'), allow_nan=False, ensure_ascii=False)
            f.write('\n')
        except BaseException:
            f.close()
            tmp.unlink()
            raise
    tmp.replace(path)


def schema_check(document, name):
    schema = read_json(SPEC / name)
    Draft202012Validator.check_schema(schema)
    Draft202012Validator(schema).validate(document)


def read_tree_v2(path):
    tree = read_json(path)
    schema_check(tree, 'layer-tree.schema.v2.json')
    return tree


def ffdec_home():
    programs = os.environ.get('ProgramFiles(x86)') or os.environ.get('ProgramFiles')
    return os.environ.get('FFDEC_HOME') or (Path(programs) / 'FFDec' if programs else None)


def nashorn(ffdec, jjs=None):
    if not ffdec:
        raise ValueError('Indicar la instalacion de FFDec con FFDEC_HOME o --ffdec')
    jar = Path(ffdec) / 'ffdec.jar'
    java_home = os.environ.get('JAVA_HOME')
    candidates = [jjs, shutil.which('jjs')]
    if java_home:
        candidates.append(Path(java_home) / 'bin' / 'jjs.exe')
    if os.name == 'nt':
        candidates.extend(Path(os.environ['ProgramFiles']).glob('Java/*/bin/jjs.exe'))
    runner = next((str(p) for p in candidates if p and Path(p).is_file()), None)
    if not runner or not jar.is_file():
        raise ValueError('Se requiere ffdec.jar y jjs (Java 8); indicar --ffdec y --jjs')
    return [runner, '-J-Xmx620m', '-J-Djava.awt.headless=true', '-cp', str(jar.resolve())]


def scan(swf, ffdec, scratch, root='chara', jjs=None, *, leaf_ids=None, root_ids=None):
    adapter = Path(__file__).with_name('ffdec.js')
    args = [str(adapter), '--', str(swf), str(scratch), root]
    if leaf_ids is not None or root_ids is not None:
        if leaf_ids is not None and root_ids is not None:
            raise ValueError('No mezclar seleccion de hojas y raices')
        selection = scratch.with_suffix('.ids.json')
        write_json(selection, sorted(leaf_ids if root_ids is None else root_ids))
        args.extend(['leaves' if root_ids is None else 'roots', str(selection)])
    try:
        subprocess.run(nashorn(ffdec, jjs) + args, check=True, stderr=subprocess.PIPE, text=True)
    except subprocess.CalledProcessError as exc:
        raise ValueError(f'FFDec: {exc.stderr.strip() or exc}') from exc
    with scratch.open(encoding='utf-8') as f:
        root_id = json.loads(next(f))['root']
        dictionary = {}
        for line in f:
            row = json.loads(line)
            if row['id'] in dictionary:
                raise ValueError(f'Duplicate ID: {row["id"]}')
            dictionary[row['id']] = row
    return root_id, dictionary


IDENTITY = dict(zip(('a', 'b', 'c', 'd', 'tx', 'ty'), (1, 0, 0, 1, 0, 0)))
UNTINTED = {'multipliers': [1, 1, 1, 1], 'offsets': [0, 0, 0, 0]}
AUTHOR_DEFAULTS = {'visible': None, 'ratio': None, 'isImage': False}


def replay(row, definitions, checksum, *, v2=False):
    parent = row['id']
    active, labels, frames = {}, [], []
    for e in row['events']:
        op, depth = e['op'], e.get('depth')
        where = f'SWF={checksum} parent={parent} frame={len(frames)+1} depth={depth}'
        if op == 'place':
            if e['move'] != (depth in active):
                raise ValueError(f'{where}: inconsistent move/placement')
            p = active[depth].copy() if e['move'] else {
                'depth': depth, 'instanceName': None, 'clipDepth': None,
                'matrix': IDENTITY, 'colorTransform': UNTINTED,
            }
            if 'id' in e:
                p['symbolId'] = e['id']
            if v2:
                # A replacement inherits v1 geometry, not the retired instance's v2 state.
                if not e['move'] or 'id' in e:
                    p.update(AUTHOR_DEFAULTS)
                for key in AUTHOR_DEFAULTS:
                    if key in e:
                        p[key] = e[key]
            if p.get('symbolId') not in definitions:
                raise ValueError(f'{where}: missing symbol {p.get("symbolId")}')
            if 'm' in e:
                p['matrix'] = dict(zip(IDENTITY, e['m'], strict=True))
            if 'c' in e:
                p['colorTransform'] = dict(zip(('multipliers', 'offsets'), e['c'], strict=True))
            if 'name' in e:
                p['instanceName'] = e['name']
            if 'clip' in e:
                p['clipDepth'] = e['clip']
            if p['clipDepth'] is not None and p['clipDepth'] <= depth:
                raise ValueError(f'{where}: invalid clipDepth={p["clipDepth"]}')
            active[depth] = p
        elif op == 'remove':
            if depth not in active or ('id' in e and e['id'] != active[depth]['symbolId']):
                raise ValueError(f'{where}: unresolved removal')
            del active[depth]
        elif op == 'label':
            labels.append(e['name'])
        elif op == 'show':
            frames.append({'number': len(frames)+1, 'labels': labels,
                           'placements': [active[d] for d in sorted(active)]})
            labels = []
        else:
            raise ValueError(f'{where}: unknown event {op}')
    if labels or len(frames) != row['count']:
        raise ValueError(f'SWF={checksum} parent={parent} frame={len(frames)+1} depth=n/a: ShowFrame count/labels')
    return {'symbolId': parent, 'className': row['name'], 'frames': frames}


def build_tree(root, definitions, checksum, *, v2=False):
    pending, visited, timelines = [root], set(), []
    while pending:
        id_ = pending.pop()
        if id_ in visited:
            continue
        visited.add(id_)
        if definitions[id_]['kind'] == 'DefineSprite':
            timeline = replay(definitions[id_], definitions, checksum, v2=v2)
            timelines.append(timeline)
            pending.extend(p['symbolId'] for f in timeline['frames'] for p in f['placements'])
    return {'schemaVersion': 2 if v2 else 1, 'swfSha256': checksum, 'rootSymbolId': root,
            'timelines': sorted(timelines, key=lambda t: t['symbolId'])}


def stage_tree(swf, ffdec, jjs=None):
    checksum = digest(swf)
    output = swf.parent
    if checksum != (output / 'swf-hash.txt').read_text(encoding='ascii').strip():
        raise ValueError('El SWF difiere de swf-hash.txt')
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        root, definitions = scan(swf, ffdec, Path(tmp) / 'tags', jjs=jjs)
    tree = build_tree(root, definitions, checksum)
    schema_check(tree, 'layer-tree.schema.json')
    write_json(output / 'timelines.json', tree)
    tree_v2 = build_tree(root, definitions, checksum, v2=True)
    schema_check(tree_v2, 'layer-tree.schema.v2.json')
    write_json(output / 'timelines-v2.json', tree_v2)
    return tree, definitions
