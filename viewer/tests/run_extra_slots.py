r"""Windows reserve slot tests. From the repository root, use python -B viewer\tests\run_extra_slots.py.

init prints a marked private ROOT. prepare ROOT NAME --dll-sha SHA takes immutable
viewer copies. --cli-sha SHA authorizes the existing parity CLI only after independent
provenance confirmation. Nothing is built. Omit it to block parity only. An omitted
DLL SHA makes a no-DLL-only snapshot. Use hashes supplied by the build owner, not
hashes discovered by scanning for executables. Then: matrix|suite|capture|bench|
smoke ROOT NAME. matrix accepts --lanes h0 gl0 h1 gl1 and --only CASE [...].
--only is for diagnosis, not a complete matrix. smoke is interactive; close its window
before starting another graphical run. cleanup ROOT removes only the marked tree;
do not clean before the operator has inspected the captures. No user profile input.
"""

import argparse
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from time import monotonic
import uuid

import historical_matrix as hist

REPO = hist.REPO
GODOT = REPO.parent / 'godot' / 'Godot_v4.7.2-stable_win64.exe'
GODOT_SHA = 'ab1824f85bfd8e0e4128182c000c4003a3e042245b2967848d089b2a04b22424'
BUNDLES = {k: REPO / 'oracle' / 'raw' / ('bundle-all-' + v + '-2x') for k, v in
           [('LEGACY', '69e'), ('GACHA', '611a'), ('UNITS', '612a'), ('EXTRA', '612c')]}
SIZES = ('1180x760', '1280x720', '1394x768')
SCRIPT = 'res://tests/extra_slots_gdext.gd'
MARK = '.extra-qa'


def checked_root(path):
    p = Path(path).absolute()
    if p.parent != REPO or not re.fullmatch(r'\.qe[0-9a-f]{6}', p.name):
        raise ValueError('Expected a marked QA root directly inside the repository')
    hist.clean_path(p); hist.clean_path(p / MARK)
    nonce = (p / MARK).read_text().strip()
    if not re.fullmatch('[a-f0-9]{32}', nonce) or p.name != '.qe' + nonce[:6]:
        raise ValueError('Invalid QA ownership marker')
    return p


def remove_private(root):
    # The shader cache can exceed MAX_PATH even below a short snapshot name.
    shutil.rmtree('\\\\?\\' + str(root.resolve()))


def pe_x64(path, expected):
    for part in [path, *path.parents]:
        if part==REPO: break
        hist.clean_path(part)
    with path.open('rb') as f:
        if f.read(2)!=b'MZ': raise ValueError('Not a PE: '+str(path))
        f.seek(60); offset=struct.unpack('<I',f.read(4))[0]; f.seek(offset)
        if f.read(6)!=b'PE\0\0\x64\x86': raise ValueError('Not AMD64: '+str(path))
    if hist.digest(path)!=expected.lower(): raise ValueError('Unapproved binary identity: '+str(path))


def prepare(o):
    dest = o.root / o.name; dest.mkdir()
    sources, copies = hist.copy_viewers(dest, 'final')
    bins = {}
    if o.dll_sha:
        if not re.fullmatch('[0-9a-fA-F]{64}', o.dll_sha) or o.dll_sha.lower() == hist.APPROVED_DLL:
            raise ValueError("Expected the build owner's SHA-256 for the reserve slot debug DLL")
        for name,expected in zip(hist.BINARIES,[o.dll_sha,o.cli_sha]):
            if not expected: continue
            src=REPO/name; dst=dest/'debug'/name; pe_x64(src,expected)
            dst.parent.mkdir(parents=True); shutil.copyfile(src,dst); pe_x64(dst,expected); bins[name]=expected.lower()
    (dest / 'snapshot.json').write_text(json.dumps(dict(sources=sources, copies=copies, debug=bins), sort_keys=True))
    print('Snapshot', dest, 'binaries:', bins, flush=True)


def units(lane):
    gl, native = lane.startswith('gl'), lane.endswith('1')
    case = {'units_fallback': ['--script','res://tests/units_fallback.gd', *([] if native else ['--','--without-dll'])]}
    if native:
        case['units_gdext'] = ['--script','res://tests/units_gdext.gd','--','--external-bundle','UNITS']
        for size in SIZES if gl else ['1280x720']:
            for lang in ('en','es'):
                case[f'units_plane_{lang}_{size}'] = ['--resolution',size,'--script','res://tests/units_plane_gdext.gd','--',
                    '--external-bundle','UNITS','--language',lang, *(['--captures'] if gl else [])]
    return case


def extra(mode, size='1280x720', lang='en'):
    return ['--resolution', size, *(['--fullscreen'] if mode=='bench' and size=='1920x1080' else []), '--script', SCRIPT,
            '--',mode,lang,size, 'UNITS' if mode=='legacy' else 'EXTRA']


def schedule(o):
    if o.op=='matrix':
        for lane in o.lanes:
            for name,args in (hist.cases(lane) | units(lane)).items():
                if not o.only or name in o.only: yield lane,name,args
    elif o.op=='suite':
        for lane,mode in [('h0','no-dll'),('h1','core'),('h1','legacy'),('h1','migration'),('h1','ui'),('h1','crash')]:
            if not o.only or mode in o.only: yield lane,'extra_'+mode,extra(mode)
    elif o.op=='capture':
        for size in SIZES:
            for lang in ('en','es'): yield 'gl1',f'capture-{lang}-{size}',extra('capture',size,lang)
    elif o.op=='bench':
        for size in ['1280x720','1920x1080']: yield 'gl1','bench-'+size,extra('bench',size)


def pngs(folder, size, count):
    files = list(folder.glob('*.png')); extent = tuple(map(int,size.split('x')))
    if len(files)!=count: return [f'Expected {count} PNGs in {folder}, got {len(files)}']
    for f in files:
        with f.open('rb') as stream: header=stream.read(24)
        if header[:8]!=b'\x89PNG\r\n\x1a\n' or len(header)!=24 or struct.unpack('>II',header[16:])!=extent:
            return [f'Wrong PNG geometry: {f}']
    return []


def evidence(name, run, gl):
    text=(run/'child.out').read_text(encoding='utf-8',errors='replace'); errors=[]
    if name.startswith('units_'):
        kind = 'CORE' if name=='units_gdext' else 'FALLBACK' if name=='units_fallback' else 'PLANE'
        shots=''
        if kind=='PLANE':
            shots=' captures='+('13' if gl else '0')
            if gl: errors+=pngs(run/'captures', name.split('_')[-1], 13)
        marker='UNITS_'+kind+' failures=0'+shots+' orphans=0->0'
    elif name.startswith(('extra_', 'capture-', 'bench-')):
        mode=name[6:] if name.startswith('extra_') else name.split('-')[0]
        marker=f'EXTRA_SLOTS {mode} failures=0 orphans=0->0'
        if mode=='capture': errors+=pngs(run/'cap',name.split('-')[-1],4)
        if mode=='bench':
            samples=[json.loads(s.removeprefix('EXTRA_BENCH ')) for s in text.splitlines() if s.startswith('EXTRA_BENCH ')]
            if [s['state'] for s in samples]!=['home','page1','page2'] or any(s['fps']<=0 or s['low_1pct_fps']<=0 or s['frames']<60 or s['draw_calls_mean']<=0 or s['viewports']<1 or s['vram_peak_bytes']<=0 or s['resolution']!=name[6:] for s in samples): errors.append('Incomplete physical benchmark evidence')
    else: return errors
    if marker not in text.splitlines(): errors.append('Missing '+marker)
    return errors


def execute(o):
    dest=o.root/o.name; snap=json.loads((dest/'snapshot.json').read_text()); todo=list(schedule(o))
    if o.op=='matrix' and o.only and set(o.only)-{n for _,n,_ in todo}: raise ValueError('Unknown case for selected lanes')
    if hist.digest(GODOT)!=GODOT_SHA: raise ValueError('Unapproved Godot executable in Downloads\\godot')
    if (o.root/'PAUSE').exists(): print('Paused before reading bundles or launching an engine'); return 2
    variants={'debug' if l.endswith('1') else 'no' for l,_,_ in todo} or {'debug'}
    for v in variants:
        if hist.inventory(dest/v/'viewer')!=snap['copies'][v]: raise ValueError('Modified snapshot')
        for name in hist.BINARIES:
            p=dest/v/name
            if v=='debug' and name in snap['debug']: pe_x64(p,snap['debug'][name])
            elif p.exists() or (v=='debug' and name==hist.BINARIES[0]): raise ValueError('Invalid snapshot binary: '+name)
    target=dest/(o.op+'-'+uuid.uuid4().hex[:8]); target.mkdir(); print('QA_RUN='+str(target),flush=True)
    with hist.lane_lock(True):  # hold also for headless matrix: no benchmark overlap
        if o.op=='smoke':
            env=hist.environment(target); env['EXTRA_SLOTS_QA_ROOT']=str(target)
            try:
                return subprocess.run([GODOT,'--path',dest/'debug'/'viewer','--rendering-driver','opengl3_angle','--rendering-method','gl_compatibility','--resolution','1280x720','--script',SCRIPT,'--','smoke','en','1280x720',BUNDLES['EXTRA']],env=env,cwd=target).returncode
            finally:
                remove_private(target)  # no captures are taken during an interactive smoke run
        required={k:v for k,v in BUNDLES.items() if any(k in args or (n=='memory_usagi_plane' and k=='LEGACY') for _,n,args in todo)}
        before=hist.barrier(required,target,'before') if o.op=='matrix' else None
        fails=0
        try:
            with (target/'results.jsonl').open('x',encoding='utf-8',buffering=1) as log:
                for i,(lane,name,args) in enumerate(todo,1):
                    if (o.root/'PAUSE').exists(): return 2
                    nonce=uuid.uuid4().hex; run=target/('.q612-'+nonce[:8]); run.mkdir(); env=hist.environment(run)
                    env.update(UNITS_QA_ROOT=str(run),EXTRA_SLOTS_QA_ROOT=str(run)); (run/'.units-qa').write_text(nonce)
                    if name.startswith('units_plane_'):
                        for key in ['APPDATA','LOCALAPPDATA','TEMP','TMP']: env[key]=str(run)
                    if o.op=='bench': env['MATRIX_BENCHMARK']='1'
                    start=monotonic(); gl=lane.startswith('gl')
                    if name=='gdext_parity' and hist.BINARIES[1] not in snap['debug']:
                        status,issues='blocked',['Existing debug parity CLI is not attested; not executed']
                    else:
                        status,issues=hist.one(o.root,o.name,lane,name,args,GODOT,run,env,o.timeout,required)
                    if status=='pass': issues+=evidence(name,run,gl)
                    if issues and status!='blocked': status='fail'
                    print(f'{i}/{len(todo)} {lane} {name} {status}', '; '.join(issues[:2]), flush=True)
                    log.write(json.dumps(dict(case=name,lane=lane,status=status,issues=issues,dir=run.name,seconds=round(monotonic()-start,2)))+'\n')
                    fails+=status!='pass'
                    if o.op=='capture' and status=='pass':
                        out=target/'captures'; out.mkdir(exist_ok=True)
                        for f in (run/'cap').glob('*.png'): f.rename(out/f.name)
                    if o.op=='bench' and status=='pass':
                        with (target/'metrics.jsonl').open('a') as metrics:
                            for line in (run/'child.out').read_text(encoding='utf-8').splitlines():
                                if line.startswith('EXTRA_BENCH '): metrics.write(line[12:]+'\n')
        finally:
            if before is not None and hist.barrier(required,target,'after')!=before: raise ValueError('QA bundle changed during matrix')
    print(f'{len(todo)-fails}/{len(todo)} verified; {target}',flush=True); return int(bool(fails))


def main():
    parser=argparse.ArgumentParser(description=__doc__); sub=parser.add_subparsers(dest='op',required=True)
    sub.add_parser('init'); sub.add_parser('cleanup').add_argument('root',type=checked_root)
    for verb in ['prepare','suite','capture','bench','matrix','smoke']:
        p=sub.add_parser(verb); p.add_argument('root',type=checked_root); p.add_argument('name',type=lambda s: s if re.fullmatch('[a-z][a-z0-9-]{0,24}',s) else parser.error('Invalid snapshot name'))
        if verb=='prepare':
            p.add_argument('--dll-sha'); p.add_argument('--cli-sha')
        else: p.add_argument('--timeout',type=int,default=360)
        if verb=='suite': p.add_argument('--only',nargs='+',choices=('no-dll','core','legacy','migration','ui','crash'))
        if verb=='matrix':
            p.add_argument('--lanes',choices=hist.COUNTS,nargs='+',default=list(hist.COUNTS)); p.add_argument('--only',nargs='+')
    o=parser.parse_args()
    if o.op=='init':
        nonce=uuid.uuid4().hex; root=REPO/('.qe'+nonce[:6]); root.mkdir(); (root/MARK).write_text(nonce); print(root)
    elif o.op=='cleanup':
        with hist.lane_lock(True): remove_private(checked_root(o.root)); print('Removed',o.root)
    elif o.op=='prepare': prepare(o)
    else: return execute(o)


if __name__=='__main__': sys.exit(main())
