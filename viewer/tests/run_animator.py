"""Godot 4.7.2: run the animation matrix and Animator tests on one immutable snapshot.

Prepare/cleanup as in run_anim.py. Use --only for diagnosis. Review the PNGs in
the printed private review directory before cleaning the marked snapshot root.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import uuid

import run_anim as prior

qa = prior.qa


def cases():
    yield from prior.cases()
    for lane in qa.h.COUNTS:
        modes = ['no-dll'] if lane.endswith('0') else ['synthetic', 'ui', 'crash'] if lane == 'h1' else ['synthetic', 'visual', 'bench']
        for mode in modes:
            for size in (qa.SIZES if mode == 'visual' else ('1280x720', '1920x1080') if mode == 'bench' else ('1280x720',)):
                for lang in (('en', 'es') if mode == 'visual' else ('en',)):
                    name = f'animator-{mode}-{lang}-{size}'
                    yield 'animator', lane, name, qa.suite('animator_gdext', mode, lang, size, 'EXTRA', size=size, fullscreen=size=='1920x1080')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=qa.qa.checked_root)
    parser.add_argument('--only', nargs='+')
    options = parser.parse_args()
    qa.checked_snapshot(options.root, 'final')
    batch = [c for c in cases() if not options.only or c[2] in options.only]
    if not batch or options.only and set(options.only)-{c[2] for c in batch}: parser.error('Unknown case')
    target = options.root / ('animator-' + uuid.uuid4().hex[:6]); target.mkdir()
    print(target, dict(Counter(c[1] for c in batch)), flush=True)

    def run(case):
        group, lane, name, args = case
        folder = target / ('.q612-' + uuid.uuid4().hex[:8]); folder.mkdir()
        env = qa.h.environment(folder)
        env.update(UNITS_QA_ROOT=str(folder), EXTRA_SLOTS_QA_ROOT=str(folder), CUSTOM_MEDIA_QA=str(folder))
        if 'bench' in args: env['MATRIX_BENCHMARK'] = '1'
        (folder/'.units-qa').touch(); (folder/'.mods-qa').touch()
        status, errors = qa.h.one(options.root,'final',lane,name,args,qa.qa.GODOT,folder,env,240,
                                  {'EXTRA': qa.qa.BUNDLES['EXTRA'] if group=='animator' else folder/'no-bundle'})
        metrics = []
        if status=='pass':
            if group in ('animation','animator'):
                lines = (folder/'child.out').read_text(encoding='utf-8').splitlines()
                marker = 'ANIMATOR' if group=='animator' else 'ANIM'
                if f'{marker} failures=0 orphans=0->0' not in lines: errors.append('Missing completion witness')
                if 'visual' in args:
                    errors += qa.qa.pngs(folder/'cap',args[args.index('--resolution')+1],7)
                    dest = target/'review'/name; dest.mkdir(parents=True)
                    for shot in (folder/'cap').glob('*.png'): shot.rename(dest/shot.name)
                if 'bench' in args:
                    metrics = [json.loads(s.removeprefix('ANIMATOR_BENCH ')) for s in lines if s.startswith('ANIMATOR_BENCH ')]
                    if [m.get('workload') for m in metrics]!=['6.14b','face+cutout'] or any(m['frames']<120 or m['low']<=0 for m in metrics): errors.append('Missing continuous playback sample')
            else: errors += qa.evidence(case,folder)[0]
        ok = status=='pass' and not errors
        if ok: qa.qa.remove_private(folder)
        return dict(lane=lane, case=name, ok=ok, errors=errors, metrics=metrics, directory=folder.name)

    count = 0
    with qa.h.lane_lock(True), (target/'results.jsonl').open('x',encoding='utf-8',buffering=1) as log:
        for graphical in (False,True):
            with ThreadPoolExecutor(1 if graphical else 3) as pool:
                for r in pool.map(run,[c for c in batch if c[1].startswith('gl')==graphical]):
                    log.write(json.dumps(r)+'\n'); count += int(r['ok'])
                    if not r['ok'] or r['metrics']: print(r,flush=True)
    print(f'{count}/{len(batch)}',flush=True); return int(count!=len(batch))


if __name__=='__main__': raise SystemExit(main())
