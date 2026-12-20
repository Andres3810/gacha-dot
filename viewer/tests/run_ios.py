r"""Windows 4.7.2: python -B viewer\tests\run_ios.py --godot C:\path\Godot_v4.7.2-stable_win64.exe

Requires cargo build in gdext. Runs synthetic fixtures only. Each subprocess
gets an empty marked profile, an owned Windows job and its own engine logs.
"""
import argparse
from pathlib import Path
import shutil
import sys
import tempfile
from zipfile import ZipFile

import historical_matrix as matrix


SUITES = ('ios_runtime', 'ios_layout', 'ios_lifecycle', 'ios_files', 'ios_cards', 'ios_pack')


def install_fixture(case):
    sys.path.insert(0, str(matrix.REPO / 'scripts'))
    try:
        from test_ios_ipa import DATA, round_trip
    finally:
        sys.path.pop(0)
    with ZipFile(round_trip(case)) as ipa:
        (case / 'tmp' / 'embedded_data.pck').write_bytes(ipa.read(DATA))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', type=Path, required=True)
    parser.add_argument('--only', choices=SUITES, nargs='+', default=SUITES)
    parser.add_argument('--lanes', choices=matrix.COUNTS, nargs='+', default=['h1', 'gl1', 'h0', 'gl0'])
    options = parser.parse_args()
    exe = options.godot.resolve(strict=True)
    if (matrix.REPO / 'viewer' / 'embedded_data').exists():
        parser.error('Use a clean viewer without embedded data')
    failures = 0
    with tempfile.TemporaryDirectory(prefix='ios-qa-') as tmp:
        root = Path(tmp)
        stage = root / 'final'
        stage.mkdir()
        matrix.copy_viewers(stage, 'final', private_children=True)
        dll = Path('gdext', 'target', 'debug', 'chara_gdext.dll')
        target = stage / 'debug' / dll
        target.parent.mkdir(parents=True)
        shutil.copyfile(matrix.REPO / dll, target)
        if matrix.digest(matrix.REPO / dll) != matrix.digest(target):
            raise ValueError('Changing DLL')
        clean_engine = root / exe.name
        shutil.copyfile(exe, clean_engine)
        for lane in options.lanes:
            fallback = lane.endswith('0')
            for suite in options.only:
                if fallback and suite not in ('ios_runtime', 'ios_layout', 'ios_cards'):
                    continue
                case = root / f'{lane}-{suite}'
                case.mkdir()
                env = matrix.environment(case)
                (case / 'tmp' / '.embedded-qa').touch()
                engine = clean_engine
                if suite == 'ios_pack':
                    install_fixture(case)
                    engine = case / 'tmp' / exe.name
                    shutil.copyfile(exe, engine)
                args = ['--resolution', '1280x720', '--script', f'res://tests/{suite}.gd']
                if fallback:
                    args += ['--', '--without-dll']
                status, errors = matrix.one(root, 'final', lane, suite, args, engine, case, env, 300, {})
                print(lane, suite, status, flush=True)
                if (case / 'child.out').exists():
                    for line in (case / 'child.out').read_text(encoding='utf-8', errors='replace').splitlines():
                        if line.startswith(('IOS_', 'iOS lifecycle', 'MATRIX_END')):
                            print(line, flush=True)
                if errors:
                    failures += 1
                    print('\n'.join(errors[:10]), flush=True)
    return int(failures != 0)


if __name__ == '__main__':
    raise SystemExit(main())
