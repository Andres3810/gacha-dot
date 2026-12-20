"""Export and verify one Godot 4.7.2 arm64 release on Windows. See the root README.md."""

import argparse
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
from zipfile import ZIP_STORED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
VIEWER = ROOT / 'viewer'
ABI = 'lib/arm64-v8a/'
LIB = 'libchara_gdext.so'
DATA = 'assets/embedded_data/'
MEDIA = {'.webp', '.mp3', '.ttf', '.png'}
PUBLIC = {'data/news.json', 'data/arcade_stage.json', 'data/combat_stage.json'}
TEMPLATE_SHA = '6d1bb2cfa126a1b1c87e064a35b3cbd181bef0ec784dec1efd1d64dffa8be6cb'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def regular_files(root, excluded=()):
    for folder, dirs, files in root.walk():
        dirs[:] = [n for n in dirs if n not in excluded]
        for name in dirs + files:
            p = folder / name
            require(not p.is_symlink() and not p.is_junction(), f'Link in input: {p}')
        for name in files:
            p = folder / name
            require(p.is_file(), f'Not a regular file: {p}')
            yield p


def run(args, env):
    result = subprocess.run(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            encoding='utf-8', errors='replace', check=False)
    faults = [s for s in result.stdout.splitlines() if re.search(r'(?:SCRIPT ERROR|ERROR):', s)]
    if result.returncode or faults:
        raise RuntimeError(f'{Path(args[0]).name} ({result.returncode}): ' + '\n'.join(faults[:5] + result.stdout.splitlines()[-30:]))
    return result.stdout


def stage_project(work):
    project = work / 'viewer'
    for p in regular_files(VIEWER, {'.godot', 'tests', 'build'}):
        rel = p.relative_to(VIEWER)
        if not (p.suffix in {'.gd', '.gdshader', '.tscn', '.uid', '.gdextension'} or
                rel.as_posix() in PUBLIC | {'project.godot', 'export_presets.cfg', 'addons/embedded_data/plugin.cfg', 'addons/embedded_data/android_icon.svg', 'native/' + LIB}):
            continue
        dest = project / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(p, dest)
    # In the disposable export project only: the Windows editor can index the extension.
    dll = Path('gdext/target/debug/chara_gdext.dll')
    (work / dll).parent.mkdir(parents=True)
    shutil.copyfile(ROOT / dll, work / dll)
    return project


def prepare_template(src, dest):
    require(sha(src) == TEMPLATE_SHA, 'Unexpected official Android release template')
    # Godot preserves AAPT compression for template entries. Change storage, not their bytes.
    with ZipFile(src) as base, ZipFile(dest, 'x') as out:
        for info in base.infolist():
            raw = base.read(info)
            if info.filename.endswith(('.so', '.webp', '.mp3')):
                info.compress_type = ZIP_STORED
            out.writestr(info, raw)


def verify(apk, original, bundle, native_sha, sign_tool, build, env):
    cert = run([*sign_tool, 'verify', '--verbose', '--print-certs', apk], env)
    for version in (2, 3):
        require(re.search(rf'Verified using v{version} scheme .*: true', cert), f'Missing v{version} signature')
    print(cert.strip())
    run([build / 'zipalign.exe', '-c', '-P', '16', '-v', '4', apk], env)
    badging = run([build / 'aapt2.exe', 'dump', 'badging', apk], env)
    manifest = run([build / 'aapt2.exe', 'dump', 'xmltree', apk, '--file', 'AndroidManifest.xml'], env)
    for token in ("name='com.gachadot.app' versionCode='1' versionName='1.0'", "application-label:'Gacha Dot'",
                  "minSdkVersion:'24'", "targetSdkVersion:'36'", "native-code: 'arm64-v8a'"):
        require(token in badging, 'Manifest mismatch: ' + token)
    perms = [s for s in badging.splitlines() if s.startswith('uses-permission')]
    require(not perms, 'Unexpected permissions: ' + str(perms))
    require(re.search(r':screenOrientation\(0x0101001e\)=(?:11|0x0*b)\b', manifest), 'Expected userLandscape')
    print('\n'.join(s for s in badging.splitlines() if s.startswith(('package:', 'application-label:', 'minSdkVersion:', 'targetSdkVersion:', 'native-code:'))))
    require(apk.stat().st_size < 2**31, 'APK exceeds 2 GiB')
    with ZipFile(original) as base, ZipFile(apk) as z, apk.open('rb') as raw:
        names = set(z.namelist())
        require(len(names) == len(z.infolist()), 'Duplicate ZIP names')
        require({n for n in names if n.startswith('lib/')} == {n for n in base.namelist() if n.startswith(ABI)} | {ABI + LIB}, 'Unexpected native libraries')
        require(hashlib.sha256(z.read(ABI + LIB)).hexdigest() == native_sha, 'Native library checksum differs')
        require(z.read('assets/data/news.json') == (VIEWER / 'data/news.json').read_bytes(), 'news.json differs')
        for n in ('assets/native/chara.gdextension', 'assets/.godot/extension_list.cfg'):
            require(n in names, 'Missing ' + n)
        require(b'res://native/chara.gdextension' in z.read('assets/.godot/extension_list.cfg'), 'Extension not registered')
        require(not any(n.startswith('assets/tests/') or n.lower().endswith(('.dll','.exe','.keystore','.jks','.pem','.p12')) for n in names), 'Development or private file in APK')
        expected = {DATA + p.relative_to(bundle).as_posix(): p for p in regular_files(bundle)} if bundle else {}
        require({n for n in names if n.startswith(DATA)} == expected.keys(), 'Wrong embedded inventory')
        require(not [n for n in names - expected.keys() if Path(n).suffix.lower() in MEDIA and n not in base.namelist()], 'Unexpected non-template media')
        counts = Counter(); trees = 0
        for info in z.infolist():
            n = info.filename
            if n.endswith(('.so', '.webp', '.mp3')):
                raw.seek(info.header_offset + 26)
                data_offset = info.header_offset + 30 + sum(struct.unpack('<HH', raw.read(4)))
                require(info.compress_type == ZIP_STORED and data_offset % (16384 if n.endswith('.so') else 4) == 0, 'Compression/alignment: ' + n)
            if n in expected:
                data = z.read(info)
                require(data == expected[n].read_bytes(), 'Embedded bytes differ: ' + n)
                counts[Path(n).suffix] += 1
                if n.endswith('.webp'):
                    require(data[:4] == b'RIFF' and data[8:16] == b'WEBPVP8L', 'Not lossless WebP: ' + n)
                if n.endswith('.json'):
                    doc = json.loads(data)
                    if isinstance(doc, dict) and doc.get('schemaVersion') == 2 and 'timelines' in doc: trees += 1
        if bundle:
            require(counts == {'.webp': 17099, '.mp3': 73, '.ttf': 31, '.json': 205} and trees == 188, 'Unexpected HD inventory: ' + str((counts, trees)))
        print('Embedded:', dict(counts), 'v2 trees:', trees, '; zipalign -c -P 16 -v 4: OK')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('godot', 'jdk', 'sdk', 'template'):
        parser.add_argument('--' + name, type=Path, required=True)
    parser.add_argument('--native-sha', required=True, help='Expected sha256sum from the remote build')
    parser.add_argument('--bundled', action='store_true', help='Include the authorized local lossless 2x WebP bundle')
    args = parser.parse_args()
    require(os.name == 'nt' and not os.path.lexists(VIEWER / 'embedded_data'), 'Requires a clean Windows viewer')
    require(sha(VIEWER / 'native' / LIB) == args.native_sha, 'Wrong local native library')
    build = args.sdk.resolve() / 'build-tools/36.0.0'
    sign_tool = [args.jdk.resolve() / 'bin/java.exe', '-jar', build / 'lib/apksigner.jar']
    keydir = ROOT / 'oracle/raw/android-keystore'
    key = keydir / 'gachadot-release.keystore'
    creds = json.loads((keydir / 'release-notes.json').read_text(encoding='utf-8'))
    bundle = ROOT / 'oracle/raw/bundle-all-612c-2x-webp-lossless' if args.bundled else None
    name = 'gachadot-arm64.apk' if bundle else 'gachadot-arm64-cleanroom.apk'
    dest = ROOT / 'dist' / ('android-release-bundled' if bundle else 'android-release') / name
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='export-', dir=dest.parent) as temp:
        work = Path(temp); project = stage_project(work)
        env = os.environ.copy()
        for var in ('APPDATA', 'LOCALAPPDATA', 'TEMP', 'TMP', 'USERPROFILE', 'HOME', 'ANDROID_USER_HOME'):
            directory = work / var; directory.mkdir(); env[var] = str(directory)
        env.update(JAVA_HOME=str(args.jdk.resolve()), ANDROID_HOME=str(args.sdk.resolve()))
        env['PATH'] = str(args.jdk.resolve() / 'bin') + os.pathsep + env['PATH']
        settings = Path(env['APPDATA']) / 'Godot'; settings.mkdir()
        (settings / 'editor_settings-4.7.tres').write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n' + ''.join(
            f'export/android/{k} = {json.dumps(p.as_posix())}\n' for k, p in [('java_sdk_path',args.jdk.resolve()),('android_sdk_path',args.sdk.resolve()),('debug_keystore',key)]), encoding='utf-8')
        template = settings / 'export_templates/4.7.2.stable/android_release.apk'; template.parent.mkdir(parents=True)
        prepare_template(args.template, template)
        # Do not pass a password on Godot's apksigner command line on a shared machine.
        preset = project / 'export_presets.cfg'; text = preset.read_text(encoding='utf-8')
        require(text.count('package/signed=true') == 1, 'Unexpected signing preset')
        preset.write_text(text.replace('package/signed=true','package/signed=false'), encoding='utf-8')
        editor = [args.godot.resolve(), '--headless', '--path', project]
        run([*editor, '--import'], env)
        unsigned = work / 'unsigned.apk'; signed = work / name
        stage = project / 'embedded_data'
        try:
            if bundle:
                stage.mkdir(); (stage / '.gdignore').touch()
                for p in regular_files(bundle):
                    require(p.suffix in {'.json','.webp','.mp3','.ttf'}, f'Unexpected HD file: {p.name}')
                    target = stage / p.relative_to(bundle); target.parent.mkdir(exist_ok=True, parents=True); shutil.copyfile(p,target)
            run([*editor, '--export-release', 'Android', unsigned], env)
        finally:
            if stage.exists(): shutil.rmtree(stage)
        run([*sign_tool, 'sign', '--ks', key, '--ks-key-alias', creds['alias'], '--ks-pass', 'env:GACHADOT_SIGN_PASS',
             '--v2-signing-enabled', 'true', '--v3-signing-enabled', 'true', '--v4-signing-enabled', 'false', '--out', signed, unsigned],
            {**env, 'GACHADOT_SIGN_PASS': creds['password']})
        verify(signed, args.template, bundle, args.native_sha, sign_tool, build, env)
        signed.replace(dest)
    print(dest, dest.stat().st_size, sha(dest))


if __name__ == '__main__':
    main()
