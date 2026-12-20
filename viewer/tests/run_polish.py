"""Run the Windows Godot test matrix and pre-release regression checks.

Use --only CASE [...] for diagnosis, --review NEW_EXTERNAL_DIR to inspect
captures before removing them. With no switches every case is disposable.
"""
from pathlib import Path
import re
import shutil
import struct

import run_studio_export as prior

SIZES = prior.qa.SIZES


def cases():
    yield from prior.cases()
    for lane in prior.qa.h.COUNTS:
        gl, native = lane.startswith('gl'), lane.endswith('1')
        if native:
            args = ['--script', 'res://tests/preset_resolution.gd', '--', '--external-bundle', 'EXTRA']
            yield 'polish', lane, 'preset-resolution-'+lane, args + (['--capture-dir','CAP'] if gl else [])
        for size in SIZES if gl and native else ('1280x720',):
            for lang in ('en','es') if gl and native else ('en',):
                for script in ('botnav_routes_gdext', 'sandbox_mode', 'visible_ui', 'long_clip_gdext'):
                    name = f'{script}-{lane}-{lang}-{size}'
                    if script == 'long_clip_gdext':
                        mode = 'no-dll' if not native else 'visual' if gl else 'ui'
                        args = [mode, lang, size, 'EXTRA']
                    else:
                        args = ['--language',lang] + (['--external-bundle','EXTRA'] if native else ['--without-dll'])
                        if gl and native and script in ('sandbox_mode','visible_ui'):
                            args += ['--captures'] + (['CAP'] if script=='sandbox_mode' else [])
                    yield 'polish',lane,name,prior.qa.suite(script,*args,size=size)


def evidence(case, folder, review, lines):
    _, lane, name, args = case
    native_gl = lane == 'gl1'
    script = Path(args[args.index('--script')+1]).stem
    expected = {}
    if script == 'preset_resolution':
        marker = r'preset_resolution.gd: 0 fallo\(s\), 0 -> 0 huérfanos'
        if native_gl:
            expected = {f'{size}-{lang}-{state}':size for size in SIZES for lang in ('en','es') for state in ('page','clubs')}
    else:
        size = args[args.index('--resolution')+1]; lang = name.split('-')[-2]
        if script == 'botnav_routes_gdext':
            marker = rf'BOTNAV failures=0 captures={8 if native_gl else 0} orphans=0->0'
            if native_gl: expected = {f'{lang}-{size}-{s}':size for s in ('mini-games','battle','gacha','units','studio','studio-hide-ui','options','home')}
        elif script == 'sandbox_mode':
            marker = rf'SANDBOX failures=0 captures={5 if native_gl else 0} orphans=0->0'
            if native_gl: expected = {f'sandbox-{lang}-{size}-{s}':size for s in ('advanced-off','advanced-on','balance','units-team','gacha-x40')}
        elif script == 'visible_ui':
            marker = rf'VISIBLE_UI failures=0 locale={lang} screens=[1-9]\d+ orphans=0->0'
            if native_gl: expected = {f'{lang}-{size}-{s}':size for s in ('home','news','options')}
        else:
            marker = r'ANIMATOR failures=0 orphans=0->0'
            if lane=='h1' and not any(line.startswith('LONG_CLIP_REOPEN_OK ') for line in lines): return ['Missing cross-process witness']
            if native_gl: expected = {'timeline-late':size,'studio-late':size,'oc-late':'1000x1000','stage-late':'900x500'}
    if not any(re.fullmatch(marker,line) for line in lines): return ['Missing completion witness: '+marker]
    shots = {p.stem:p for p in (folder/'cap').glob('*.png')}
    if shots.keys()!=expected.keys(): return ['Unexpected capture set: '+str(shots.keys() ^ expected.keys())]
    for key, size in expected.items():
        with shots[key].open('rb') as f: header = f.read(24)
        if header[:8]!=b'\x89PNG\r\n\x1a\n' or len(header)!=24 or struct.unpack('>II',header[16:])!=tuple(map(int,size.split('x'))): return ['Wrong PNG geometry: '+key]
    if expected and review: shutil.copytree(folder/'cap',review/name)
    return []


if __name__ == '__main__': raise SystemExit(prior.main(cases,evidence,__doc__))
