"""Run the HD matrix plus physical result captions, welcome economy and Studio opt-in checks."""
import json
import shutil
import struct

import run_polish_hd as prior

qa = prior.qa


def cases():
    yield from prior.cases()
    yield 'polish','h0','card-cache-atomic',['--script','res://tests/preset_thumbnails_gdext.gd','--','--card-cache-check']
    for lane in ('h1','gl1'):
        for script,flag in [('player_profile','--capture-dir'),('studio_inline','--captures')]:
            yield 'polish',lane,f'inline-{script}-{lane}',qa.suite(script,'--external-bundle','EXTRA',*([flag,'CAP'] if lane=='gl1' else []))
    for size in ('1280x720','1920x1080'):
        yield 'polish','gl1','cards-reopen-'+size,qa.suite('preset_thumbnails_gdext','--external-bundle','EXTRA','--language','en',size=size,fullscreen=size=='1920x1080')
    for lane in ('h1', 'gl1'):
        for size in qa.SIZES if lane == 'gl1' else ('1280x720',):
            for lang in ('en', 'es') if lane == 'gl1' else ('en',):
                captures = ['--captures', 'CAP'] if lane == 'gl1' else []
                yield 'polish', lane, f'welcome-{lane}-{lang}-{size}', qa.suite(
                    'welcome_animator', '--language', lang, '--external-bundle', 'EXTRA', *captures, size=size)
                yield 'polish', lane, f'capsules-{lane}-{lang}-{size}', qa.suite(
                    'gacha_plane_gdext', '--external-bundle', 'EXTRA', *(['--es'] if lang == 'es' else []), *captures, size=size)


def evidence(case, folder, review, lines):
    _, lane, name, args = case
    if name=='card-cache-atomic': return [] if 'CARD_CACHE failures=0 orphans=0->0' in lines else ['Missing disk-cache integrity witness']
    if name.startswith('inline-'):
        profile=name.startswith('inline-player_profile'); marker='player_profile.gd: 0 fallo(s), 0 -> 0 huérfanos' if profile else 'Studio plane: 0 failure(s), 0 -> 0 orphans'
        if marker not in lines or not profile and 'STUDIO_INLINE failures=0 roles=4 art_cases=14' not in lines: return ['Missing '+marker]
        expected={}
        if lane=='gl1':
            for size in qa.SIZES:
                for lang in ('en','es'):
                    names = ([f'profile-{size}-{lang}{s}' for s in ('','-name-active','-bio-active')] if profile else
                             [f'{lang}-{size}-{role}-{state}' for role in ('actor','narrator') for state in ('rest','active')])
                    expected.update(dict.fromkeys(names,tuple(map(int,size.split('x')))))
        shots={p.stem:p for p in (folder/'cap').glob('*.png')}
        if shots.keys()!=expected.keys(): return ['Unexpected inline capture set: '+str(shots.keys() ^ expected.keys())]
        for key,path in shots.items():
            with path.open('rb') as image: header=image.read(24)
            if header[:8]!=b'\x89PNG\r\n\x1a\n' or len(header)!=24 or struct.unpack('>II',header[16:])!=expected[key]: return ['Wrong PNG geometry: '+key]
        if review and shots: shutil.copytree(folder/'cap',review/name)
        return []
    if not name.startswith(('welcome-', 'capsules-')): return prior.evidence(case, folder, review, lines)
    gl = lane == 'gl1'
    size = args[args.index('--resolution')+1]
    welcome = name.startswith('welcome-')
    count = (5 if welcome else 15) if gl else 0
    marker = f'WELCOME_ANIMATOR failures=0 captures={count} orphans=0->0' if welcome else f'GACHA_PLANE failures=0 captures={count} purchases=6 orphans=0->0'
    if marker not in lines: return ['Missing '+marker]
    if gl and not welcome:
        for n in (1, 10, 40):
            if not any(s.startswith(f'GACHA_CAPTION_DENSITY count={n} ') for s in lines): return [f'Missing x{n} density comparison']
    errors = qa.qa.pngs(folder/'cap', size, count)
    if review and gl and not errors: shutil.copytree(folder/'cap', review/name)
    return errors


def scenario(case, root, folder, env):
    _, lane, name, args = case
    if name.startswith('inline-studio_inline'):
        env['STUDIO_QA_ROOT']=str(folder)
        (folder/'.studio-qa').touch()
    if not name.startswith('cards-reopen-'): return None
    for mode, expected in [('cold', [(0,9),(0,10)]), ('warm', [(9,0),(10,0)]), ('repair', [(8,1),(10,0)])]:
        home = folder/mode; home.mkdir(); child_env = qa.h.environment(home); child_env['MATRIX_BENCHMARK']='1'
        cache = home/'gachadot'/'cache'/'presets'
        if mode!='cold': shutil.copytree(folder/'cold'/'gachadot'/'cache'/'presets',cache)
        status, errors = qa.h.one(root,'final',lane,name,args+['--card-pass',mode],qa.qa.GODOT,home,child_env,360,{'EXTRA':qa.qa.BUNDLES['EXTRA']})
        if status!='pass': return [f'{mode}: {errors}']
        lines=(home/'child.out').read_text(encoding='utf-8').splitlines()
        rows=[json.loads(line.removeprefix('CARD_BENCH ')) for line in lines if line.startswith('CARD_BENCH ')]
        if ([(r['disk_hits'],r['bakes']) for r in rows]!=expected or any(r['presentations']!=1 or r['ram_hits']!=0 for r in rows)
                or not any('0 fallo(s), 0 -> 0' in line for line in lines)): return [f'{mode}: invalid cache witnesses {rows}']
        for row in rows: print(name,mode,row,flush=True)
    return []


if __name__ == '__main__': raise SystemExit(prior.prior.prior.main(cases, evidence, __doc__, scenario))
