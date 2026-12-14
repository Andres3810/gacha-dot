"""6.15d: complete 6.15c matrix plus 612c Battle wallet and profiler witnesses."""
import shutil

import run_polish_inline as prior
from run_studio_export import main

qa = prior.qa


def cases():
    yield from prior.cases()
    for lane in qa.h.COUNTS:
        for size in qa.SIZES if lane == 'gl1' else ('1280x720',):
            for lang in ('en', 'es') if lane == 'gl1' else ('en',):
                args = ['--external-bundle', 'EXTRA'] if lane.endswith('1') else ['--without-dll']
                if lane == 'gl1': args += ['--captures', 'CAP']
                yield 'polish', lane, f'wallet-{lane}-{lang}-{size}', qa.suite(
                    'battle_balances', '--language', lang, *args, size=size)
    for size in qa.SIZES:
        for lang in ('en', 'es'):
            yield 'polish', 'gl1', f'hud-{lang}-{size}', qa.suite(
                'render_profiler', '--external-bundle', 'EXTRA', '--language', lang, '--capture-dir', 'CAP', size=size)


def evidence(case, folder, review, lines):
    _, lane, name, _ = case
    if name.startswith('wallet-'):
        _, _, lang, size = name.split('-')
        expected = ({f'battle-balances-{lang}-{size}-{account}-{page}' for account in ('welcome', 'sandbox')
                     for page in ('selector', 'results')} if lane == 'gl1' else set())
        errors = qa.qa.pngs(folder/'cap', size, len(expected))
        if {p.stem for p in (folder/'cap').glob('*.png')} != expected or f'BATTLE_BALANCES failures=0 captures={len(expected)} orphans=0->0' not in lines:
            errors.append('Missing Battle wallet capture or release witness')
        if expected and review and not errors: shutil.copytree(folder/'cap', review/name)
        return errors
    if not name.startswith('hud-'):
        return prior.evidence(case, folder, review, lines)
    _, lang, size = name.split('-')
    width = size.split('x')[0]
    expected = {f'{screen}-{width}-{lang}-{mode}' for screen in ('home', '28001')
                for mode in ('compact-tr', 'detail-tr', 'detail-br', 'compact-br')}
    errors = qa.qa.pngs(folder/'cap', size, len(expected))
    if {p.stem for p in (folder/'cap').glob('*.png')} != expected or 'PROFILER failures=0 captures=8 orphans=0->0' not in lines:
        errors.append('Missing profiler framebuffer or tour witness')
    if review and not errors: shutil.copytree(folder/'cap', review/name)
    return errors


if __name__ == '__main__': raise SystemExit(main(cases, evidence, __doc__, prior.scenario))
