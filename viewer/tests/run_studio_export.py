"""Godot 4.7.2 / ANGLE: Animator regression matrix plus Studio playback and PNG export.

Use --review NEW_DIRECTORY outside the repository to keep the six sets of
screenshots for inspection. Without it all images disappear with their case.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
import json
from pathlib import Path
import shutil
import tempfile
from types import SimpleNamespace
from time import monotonic, sleep

import run_animator as prior

qa = prior.qa
DLL = 'c6f1b884329985ab163dd1bc94133cde6dde1b54eaf6577274bdabd9833266d4'
CLI = '6594db61ee661ae22d2ffbfc1e0f850408b4fe82b452b1fa84d7ad0078af2d42'


@contextmanager
def case_directory(root):
    temp = tempfile.TemporaryDirectory(prefix='q',dir=root)
    try:
        yield temp.name
    finally:
        # Closing a timed-out Windows job releases its inherited log handles asynchronously.
        deadline = monotonic() + 10
        while True:
            try:
                temp.cleanup()
                break
            except PermissionError as error:
                if error.winerror != 32 or monotonic() >= deadline: raise
                sleep(0.1)


def cases():
    yield from prior.cases()
    for lane in qa.h.COUNTS:
        modes = ['no-dll'] if lane.endswith('0') else ['crash'] if lane == 'h1' else ['visual', 'bench']
        for mode in modes:
            for size in (qa.SIZES if mode == 'visual' else ('1280x720', '1920x1080') if mode == 'bench' else ('1280x720',)):
                for lang in (('en', 'es') if mode == 'visual' else ('en',)):
                    name = f'studio-{mode}-{lang}-{size}'
                    yield 'studio', lane, name, qa.suite('studio_anim_export_gdext', mode, lang, size, 'EXTRA', size=size, fullscreen=size=='1920x1080')


def main(catalog=cases, extra_evidence=None, description=__doc__, scenario=None):
    p = argparse.ArgumentParser(description=description)
    p.add_argument('--only', nargs='+'); p.add_argument('--review', type=Path); opts = p.parse_args()
    batch = [c for c in catalog() if not opts.only or c[2] in opts.only]
    if not batch or opts.only and set(opts.only)-{c[2] for c in batch}: p.error('Unknown case')
    if opts.review:
        opts.review = opts.review.resolve()
        if opts.review.is_relative_to(qa.h.REPO): p.error('Keep captures outside the repository')
        opts.review.mkdir()
    # A short path also leaves room for Godot shader cache and child profiles.
    with tempfile.TemporaryDirectory(prefix='.sc', dir=qa.h.REPO.parent) as name:
        root = Path(name); qa.prepare(SimpleNamespace(op='prepare',root=root,dll_sha=DLL,cli_sha=CLI)); qa.checked_snapshot(root,'final')

        def run(case):
            group, lane, name, args = case
            with case_directory(root) as private:
                folder = Path(private); env = qa.h.environment(folder)
                env.update(UNITS_QA_ROOT=private, EXTRA_SLOTS_QA_ROOT=private, CUSTOM_MEDIA_QA=private)
                (folder/'.units-qa').touch(); (folder/'.mods-qa').touch()
                if 'bench' in args or name.startswith('cards-'): env['MATRIX_BENCHMARK']='1'
                if scenario:
                    errors = scenario(case,root,folder,env)
                    if errors is not None:
                        if errors: print(lane,name,errors,flush=True)
                        return not errors
                status, errors = qa.h.one(root,'final',lane,name,args,qa.qa.GODOT,folder,env,360 if group=='polish' else 240,
                                          {'EXTRA':qa.qa.BUNDLES['EXTRA'] if group in ('studio','animator','polish') else folder/'no-bundle'})
                output = folder/'child.out'; lines = output.read_text(encoding='utf-8',errors='replace').splitlines() if output.exists() else []
                if status=='pass':
                    if group=='polish': errors += extra_evidence(case, folder, opts.review, lines)
                    elif group in ('animation','animator','studio'):
                        marker = 'ANIM' if group=='animation' else 'ANIMATOR'
                        if f'{marker} failures=0 orphans=0->0' not in lines: errors.append('Missing completion witness')
                        if 'visual' in args:
                            size=args[args.index('--resolution')+1]
                            if group=='animator':
                                errors += qa.qa.pngs(folder/'cap',size,7)
                                if opts.review: shutil.copytree(folder/'cap',opts.review/name)
                            else:
                                shots=list((folder/'cap').glob('*.png'))
                                if {s.stem for s in shots}!={'assignment','clean','progress','oc-alpha','stage-alpha','stage-bg'}: errors.append('Incomplete visual set')
                                if opts.review: shutil.copytree(folder/'cap',opts.review/name)
                        if 'bench' in args:
                            marker='STUDIO_BENCH ' if group=='studio' else 'ANIMATOR_BENCH '
                            metrics=[json.loads(s[len(marker):]) for s in lines if s.startswith(marker)]
                            if len(metrics)!=(1 if group=='studio' else 2) or any(m['frames']<120 or m['low']<=0 for m in metrics): errors.append('Missing benchmark')
                            for m in metrics: print(name,m,flush=True)
                    else: errors += qa.evidence(case,folder)[0]
                if status!='pass' or errors:
                    print(lane,name,errors,flush=True); return False
                return True

        passed = 0
        passed_by_lane = Counter()
        with qa.h.lane_lock(True):
            for phase in ('polish','studio','historical'):
                for gl in (False, True):
                    selected=[c for c in batch if (c[0] if c[0] in ('polish','studio') else 'historical')==phase and c[1].startswith('gl')==gl]
                    with ThreadPoolExecutor(1 if gl else 3) as pool:
                        for case, ok in zip(selected, pool.map(run,selected)):
                            passed += int(ok)
                            passed_by_lane[case[1]] += int(ok)
                    if selected: print('Completed',len(selected),'ANGLE' if gl else 'headless',flush=True)
        totals = Counter(c[1] for c in batch)
        print(' '.join(f'{lane}={passed_by_lane[lane]}/{totals[lane]}' for lane in qa.h.COUNTS if totals[lane]),flush=True)
        print(f'{passed}/{len(batch)}',flush=True); return int(passed!=len(batch))


if __name__=='__main__': raise SystemExit(main())
