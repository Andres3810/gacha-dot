"""6.15b: the 306 previous configurations plus physical text, cards and profile checks."""
import json
import shutil

import run_polish as prior

qa = prior.prior.qa


def cases():
    legacy = 'Inspector' + ' DrawList'
    viewer = qa.h.REPO / 'viewer'
    for folder, dirs, files in viewer.walk():
        dirs[:] = [name for name in dirs if not name.startswith('.') and name!='__pycache__']
        for name in files:
            path = folder/name
            if path.suffix in {'.gd','.gdshader','.gdextension','.godot','.tscn','.cfg','.json','.md','.py','.ps1'} and legacy.casefold() in path.read_text(encoding='utf-8-sig').casefold():
                raise ValueError('Legacy profile reference in '+str(path.relative_to(viewer)))
    yield from prior.cases()
    for lane in qa.h.COUNTS:
        yield 'polish',lane,'profile-'+lane,['--script','res://tests/gachadot_profile.gd']
        if lane.endswith('1'):
            yield 'polish',lane,'density-'+lane,qa.suite('animator_density','ui','en','1280x720','EXTRA')
    for size in (*qa.SIZES,'1920x1080'):
        for lang in ('en','es') if size!='1920x1080' else ('en',):
            yield 'polish','gl1',f'cards-{size}-{lang}',qa.suite('preset_thumbnails_gdext','--external-bundle','EXTRA','--language',lang,'--capture-dir','CAP',size=size,fullscreen=size=='1920x1080')


def evidence(case, folder, review, lines):
    _, _, name, args = case
    if name.startswith('profile-'):
        return [] if 'GACHADOT_PROFILE failures=0' in lines else ['Missing profile witness']
    if name.startswith('density-'):
        return [] if 'ANIMATOR failures=0 orphans=0->0' in lines else ['Missing physical-density witness']
    if not name.startswith('cards-'): return prior.evidence(case,folder,review,lines)
    rows = [json.loads(line.removeprefix('CARD_BENCH ')) for line in lines if line.startswith('CARD_BENCH ')]
    if len(rows)!=5 or not any('0 fallo(s), 0 -> 0' in s for s in lines): return ['Missing card witnesses']
    for row in rows: print(name,row,flush=True)
    size=args[args.index('--resolution')+1]
    errors=qa.qa.pngs(folder/'cap',size,11)
    if review and not errors: shutil.copytree(folder/'cap',review/name)
    return errors


if __name__=='__main__': raise SystemExit(prior.prior.main(cases,evidence,__doc__))
