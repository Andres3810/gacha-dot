r"""Windows mod tests for Godot 4.7.2. No builds, downloads, extraction or profile imports.

From the repo root, with hashes supplied independently by the debug build owner:
  $r = python -B viewer\tests\run_extra_slots.py init
  python -B viewer\tests\run_mods.py prepare $r --dll-sha $dll --cli-sha $cli
  python -B viewer\tests\run_mods.py all $r --ffmpeg (Get-Command ffmpeg).Source
  python -B viewer\tests\run_extra_slots.py cleanup $r

`manifest` prints counts without reading bundles or creating profiles. Diagnostic
batches: focused, historical, extra, media, bench. --only matches full case names.
Functional results exclude benchmarks. Keep one snapshot; never combine different
source/binary hashes. Inspect the private visual captures, then cleanup the root.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
from time import monotonic
import uuid

import run_extra_slots as qa

h = qa.hist
PHASE = 'final'
OLD_DLL = '6e28b39a3bbe2875fd9d9eff7ee1cf8c1835d87e09fdc6096c2cb1bbc35f13bc'
SIZES = qa.SIZES
GROUPS = ('focused','bench','historical','extra','media')
SHOTS = ('manager','gallery-override','gallery-add','object','home','studio','adjust-hat','adjust-flip-x','adjust-small','extra-1','extra-2')


def ident(s):
    if not re.fullmatch('[0-9a-fA-F]{64}',s): raise argparse.ArgumentTypeError('Expected independent SHA-256')
    return s.lower()


def prepare(o):
    if o.dll_sha in (OLD_DLL,h.APPROVED_DLL,'57b4dd98733f9295b2550c3a802b9f8447bd4f593130590887a0af283b2bc306'): raise ValueError('Mod tests require a freshly rebuilt DLL')
    approved = dict(zip(h.BINARIES,(o.dll_sha,o.cli_sha)))
    for n,expected in approved.items(): qa.pe_x64(h.REPO/n,expected)
    phase='probe' if o.op=='probe-prepare' else PHASE
    dest=o.root/phase; dest.mkdir(); sources,copies=h.copy_viewers(dest,phase,private_children=True)
    if 'ViewerMods=' not in (dest/'debug/viewer/project.godot').read_text(encoding='utf-8'): raise ValueError('ViewerMods autoload missing')
    for n,expected in approved.items():
        out=dest/'debug'/n; out.parent.mkdir(parents=True); shutil.copyfile(h.REPO/n,out); qa.pe_x64(out,expected)
    snap=dict(stage='6.13c',phase=phase,sources=sources,copies=copies,debug=approved)
    (dest/'snapshot.json').write_text(json.dumps(snap,sort_keys=True),encoding='utf-8'); print('Snapshot:',dest,approved,flush=True)


def suite(script,*args,size='1280x720',fullscreen=False):
    return ['--resolution',size,*(['--fullscreen'] if fullscreen else []),'--script','res://tests/'+script+'.gd','--',*args]


def catalog():
    out=[]
    def row(group,lane,name,args): out.append((group,lane,name,args))
    for lane in h.COUNTS:
        gl=lane.startswith('gl'); native=lane.endswith('1')
        for n,args in (h.cases(lane)|qa.units(lane)).items(): row('historical',lane,n,args)
        for size in (SIZES if gl and native else ('1280x720',)):
            for lang in (('en','es') if gl and native else ('en',)):
                key=f'{lang}-{size}'; mode='no-dll' if not native else ('visual' if gl else 'ui')
                args=suite('mods_gdext',mode,lang,size,'EXTRA',size=size)
                row('focused',lane,'mods-'+mode+'-'+key,args)
                flags=(['--without-dll'] if not native else ['--shots'] if gl else ['--reopen'])
                row('media',lane,'media-'+key,suite('custom_media_gdext','EXTRA',lang,*flags,size=size))
    row('focused','h1','mods-core',suite('mods_gdext','core','en','1280x720','EXTRA'))
    row('focused','gl1','objects-adjust',suite('objects_adjust_gdext','--external-bundle','EXTRA','--capture-dir','CAP'))
    for mode in ('no-dll','core','legacy','migration','ui','crash'):
        row('extra','h0' if mode=='no-dll' else 'h1','extra_'+mode,qa.extra(mode))
    for size in SIZES:
        for lang in ('en','es'): row('extra','gl1',f'capture-{lang}-{size}',qa.extra('capture',size,lang))
    for size in ('1280x720','1920x1080'):
        row('bench','gl1','mods-bench-'+size,suite('mods_gdext','bench','en',size,'EXTRA',size=size,fullscreen=size=='1920x1080'))
    expected={'focused':11,'historical':266,'extra':12,'media':9,'bench':2}
    if Counter(g for g,*_ in out)!=expected: raise ValueError('Incomplete or duplicated case matrix')
    return out


def checked_snapshot(root,phase):
    dest=root/phase; h.clean_path(dest); h.clean_path(dest/'snapshot.json')
    data=json.loads((dest/'snapshot.json').read_text(encoding='utf-8'))
    if data.get('stage')!='6.13c' or data.get('phase')!=phase or set(data['debug'])!=set(h.BINARIES): raise ValueError('Incompatible mod test snapshot')
    for variant in ('debug','no'):
        if h.inventory(dest/variant/'viewer')!=data['copies'][variant]: raise ValueError('Viewer snapshot changed')
        for n in h.BINARIES:
            if variant=='debug': qa.pe_x64(dest/variant/n,data['debug'][n])
            elif (dest/variant/n).exists(): raise ValueError('No-DLL snapshot contains a binary')
    if h.digest(qa.GODOT)!=qa.GODOT_SHA: raise ValueError('Incorrect Godot executable')
    return data


def evidence(case,run):
    group,lane,name,args=case; gl=lane.startswith('gl'); issues=[]; metrics=[]
    if group in ('historical','extra'): return qa.evidence(name,run,gl),metrics
    text=(run/'child.out').read_text(encoding='utf-8',errors='replace').splitlines()
    if name=='objects-adjust':
        if 'Objects adjust: failures=0 orphans=0->0' not in text: issues.append('Missing Objects Adjust completion witness')
        for size in SIZES:
            for lang in ('en','es'):
                f=run/'cap'/f'objects-flip-{size}-{lang}.png'
                if not f.is_file(): issues.append('Missing '+f.name)
        return issues,metrics
    mode=args[args.index('--')+1]
    marker=('CUSTOM_MEDIA failures=0 orphans=0->0' if group=='media' else f'MODS {mode} failures=0 orphans=0->0')
    if marker not in text: issues.append('Missing '+marker)
    size=args[args.index('--resolution')+1]
    if mode=='visual' or '--shots' in args:
        issues+=qa.pngs(run/'cap',size,len(SHOTS) if mode=='visual' else 6)
        if mode=='visual' and {f.stem for f in (run/'cap').glob('*.png')}!=set(SHOTS): issues.append('Missing UI state capture')
    if mode=='bench':
        metrics=[json.loads(line.removeprefix('EXTRA_BENCH ')) for line in text if line.startswith('EXTRA_BENCH ')]
        if [s.get('state') for s in metrics]!=['28001','studio'] or any(s['frames']<60 or s['fps']<=0 or s['low_1pct_fps']<=0 or s['resolution']!=size or s['viewports']<=0 or s['draw_calls_mean']<=0 for s in metrics):
            issues.append('Incomplete modded benchmark samples')
    return issues,metrics


def run_one(o,target,case):
    group,lane,name,args=case; nonce=uuid.uuid4().hex; run=target/('.q612-'+nonce[:8]); run.mkdir(); start=monotonic()
    env=h.environment(run); env.update(UNITS_QA_ROOT=str(run),EXTRA_SLOTS_QA_ROOT=str(run),CUSTOM_MEDIA_QA=str(run))
    (run/'.units-qa').write_text(nonce); (run/'.mods-qa').write_text(nonce)
    if name.startswith('units_plane_'):
        for k in ('APPDATA','LOCALAPPDATA','TEMP','TMP'): env[k]=str(run)
    if group=='bench': env['MATRIX_BENCHMARK']='1'
    result=dict(group=group,lane=lane,case=name,dir=run.name,metrics=[])
    try:
        if group=='media' and lane.endswith('1'):
            for ext,codec in [('mp3','libmp3lame'),('ogg','libvorbis')]:
                toolhome=run/ext; toolhome.mkdir(); toolenv=h.environment(toolhome)
                subprocess.run([o.ffmpeg,'-nostdin','-v','error','-f','lavfi','-i','sine=frequency=440:duration=1','-c:a',codec,run/('Tone.'+ext)],env=toolenv,cwd=toolhome,check=True)
        status,issues=h.one(o.root,o.phase,lane,name,args,qa.GODOT,run,env,o.timeout,qa.BUNDLES)
        if status=='pass':
            other,result['metrics']=evidence(case,run); issues+=other
        if not issues and status=='pass' and group=='focused' and ('visual' in args or name=='objects-adjust'):
            gallery=target/'review'/name; gallery.mkdir(parents=True)
            for f in (run/'cap').glob('*.png'): f.rename(gallery/f.name)
    except (OSError,ValueError,KeyError,subprocess.SubprocessError) as exc:
        status,issues='error',[str(exc)]
    result.update(status=status if not issues else 'fail',issues=issues,seconds=round(monotonic()-start,2))
    # Keep failed diagnostics until inspected; successful profiles (including all
    # nested caches/logs and synthetic art) are not needed after verification.
    if result['status']=='pass': qa.remove_private(run)
    return result


def execute(o):
    o.phase='probe' if getattr(o,'probe',False) else PHASE
    data=checked_snapshot(o.root,o.phase); cases=[c for c in catalog() if (o.op=='all' or c[0]==o.op) and (not o.only or c[2] in o.only) and (not o.lanes or c[1] in o.lanes)]
    if not cases or (o.only and set(o.only)-{c[2] for c in cases}): raise ValueError('No such case in selected batch')
    if any(c[0]=='media' and c[1].endswith('1') for c in cases) and (not o.ffmpeg or not o.ffmpeg.is_absolute() or not o.ffmpeg.is_file()): raise ValueError('Provide the local FFmpeg executable')
    target=o.root/o.phase/('r'+uuid.uuid4().hex[:6]); target.mkdir(); print('QA_RUN='+str(target),flush=True)
    needed={k:v for k,v in qa.BUNDLES.items() if any(k in c[3] or (k=='LEGACY' and c[2]=='memory_usagi_plane') for c in cases)} if o.phase==PHASE else {}
    if (o.root/'PAUSE').exists(): return 2
    fail=0; count=0
    with h.lane_lock(True):
        before=h.barrier(needed,target,'before')
        try:
            with (target/'results.jsonl').open('x',encoding='utf-8',buffering=1) as journal:
                def consume(r):
                    nonlocal fail,count
                    count+=1; fail+=r['status']!='pass'; journal.write(json.dumps(r)+'\n')
                    print(count,'/',len(cases),r['lane'],r['case'],r['status'],'; '.join(r['issues'][:3]),flush=True)
                    for sample in r['metrics']: print('METRIC',json.dumps(sample),flush=True)
                for group in GROUPS:
                    for graphical in ((True,False) if group=='focused' else (False,True)):
                        todo=[c for c in cases if c[0]==group and c[1].startswith('gl')==graphical]
                        # No contention on physical framebuffer and benchmark lanes.
                        width=1 if graphical or group!='historical' else o.jobs
                        for i in range(0,len(todo),width):
                            if (o.root/'PAUSE').exists(): return 2
                            batch=todo[i:i+width]
                            if len(batch)==1: consume(run_one(o,target,batch[0]))
                            else:
                                with ThreadPoolExecutor(len(batch)) as pool:
                                    for r in pool.map(lambda c:run_one(o,target,c),batch): consume(r)
        finally:
            if h.barrier(needed,target,'after')!=before: raise ValueError('Input bundle changed, results invalid')
    print(f'{count-fail}/{count} passed on {data["debug"]}; review and remove {o.root}',flush=True); return int(bool(fail))


def main():
    p=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter); sub=p.add_subparsers(dest='op',required=True)
    sub.add_parser('manifest')
    for verb in ('prepare','probe-prepare'):
        prep=sub.add_parser(verb); prep.add_argument('root',type=qa.checked_root)
        prep.add_argument('--dll-sha',required=True,type=ident); prep.add_argument('--cli-sha',required=True,type=ident)
    for verb in (*GROUPS,'all'):
        q=sub.add_parser(verb); q.add_argument('root',type=qa.checked_root); q.add_argument('--ffmpeg',type=Path)
        q.add_argument('--timeout',default=360,type=int); q.add_argument('--jobs',default=1,type=int,choices=range(1,5)); q.add_argument('--only',nargs='+'); q.add_argument('--lanes',nargs='+',choices=h.COUNTS)
        if verb=='focused': q.add_argument('--probe',action='store_true',help='Diagnostic snapshot; does not run the final matrix or its full-tree barriers')
    o=p.parse_args()
    if o.op=='manifest': print(dict(Counter(c[0] for c in catalog()))); return 0
    if o.op in ('prepare','probe-prepare'): return prepare(o)
    return execute(o)


if __name__=='__main__': sys.exit(main())
