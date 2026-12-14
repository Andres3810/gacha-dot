r"""Windows, Godot 4.7.2: the 252 distinct functional cases accepted in 6.11b.

From the repository root: python -B viewer\tests\historical_matrix.py manifest
(Use a raw Windows path in the shell.) `prepare ROOT preliminary` takes an early
copy; `prepare ROOT final` must wait for the integration signal; never refresh a
snapshot. ROOT is a fresh .qa612b-hist-<32 hex digits> directory in the repo.
`run ROOT PHASE LANE --godot EXE [--only NAME ...]` always uses fresh case homes.
Graphical lanes require --gpu-window and must be scheduled with the operator.
For real cases pass --legacy-bundle and/or --gacha-bundle explicitly; only the
two accredited local bundle roots are accepted. Inputs are read in place, never
copied or modified. SHA-256 tree witnesses are compared before and after a batch.
Touch ROOT/PAUSE to stop before starting the next case (also releases GPU lock).
Rows from different snapshots are never merged. No release or extractor tools.
"""

import argparse
from contextlib import contextmanager
import ctypes
from ctypes import wintypes as wt
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
from time import monotonic
import uuid


REPO = Path(__file__).resolve().parents[2]
COUNTS = {'h0': 50, 'gl0': 50, 'h1': 73, 'gl1': 79}
SCENES = '''project title/title home/home customizer/customizer hub/hub scenes/main
combat/combat minigames/lemo_yuni_dance minigames/mascot_whack minigames/memory_match
minigames/usagi_vs_neko'''.split()
FALLBACK = '''arcade_menu arcade_play audio_playback_gdext character_animation_gdext
character_inline_gdext club_presets_gdext combat_clips_gdext combat_plane customizer_counters_gdext
customizer_gallery_gdext customizer_gdext customizer_items_gdext customizer_plane_gdext
editor_autosave_gdext fonts_theme_gdext home_plane_gdext i18n_gdext minigames_clips_gdext
navigation_burst_gdext news objects_103_gdext player_profile pointer_overlay scene_lifecycle_check
stage_picker_gdext stage_selections_gdext swf_texts_render_gdext title_options ui_clips_skin_gdext
window_close_gdext'''.split()
PURE = 'panel_controls_test economy_home_e2e hidpi objects_grid_gdext profile_economy render_profiler smoke texts_module'.split()
NATIVE = '''check_geometry combat_data combat_gdext combat_perf_soak_gdext combat_scene_gdext
customizer_chrome editor_session_gdext exchange_portraits ffi_hardening_gdext gdext_parity
gdext_smoke home_bundle_persistence_gdext hub_navigation_gdext initial_slots_gdext
lemo_yuni_dance_gdext mascot_whack_gdext memory_match_clips memory_match_gdext
memory_usagi_plane usagi_vs_neko_gdext whack_dance_plane'''.split()
EXTRA = {s: ['--external-bundle', 'LEGACY'] for s in ('customizer_chrome', 'combat_perf_soak_gdext', 'combat_data')}
EXTRA.update(whack_dance_plane=['LEGACY'], check_geometry=['LEGACY'], pointer_overlay=['--test-dir', 'CAP'],
             exchange_portraits=['--external-bundle', 'LEGACY', '--capture-dir', 'CAP'])
BINARIES = ('gdext/target/debug/chara_gdext.dll', 'engine/target/debug/chara-cli.exe')
VERSION = '4.7.2.stable.official.ed1daf0bf'
APPROVED_DLL = 'ac95c9373a4a96e1c9c9b0ea6d6b117f219728428af512629b7a771b4dea2821'


def cases(lane):
    native, gl = lane.endswith('1'), lane.startswith('gl')
    out = {('project' if s == 'project' else s.replace('/', '_') + '.tscn'):
           ([] if s == 'project' else ['--scene', 'res://' + s + '.tscn']) + ['--quit-after', '5'] for s in SCENES}

    def script(name, stem, flags=(), args=()):
        folder = 'customizer/tests' if stem in ('panel_controls_test', 'check_geometry') else 'tests'
        out[name] = [*flags, '--script', f'res://{folder}/{stem}.gd', *(['--', *args] if args else [])]

    for s in sorted(FALLBACK + PURE + (NATIVE if native else [])):
        if s != 'exchange_portraits' or gl:
            script(s, s, args=[*EXTRA.get(s, []), *(['--without-dll'] if not native and s in FALLBACK else [])])
    script('gacha_fallback', 'gacha_fallback', args=[] if native else ['--without-dll'])
    if native:
        script('combat_plane_real', 'combat_plane', args=['--external-bundle', 'LEGACY', *(
            ['--capture-dir', 'CAP'] if gl else ['--size', '1394x768', '--locale', 'en'])])
        script('gacha_gdext', 'gacha_gdext', args=['--external-bundle', 'GACHA'])
        for size in (['1180x760', '1280x720', '1394x768'] if gl else ['1280x720']):
            for lang in (['en', 'es'] if gl else ['en']):
                script(f'gacha_plane_{lang}_{size}', 'gacha_plane_gdext',
                       ['--resolution', size],
                       ['--external-bundle', 'GACHA', *(['--es'] if lang == 'es' else []),
                        *(['--captures', 'CAP'] if gl else [])])
    if len(out) != COUNTS[lane]:
        raise ValueError(f'Historical manifest count changed: {lane}')
    return out


def clean_path(path):
    if path.lstat().st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
        raise ValueError(f'Reparse point refused: {path}')


def owned(root):
    root = Path(root).absolute()
    if root.parent != REPO or not re.fullmatch(r'\.qa612b-hist-[a-f0-9]{32}', root.name):
        raise ValueError('Scratch must be a uniquely named direct child of the repository')
    clean_path(root)
    return root


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def inventory(base):
    files = {}
    for folder, dirs, names in os.walk(base):
        folder = Path(folder)
        dirs[:] = [d for d in dirs if not d.startswith('.') and d != '__pycache__']
        for d in dirs:
            clean_path(folder / d)
        for n in names:
            f = folder / n
            if f.suffix.lower() in {'.gd', '.tscn', '.cfg', '.gdshader', '.gdextension', '.uid', '.json', '.godot'} or n == '.gdignore':
                clean_path(f)
                files[f.relative_to(base).as_posix()] = digest(f)
    return files


GUARD = '''extends Node

var first := -1
var last := -1

func norm(s: String) -> String: return s.replace("\\\\", "/").simplify_path().trim_suffix("/").to_lower()

func _enter_tree() -> void:
\tvar base := norm(OS.get_environment("MATRIX_CASE"))
\tvar ok := base.is_absolute_path() and FileAccess.file_exists(base.path_join(".gacha-qa"))
\tfor p in [OS.get_environment("APPDATA"),OS.get_environment("LOCALAPPDATA"),OS.get_environment("TEMP"),OS.get_environment("TMP"),OS.get_temp_dir(),OS.get_config_dir(),OS.get_cache_dir(),OS.get_user_data_dir(),ProjectSettings.globalize_path("user://")]:
\t\tok = ok and (norm(p) == base or norm(p).begins_with(base+"/"))
\tif not ok: OS.crash("Historical case is not isolated")
\tprint("MATRIX_START ",OS.get_process_id()," ",DisplayServer.get_name()," ",RenderingServer.get_current_rendering_method())
\tget_tree().process_frame.connect(sample)

func sample() -> void:
\tlast = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
\tif first < 0: first = last

func _exit_tree() -> void:
\tprint("MATRIX_END ",OS.get_process_id()," ",first," ",last)
'''


def child_logging(viewer, private_children=False):
    # Built-in tests already wait for their children. Preserve mode and assertions;
    # give each nested Godot its own log instead of rotating the parent's log.
    helper = 'preload("res://tests/_matrix_child.gd")'
    for p in (viewer / 'tests').glob('*.gd'):
        if p.name == 'mods_process.gd': continue
        text = p.read_text(encoding='utf-8')
        out = re.sub(r'OS\.execute\(OS\.get_executable_path\(\),\s*', helper + '.execute(', text)
        out = re.sub(r'OS\.create_process\(OS\.get_executable_path\(\),\s*', helper + '.spawn(', out)
        if private_children and p.name == 'gdext_parity.gd':
            out = out.replace('OS.execute(ProjectSettings.globalize_path(CLI),', helper+'.cli(ProjectSettings.globalize_path(CLI),')
        if out != text:
            p.write_text(out, encoding='utf-8')
    if private_children:
        shutil.copyfile(viewer / 'tests/mods_process.gd', viewer / 'tests/_matrix_child.gd')
        return
    (viewer / 'tests' / '_matrix_child.gd').write_text('''extends RefCounted

static func options(src: PackedStringArray) -> PackedStringArray:
\tvar args := src.duplicate()
\tvar sep := args.find("--")
\tif sep < 0: sep = args.size()
\tvar engine := args.slice(0,sep)
\tvar tail := args.slice(sep)
\tvar child_log := OS.get_environment("MATRIX_CASE").path_join("child-%d-%d.log" % [OS.get_process_id(),Time.get_ticks_usec()])
\tvar pos := engine.find("--log-file")
\tif pos >= 0: engine[pos+1] = child_log
\telse: engine.append_array(["--log-file",child_log])
\tif not engine.has("--headless") and not engine.has("--rendering-driver"):
\t\tengine.append_array(["--rendering-driver","opengl3_angle"])
\tengine.append_array(tail)
\treturn engine

static func execute(args: PackedStringArray, output: Array, read_stderr := false) -> int:
\treturn OS.execute(OS.get_executable_path(),options(args),output,read_stderr)

static func spawn(args: PackedStringArray) -> int:
\treturn OS.create_process(OS.get_executable_path(),options(args))
''', encoding='utf-8')


def copy_viewers(dest, phase, private_children=False):
    source = REPO / 'viewer'
    files = inventory(source)
    if phase == 'final':
        for required in ('units/units.gd', 'units/units_plane.gd', 'units/units.tscn'):
            if required not in files:
                raise ValueError('UI integration incomplete: ' + required)
    copies = {}
    for variant in ('no', 'debug'):
        base = dest / variant / 'viewer'
        for n, expected in files.items():
            p = base / n
            p.parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(source / n, p)
            if digest(p) != expected:
                raise ValueError('Changing source: ' + n)
        p = base / 'project.godot'
        text = p.read_text(encoding='utf-8')
        if text.count('[autoload]') != 1:
            raise ValueError('Unexpected project autoload layout')
        p.write_text(text.replace('[autoload]', '[autoload]\nMatrixGuard="*res://tests/_matrix_guard.gd"'), encoding='utf-8')
        (base / 'tests' / '_matrix_guard.gd').write_text(GUARD, encoding='utf-8')
        child_logging(base, private_children)
        copies[variant] = inventory(base)
    if inventory(source) != files:
        raise ValueError('Viewer changed while taking both copies')
    return files, copies


def prepare(root, phase):
    dest = root / phase
    dest.mkdir()
    files, copies = copy_viewers(dest, phase)
    binaries = {}
    for name in BINARIES:
        src, dst = REPO / name, dest / 'debug' / name
        for part in [src, *src.parents]:
            if part == REPO:
                break
            clean_path(part)
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
        binaries[name] = digest(dst)
        if digest(src) != binaries[name]:
            raise ValueError('Debug binary changed while copying')
    if phase == 'final' and binaries[BINARIES[0]] != APPROVED_DLL:
        raise ValueError('Snapshot does not contain the approved 6.12b DLL')
    data = {'sources': files, 'copies': copies, 'debug': binaries}
    (dest / 'snapshot.json').write_text(json.dumps(data, sort_keys=True), encoding='utf-8')
    print('Prepared', phase, len(files), 'viewer files;', binaries, flush=True)


def environment(base):
    env = {k: os.environ[k] for k in ('SystemRoot', 'WINDIR', 'SystemDrive', 'COMSPEC', 'PROCESSOR_ARCHITECTURE') if k in os.environ}
    for key, child in {'APPDATA': '', 'LOCALAPPDATA': 'local', 'TEMP': 'tmp', 'TMP': 'tmp',
                       'USERPROFILE': 'home', 'HOME': 'home'}.items():
        dest = base / child
        dest.mkdir(exist_ok=True)
        env[key] = str(dest)
    env.update(MATRIX_CASE=str(base), GACHA_QA_ROOT=str(base), STAGE_PICKER_QA_ROOT=str(base),
               PATH=str(Path(os.environ['SystemRoot']) / 'System32'), PYTHONDONTWRITEBYTECODE='1', PYTHONUTF8='1')
    (base / '.gacha-qa').touch(exist_ok=False)
    return env


def enter_job():
    # The worker joins *before* launching anything: closing its sole job handle on
    # timeout also stops any grandchildren. No PID enumeration or name-based kill.
    k = ctypes.WinDLL('kernel32', use_last_error=True)

    class Limits(ctypes.Structure):
        _fields_ = [('user', ctypes.c_longlong), ('job', ctypes.c_longlong), ('flags', wt.DWORD),
                    ('wsmin', ctypes.c_size_t), ('wsmax', ctypes.c_size_t), ('processes', wt.DWORD),
                    ('affinity', ctypes.c_size_t), ('priority', wt.DWORD), ('scheduling', wt.DWORD)]

    class Extended(ctypes.Structure):
        _fields_ = [('basic', Limits), ('io', ctypes.c_ulonglong * 6), ('memory', ctypes.c_size_t * 4)]

    k.CreateJobObjectW.argtypes, k.CreateJobObjectW.restype = [wt.LPVOID, wt.LPCWSTR], wt.HANDLE
    k.GetCurrentProcess.restype = wt.HANDLE
    k.GetProcessAffinityMask.argtypes = [wt.HANDLE, ctypes.POINTER(ctypes.c_size_t), ctypes.POINTER(ctypes.c_size_t)]
    k.SetInformationJobObject.argtypes = [wt.HANDLE, ctypes.c_int, wt.LPVOID, wt.DWORD]
    k.AssignProcessToJobObject.argtypes = [wt.HANDLE, wt.HANDLE]
    proc, job = k.GetCurrentProcess(), k.CreateJobObjectW(None, None)
    available, system = ctypes.c_size_t(), ctypes.c_size_t()
    if not job or not k.GetProcessAffinityMask(proc, ctypes.byref(available), ctypes.byref(system)):
        raise ctypes.WinError(ctypes.get_last_error())
    mask = available.value
    cpu = mask & -mask
    remaining = mask ^ cpu
    limits = Extended()
    limits.basic.flags = 0x2000 | 0x10 | 0x20  # kill-on-close, affinity, priority
    limits.basic.affinity = cpu | (remaining & -remaining)
    limits.basic.priority = subprocess.BELOW_NORMAL_PRIORITY_CLASS
    if os.environ.get('MATRIX_BENCHMARK') == '1':
        limits.basic.flags = 0x2000  # measure with ordinary CPU scheduling and all available cores
    if not k.SetInformationJobObject(job, 9, ctypes.byref(limits), ctypes.sizeof(limits)) or not k.AssignProcessToJobObject(job, proc):
        raise ctypes.WinError(ctypes.get_last_error())


def worker():
    import _winapi
    enter_job()
    # Popen on a GUI-subsystem executable still waits on the actual Godot PID.
    with open('child.out', 'wb') as out, open('child.err', 'wb') as err:
        p = subprocess.Popen(sys.argv[2:], stdin=subprocess.DEVNULL, stdout=out, stderr=err)
        Path('pid').write_text(str(p.pid), encoding='ascii')
        status = p.wait()
    Path('exit').write_text(str(status), encoding='ascii')
    sys.stdout.flush()
    _winapi.ExitProcess(0)


FAULT = re.compile(r'SCRIPT ERROR|(?:^|\s)(?:ERROR|WARNING):|panicked at|ObjectDB instances leaked|RID.*leak|(?:\b[1-9]\d* (?:failures?|fallos?)\b)', re.I | re.M)


def fixture_paths(o, which):
    paths = {}
    for token, path, name in [('LEGACY', o.legacy_bundle, 'bundle-all-69e-2x'), ('GACHA', o.gacha_bundle, 'bundle-all-611a-2x')]:
        if not any(token in args or (token == 'LEGACY' and n == 'memory_usagi_plane') for n, args in which.items()):
            continue
        expected = REPO / 'oracle' / 'raw' / name
        if path is None or path.absolute() != expected:
            raise ValueError(f'Pass --{token.lower()}-bundle with the accredited path {expected}')
        for p in (expected.parent.parent, expected.parent, expected, expected / 'bundle.json'):
            clean_path(p)
        paths[token] = expected
    return paths


def fixture_hash(base, cache):
    import struct
    tree = hashlib.sha256()
    count = size = 0
    for folder, dirs, files in os.walk(base, onerror=lambda exc: (_ for _ in ()).throw(exc)):
        dirs.sort(); files.sort(); folder = Path(folder)
        for n in dirs + files:
            clean_path(folder / n)
        tree.update(b'D' + folder.relative_to(base).as_posix().encode('utf-8') + b'\0')
        for n in files:
            f = folder / n
            st = f.stat(); key = (st.st_dev, st.st_ino, st.st_size, st.st_mtime_ns)
            if not st.st_ino or key not in cache:
                h = digest(f)
                if st.st_ino: cache[key] = h
            else:
                h = cache[key]
            tree.update(b'F' + f.relative_to(base).as_posix().encode('utf-8') + b'\0')
            tree.update(struct.pack('<Qq', st.st_size, st.st_mtime_ns) + bytes.fromhex(h))
            count += 1; size += st.st_size
    return dict(sha256=tree.hexdigest(), files=count, bytes=size)


def barrier(paths, target, when):
    cache = {}
    value = {k: fixture_hash(p, cache) for k, p in paths.items()}
    (target / (when + '.json')).write_text(json.dumps(value, sort_keys=True), encoding='utf-8')
    return value


@contextmanager
def lane_lock(gl):
    if not gl:
        yield
        return
    k = ctypes.WinDLL('kernel32', use_last_error=True)
    k.CreateMutexW.argtypes, k.CreateMutexW.restype = [wt.LPVOID, wt.BOOL, wt.LPCWSTR], wt.HANDLE
    k.WaitForSingleObject.argtypes, k.WaitForSingleObject.restype = [wt.HANDLE, wt.DWORD], wt.DWORD
    k.CloseHandle.argtypes = k.ReleaseMutex.argtypes = [wt.HANDLE]
    mutex = k.CreateMutexW(None, False, 'Local\\GodotGachaPlaneQA')
    if not mutex: raise ctypes.WinError(ctypes.get_last_error())
    try:
        if k.WaitForSingleObject(mutex, 0) not in (0, 0x80):
            raise ValueError('Another graphical case owns the GPU mutex')
        try: yield
        finally: k.ReleaseMutex(mutex)
    finally: k.CloseHandle(mutex)


def one(root, phase, lane, name, args, exe, run_dir, env, timeout, paths):
    gl = lane.startswith('gl')
    base = root / phase / ('debug' if lane.endswith('1') else 'no') / 'viewer'
    cap = run_dir / 'cap'
    cap.mkdir()
    subs = {'CAP': cap, **paths}
    if name == 'memory_usagi_plane':
        env['ARCADE_PAIR_TEST_BUNDLE'] = str(paths['LEGACY'])
    cli = [str(exe), '--path', str(base), '--log-file', str(run_dir / 'engine.log'), '--audio-driver', 'Dummy',
           *(['--rendering-method', 'gl_compatibility', '--rendering-driver', 'opengl3_angle'] if gl else ['--headless']),
           *[str(subs.get(a, a)) for a in args]]
    try:
        w = subprocess.run([sys.executable, '-B', str(Path(__file__).resolve()), '_worker', *cli],
                           env=env, cwd=run_dir, capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return 'fail', ['timeout: owned job stopped']
    if not (run_dir / 'exit').is_file():
        return 'error', ['worker: ' + w.stderr.decode('utf-8', 'replace')[-900:]]
    pid = (run_dir / 'pid').read_text()
    rc = int((run_dir / 'exit').read_text())
    text = '\n'.join((run_dir / f).read_bytes().decode('utf-8', 'replace') for f in ('child.out', 'child.err'))
    text = re.sub(r'\x1b\[[0-9;]*m', '', text)
    errors = [s.strip()[:300] for s in text.splitlines() if FAULT.search(s)]
    backend = r'Windows gl_compatibility' if gl else r'headless \S+'
    # The very first process_frame may be mid-transition. Some scripts even
    # quit before yielding. Their explicit checks precede the engine teardown.
    ended = re.search(rf'(?m)^MATRIX_END {pid} (-?\d+) (-?\d+)\s*$', text)
    immediate = ended and ended.groups() == ('-1', '-1') and '--script' in args
    suite_zero = re.search(r'\b0\s*(?:->|→)\s*0\b', text)
    if not re.search(rf'(?m)^MATRIX_START {pid} {backend}\s*$', text, re.I) or not ended or (
            ended[2] != '0' and not immediate and not suite_zero):
        errors.append('missing renderer, teardown or final zero-orphan witness')
    if '--script' in args and not any(s.strip() and not s.startswith(('MATRIX_', 'Godot Engine', 'OpenGL API', 'OpenGL ES', 'Initialize godot-rust')) for s in text.splitlines()):
        errors.append('no test output beyond the runtime banner and harness')
    if name.startswith('gacha_plane_'):
        _, _, lang, size = name.split('_')
        shots = 15 if gl else 0
        if not re.search(rf'(?m)^GACHA_PLANE failures=0 captures={shots} purchases=6 orphans=0->0\s*$', text):
            errors.append('missing six-purchase capsule completion marker')
        if gl and len(list(cap.glob(f'{lang}-{size}-*.png'))) != shots:
            errors.append(f'missing {shots} {lang} capsule frames at physical resolution {size}')
    for f in run_dir.glob('child-*.log'):
        log = f.read_text(encoding='utf-8', errors='replace')
        errors.extend(f.name + ': ' + s.strip()[:240] for s in log.splitlines() if FAULT.search(s))
    if VERSION not in text or gl and not re.search(r'ANGLE.*Direct3D11|Direct3D11.*ANGLE', text, re.I):
        errors.append('Godot version or ANGLE/D3D11 not attested')
    if rc != 0:
        errors.append(f'Godot exit {rc}')
    return ('fail' if errors else 'pass'), errors


def run(o):
    if not o.godot.is_absolute() or o.godot.name != 'Godot_v4.7.2-stable_win64.exe':
        raise ValueError('Use the absolute path to the 4.7.2 x64 GUI executable, even headless')
    if o.lane.startswith('gl') and not o.gpu_window:
        raise ValueError('First coordinate an exclusive graphics window')
    which = cases(o.lane)
    if o.only:
        which = {n: which[n] for n in o.only}
    if (o.root / 'PAUSE').exists():
        print('Paused; no engine or fixture reads', flush=True); return 2
    paths = fixture_paths(o, which)
    snap = o.root / o.phase
    data = json.loads((snap / 'snapshot.json').read_text(encoding='utf-8'))
    var = 'debug' if o.lane.endswith('1') else 'no'
    if o.phase == 'final' and data['debug'][BINARIES[0]] != APPROVED_DLL:
        raise ValueError('Unapproved final DLL')
    if inventory(snap / var / 'viewer') != data['copies'][var]:
        raise ValueError('Snapshot changed since preparation')
    for n in BINARIES:
        f = snap / var / n
        if (var == 'no' and f.exists()) or (var == 'debug' and digest(f) != data['debug'][n]):
            raise ValueError('Incorrect native binary in snapshot')
    target = snap / (o.lane + '-' + uuid.uuid4().hex[:8]); target.mkdir()
    print('Run:', target, flush=True)
    statuses = {}
    with lane_lock(o.lane.startswith('gl')):
        before = barrier(paths, target, 'before')
        try:
            with (target / 'results.jsonl').open('x', encoding='utf-8', buffering=1) as journal:
                for i, (name, args) in enumerate(which.items(), 1):
                    if (o.root / 'PAUSE').exists():
                        print('Paused at case boundary', flush=True); break
                    run_dir = target / str(i); run_dir.mkdir(); start = monotonic()
                    status, issues = one(o.root, o.phase, o.lane, name, args, o.godot, run_dir, environment(run_dir), o.timeout, paths)
                    print(f'{i}/{len(which)} {name} {status}', '; '.join(issues[:2]), flush=True)
                    journal.write(json.dumps(dict(case=name, lane=o.lane, phase=o.phase, status=status, issues=issues, dir=str(i), seconds=round(monotonic()-start,2))) + '\n')
                    statuses[status] = statuses.get(status, 0) + 1
                    if status == 'error': break
        finally:
            if barrier(paths, target, 'after') != before:
                raise ValueError('Bundle identity changed; this entire batch is invalid')
    print(statuses, flush=True)
    return int(statuses != {'pass': len(which)})


def main():
    p = argparse.ArgumentParser(description=__doc__)
    cmd = p.add_subparsers(dest='op', required=True)
    cmd.add_parser('manifest')
    for verb in ('prepare', 'run'):
        c = cmd.add_parser(verb)
        c.add_argument('root', type=owned)
        c.add_argument('phase', choices=('preliminary', 'final'))
        if verb == 'run':
            c.add_argument('lane', choices=COUNTS); c.add_argument('--godot', type=Path, required=True)
            c.add_argument('--only', nargs='+'); c.add_argument('--gpu-window', action='store_true')
            c.add_argument('--legacy-bundle', type=Path); c.add_argument('--gacha-bundle', type=Path)
            c.add_argument('--timeout', type=int, default=360)
    o = p.parse_args()
    if o.op == 'manifest':
        print(json.dumps({n: cases(n) for n in COUNTS}, indent=2))
    elif o.op == 'prepare':
        prepare(o.root, o.phase)
    else:
        return run(o)


if __name__ == '__main__':
    if sys.argv[1:2] == ['_worker']:
        worker()
    sys.exit(main())
