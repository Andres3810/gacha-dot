"""Regenerate the exportable (preloaded GDScript) 28001 control table. No assets required."""

import argparse
import csv
import itertools
import json
import re
from pathlib import Path


HERE = Path(__file__).resolve().parents[1]
SPEC = HERE.parents[1] / 'spec'
OUTPUT = HERE / 'control_table.gd'


def numbers(value):
    return list(map(int, re.findall(r'\d+', value)))


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))


def project():
    with (SPEC / 'ui-customizer.tsv').open(encoding='utf-8', newline='') as f:
        rows = list(csv.DictReader(f, delimiter='\t'))
    doc = (SPEC / 'ui-customizer.md').read_text(encoding='utf-8')
    sections = {int(start): (int(end or start), int(page), int(count), title)
                for start, end, page, count, title in re.findall(
        r'^\| (\d+)(?:–(\d+))? \| (\d+) \| (\d+) \| ([^|]+?) \|', doc, re.M)}
    assert len(sections) == 26 and list(sections.values())[-1][0] == 112
    assert len(rows) == 1001 and sum(i[2] for i in sections.values()) == 693
    out = ['# Generado desde spec/ui-customizer.tsv y .md con tests/project_controls.py.',
           'extends RefCounted', '', 'const SECTIONS := {']
    for start, data in sections.items():
        out.append(f'\t{start}: {compact(data)},')
    out += ['}', '', '# Por registro: nombre de receptor, ruta física de [id, depth], variantes.',
            '# Por variante: clave, control, acción, propietario, al pulsar, al aplicar, puerta.',
            'const RECORDS := {']
    for frame, group in itertools.groupby(rows, lambda r: int(r['frame_alta'])):
        out.append(f'\t{frame}: [')
        groups = [(int(k), list(g)) for k, g in itertools.groupby(group, lambda r: r['registro'])]
        assert [k for k, g in groups] == list(range(1, sections[frame][2]+1))
        for _, variants in groups:
            r = variants[0]
            route = []
            for ids, depths in [('CharacterID_ruta_receptora', 'depth_ruta_receptora'),
                                ('CharacterID_ruta_interna', 'depth_ruta_interna')]:
                # Use the verified hit leaf, or the fixed shape when no exclusive hit is evidenced.
                route += list(zip(numbers(r[ids].partition(';')[0]), numbers(r[depths].partition(';')[0]), strict=True))
            actions = [[x['variante'], x['control'], x['acción'], x['propietario'],
                        numbers(x['escribe_al_pulsar']), numbers(x['escribe_al_aplicar']),
                        [int(n) for n in re.findall(r'\[(\d+)\]', x['puerta_de_entrada'])]
                        if x['puerta_de_entrada'] != 'modo edición' else 'editar'] for x in variants]
            out.append('\t\t' + compact([r['instancia_receptora'], route, actions]) + ',')
        out.append('\t],')
    mapping = (SPEC / 'character-mapping.md').read_text(encoding='utf-8')
    paths = {}
    for index, path in re.findall(r'^\| \[(\d+)\] `[^`]+` \| `[^`]+` \| `(char\.[^`]+)` \|', mapping, re.M):
        paths.setdefault(int(index), []).append(path)
    out += ['}', '', '# Rutas de los selectores corporales, no rutas del sistema de archivos.',
            'const SELECTORS := {']
    used = {numbers(x['escribe_al_aplicar'])[0] for x in rows
            if x['acción'].startswith('galería ') and numbers(x['escribe_al_aplicar'])}
    assert used <= paths.keys()
    for i in sorted(used):
        out.append(f'\t{i}: {compact(paths[i])},')
    return '\n'.join(out + ['}', ''])


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--check', action='store_true')
    if cli.parse_args().check:
        if OUTPUT.read_text(encoding='utf-8') != project():
            raise SystemExit('La proyección ya no coincide con la especificación.')
    else:
        OUTPUT.write_text(project(), encoding='utf-8', newline='\n')
