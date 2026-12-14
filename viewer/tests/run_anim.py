"""6.14a: run the synthetic functional subset of the 6.13c matrix, plus anim_gdext.

Use run_extra_slots.py init, run_mods.py prepare ROOT --dll-sha SHA --cli-sha SHA,
then python -B viewer/tests/run_anim.py ROOT. Optional --only CASE ... for diagnosis.
Only reads a verified debug/no-DLL snapshot. No oracle path is passed to a child.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import uuid

import run_mods as qa


def cases():
    for group, lane, name, args in qa.catalog():
        if group == 'historical':
            if name == 'memory_usagi_plane' or set(args).intersection(qa.qa.BUNDLES):
                continue
        elif not (name in ('extra_core', 'extra_no-dll', 'mods-core') or
                  lane.endswith('0') and group in ('focused', 'media')):
            continue
        yield group, lane, name, args
    for lane in qa.h.COUNTS:
        args = ['--script', 'res://tests/anim_gdext.gd']
        yield 'animation', lane, 'anim_gdext', args + (['--', '--without-dll'] if lane.endswith('0') else [])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=qa.qa.checked_root)
    parser.add_argument('--only', nargs='+')
    options = parser.parse_args()
    qa.checked_snapshot(options.root, 'final')
    selected = [c for c in cases() if not options.only or c[2] in options.only]
    if not selected or options.only and set(options.only) - {c[2] for c in selected}:
        parser.error('unknown synthetic case')
    target = options.root / ('anim-' + uuid.uuid4().hex[:6]); target.mkdir()
    print(target, dict(Counter(c[1] for c in selected)), flush=True)

    def run(case):
        group, lane, name, args = case
        run = target / ('.q612-' + uuid.uuid4().hex[:8]); run.mkdir()
        env = qa.h.environment(run)
        env.update(UNITS_QA_ROOT=str(run), EXTRA_SLOTS_QA_ROOT=str(run), CUSTOM_MEDIA_QA=str(run))
        (run / '.units-qa').touch(); (run / '.mods-qa').touch()
        status, errors = qa.h.one(options.root, 'final', lane, name, args, qa.qa.GODOT,
                                  run, env, 180, {'EXTRA': run / 'no-bundle'})
        if status == 'pass':
            if group == 'animation':
                if 'ANIM failures=0 orphans=0->0' not in (run / 'child.out').read_text(encoding='utf-8').splitlines():
                    errors.append('Missing animation completion witness')
            else:
                errors.extend(qa.evidence(case, run)[0])
        if status == 'pass' and not errors:
            qa.qa.remove_private(run)
        return dict(lane=lane, case=name, ok=status == 'pass' and not errors, errors=errors, directory=run.name)

    count = 0
    with qa.h.lane_lock(True), (target / 'results.jsonl').open('x', encoding='utf-8', buffering=1) as log:
        for gl in (False, True):
            batch = [c for c in selected if c[1].startswith('gl') == gl]
            with ThreadPoolExecutor(1 if gl else 3) as pool:
                for result in pool.map(run, batch):
                    log.write(json.dumps(result) + '\n'); count += int(result['ok'])
                    if not result['ok']: print(result, flush=True)
    print(f'{count}/{len(selected)}', flush=True)
    return int(count != len(selected))


if __name__ == '__main__':
    raise SystemExit(main())
