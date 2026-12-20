"""Windows media tests. Supply a marked run_extra_slots snapshot and an FFmpeg executable.

Each case gets its own APPDATA and generates two short sine waves locally. The
Godot suite generates the images. Keep the marked root for visual inspection,
then remove it with run_extra_slots.py cleanup. No builds or extraction.
"""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import uuid

import run_extra_slots as qa


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('root', type=qa.checked_root); p.add_argument('snapshot')
    p.add_argument('mode', choices=['headless', 'angle', 'bench'])
    p.add_argument('--ffmpeg', required=True, type=Path)
    p.add_argument('--only', help='One case for diagnosis, e.g. gl1-en-1180x760')
    o = p.parse_args(); dest = o.root / o.snapshot
    if dest.parent != o.root or not dest.is_dir(): p.error('Invalid snapshot')
    snap = json.loads((dest/'snapshot.json').read_text()); h = qa.hist
    for variant in ('no', 'debug'):
        if h.inventory(dest/variant/'viewer') != snap['copies'][variant]: p.error('Changed viewer copy')
    binary = h.BINARIES[0]
    qa.pe_x64(dest/'debug'/binary, '6e28b39a3bbe2875fd9d9eff7ee1cf8c1835d87e09fdc6096c2cb1bbc35f13bc')
    if (dest/'no'/binary).exists() or h.digest(qa.GODOT) != qa.GODOT_SHA: p.error('Incorrect QA binary')
    headless = o.mode == 'headless'; bench = o.mode == 'bench'
    todo = [('h1' if headless else 'gl1', size, lang) for size in (['1280x720'] if headless or bench else qa.SIZES)
            for lang in (['en'] if headless or bench else ['en','es'])]
    if not bench: todo.insert(0, ('h0' if headless else 'gl0', '1280x720', 'en'))
    if o.only:
        todo = [(l,s,k) for l,s,k in todo if f'{l}-{k}-{s}' == o.only]
        if not todo: p.error('Unknown case')
    target = dest/('media-'+uuid.uuid4().hex[:8]); target.mkdir(); print(target, flush=True)
    failures = 0
    with h.lane_lock(not headless):
        for lane, size, lang in todo:
            run = target/f'{lane}-{lang}-{size}'; run.mkdir(); env = h.environment(run)
            env['CUSTOM_MEDIA_QA'] = str(run)
            if bench: env['MATRIX_BENCHMARK'] = '1'
            for ext, codec in [('mp3','libmp3lame'), ('ogg','libvorbis')]:
                subprocess.run([o.ffmpeg, '-nostdin','-v','error','-f','lavfi','-i','sine=frequency=440:duration=1',
                                '-c:a',codec, run/('Tone.'+ext)], check=True, env=env, cwd=run)
            args = ['--resolution',size,'--script','res://tests/custom_media_gdext.gd','--','EXTRA',lang]
            if not headless: args.insert(0,'--verbose')
            args += ['--without-dll'] if lane.endswith('0') else (['--reopen'] if headless else ['--bench'] if bench else ['--shots'])
            status, issues = h.one(o.root,o.snapshot,lane,'custom_media',args,qa.GODOT,run,env,360,qa.BUNDLES)
            if 'CUSTOM_MEDIA failures=0 orphans=0->0' not in (run/'child.out').read_text(encoding='utf-8',errors='replace'): issues.append('Missing suite witness')
            if '--shots' in args: issues += qa.pngs(run/'cap',size,6)
            print(lane, size, lang, status, issues, flush=True); failures += bool(issues or status != 'pass')
    return int(bool(failures))


if __name__ == '__main__': sys.exit(main())
