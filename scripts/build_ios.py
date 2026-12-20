"""Project-only Godot export and unsigned device build on the macos-15 runner."""

import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

from ios_archive import (EXE, MAIN, MIB, MIN_IOS, PUBLIC, ROOT, check_credentials, check_main,
                         checksum, packed_version, require, seal, sha, verify)

ENTRY = '_gdext_rust_init'
LIB = 'libchara_gdext.a'


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def stage(work):
    project = work / 'viewer'
    project.mkdir()
    source = ROOT / 'viewer'
    inputs = PUBLIC | {'project.godot', 'export_presets.cfg', 'native/chara.gdextension',
                       'addons/embedded_data/plugin.cfg', 'addons/embedded_data/ios_icon.svg'}
    for path in source.rglob('*'):
        rel = path.relative_to(source)
        require(not path.is_symlink(), 'Linked viewer input')
        if path.is_dir() or 'tests' in rel.parts or '.godot' in rel.parts:
            continue
        require(rel.parts[0] != 'embedded_data', 'Data in clean project')
        if rel.as_posix() not in inputs and path.suffix not in {'.gd', '.uid', '.gdshader', '.tscn'}:
            continue
        dest = project / rel
        dest.parent.mkdir(exist_ok=True, parents=True)
        data = path.read_bytes()
        check_credentials(rel.as_posix(), data)
        dest.write_bytes(data)
    # Godot checks for a nonempty team even for project-only export. This is
    # not a team ID. Remove the sentinel from the generated project before Xcode.
    preset = project / 'export_presets.cfg'
    text = preset.read_text(encoding='utf-8')
    section = '[preset.2.options]'
    require(text.count(section) == 1 and 'app_store_team_id' not in text and
            f'application/min_ios_version="{MIN_IOS}"' in text, 'Unexpected iOS preset')
    preset.write_text(text.replace(section, section + '\napplication/app_store_team_id="UNSIGNED"'), encoding='utf-8')
    return project


def xcframework(project):
    archive = ROOT / 'gdext/target/aarch64-apple-ios/release' / LIB
    require(run('xcrun', 'lipo', '-archs', archive) == 'arm64', 'Bad archive architecture')
    # Rust's prebuilt std embeds newer LLVM bitcode. Inspect the native Mach-O symbols instead.
    require(ENTRY in run('xcrun', 'nm', '--no-llvm-bc', '-gU', archive).split(), 'Missing Rust initializer')
    commands = run('xcrun', 'otool', '-l', archive)
    require('__mod_init_func' in commands, 'Missing Rust registration constructors')
    versions = set(re.findall(r'\bminos\s+(\d+\.\d+(?:\.\d+)?)', commands))
    require(versions and max(map(packed_version, versions)) == packed_version(MIN_IOS), 'Bad Rust deployment target')
    print('Rust archive minimum OS versions:', sorted(versions))
    framework = project / 'native/ios/Chara.xcframework'
    framework.parent.mkdir()
    subprocess.run(['xcodebuild', '-create-xcframework', '-library', archive, '-output', framework], check=True)
    plist = framework / 'Info.plist'
    metadata = plistlib.loads(plist.read_bytes())
    library, = metadata['AvailableLibraries']
    require(library['SupportedPlatform'] == 'ios' and 'SupportedPlatformVariant' not in library
            and library['SupportedArchitectures'] == ['arm64'] and library['LibraryPath'] == LIB
            and library['LibraryIdentifier'] == 'ios-arm64', 'Unexpected Chara slice')
    # The 4.7.2 exporter classifies static slices by BinaryPath, not LibraryPath.
    require(library.setdefault('BinaryPath', LIB) == LIB, 'Unexpected Chara binary path')
    plist.write_bytes(plistlib.dumps(metadata))
    print('Chara.xcframework:', library, 'entry:', ENTRY)
    return archive


def remove_empty_usage_descriptions(product):
    # Godot emits empty placeholders even when the app uses none of these APIs.
    keys = ('NSCameraUsageDescription', 'NSMicrophoneUsageDescription', 'NSPhotoLibraryUsageDescription')
    plist = product / 'GachaDot-Info.plist'
    info = plistlib.loads(plist.read_bytes())
    for key in keys:
        if info.get(key) == '':
            del info[key]
    plist.write_bytes(plistlib.dumps(info, sort_keys=False))
    for strings in product.glob('*.lproj/InfoPlist.strings'):
        text = strings.read_text(encoding='utf-8')
        text = re.sub(r'(?m)^(?:' + '|'.join(keys) + r')\s*=\s*"";', '', text)
        strings.write_text(text, encoding='utf-8')


def export(editor, project, out):
    out.mkdir()
    for options in [('--import',), ('--export-release', 'iOS', out / 'GachaDot.zip')]:
        result = subprocess.run([editor, '--headless', '--path', project, *options], text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        print(result.stdout, flush=True)
        require(result.returncode == 0 and not re.search(r'(?:SCRIPT ERROR|ERROR):', result.stdout), 'Godot failed')
    pbx = out / 'GachaDot.xcodeproj/project.pbxproj'
    text = pbx.read_text(encoding='utf-8')
    text = re.sub(r'(?m)^\s*(?:DevelopmentTeam|DEVELOPMENT_TEAM) = UNSIGNED;\s*$', '', text)
    callback = (out / 'GachaDot/dummy.cpp').read_text(encoding='utf-8')
    require('add_apple_embedded_platform_init_callback(gdext_rust_init_init)' in callback and
            'register_dynamic_symbol((char *)"gdext_rust_init", (void *)gdext_rust_init)' in callback,
            'Missing Godot static registration callback')
    require('UNSIGNED' not in text and 'Chara.xcframework' in text and 'GachaDot.pck in Resources' in text
            and 'CodeSignOnCopy' not in text and 'IPHONEOS_DEPLOYMENT_TARGET = ' + MIN_IOS + ';' in text,
            'Unexpected generated Xcode project')
    # Godot permits an undefined initializer for dynamic frameworks. This one is static.
    text = text.replace('-Wl,-U,' + ENTRY, '-Wl,-u,' + ENTRY)
    require('-Wl,-u,' + ENTRY in text, 'Missing static link flag')
    pbx.write_text(text, encoding='utf-8')
    remove_empty_usage_descriptions(out / 'GachaDot')
    print('Exported main PCK entries:', check_main((out / 'GachaDot.pck').read_bytes()))
    return pbx.parent


def build(work, project, archive):
    exported, = project.parent.rglob('Chara.xcframework/ios-arm64/' + LIB)
    require(sha(exported) == sha(archive), 'Godot changed the Rust archive')
    schemes = json.loads(run('xcodebuild', '-project', project, '-list', '-json'))['project']['schemes']
    require('GachaDot' in schemes, 'Missing GachaDot scheme')
    native = re.search(r'native-static-libs: (.+)', (work / 'static.log').read_text())
    require(native and re.fullmatch(r'[A-Za-z0-9_. -]+', native[1]), 'Missing Rust system link flags')
    # Export only the initializer for RTLD_SELF. Exporting every global keeps
    # unused SDL functions with unresolved platform references in libgodot.a.
    flags = f'$(inherited) -Wl,-exported_symbol,{ENTRY} {native[1]}'
    args = ['xcodebuild', '-project', project, '-scheme', 'GachaDot', '-destination', 'generic/platform=iOS',
            'ARCHS=arm64', 'DEAD_CODE_STRIPPING=YES',
            '-configuration', 'Release', '-derivedDataPath', work / 'derived',
            'CODE_SIGNING_ALLOWED=NO', 'CODE_SIGNING_REQUIRED=NO', 'CODE_SIGN_IDENTITY=', 'DEVELOPMENT_TEAM=',
            'CODE_SIGN_ENTITLEMENTS=', 'ONLY_ACTIVE_ARCH=NO', 'IPHONEOS_DEPLOYMENT_TARGET=' + MIN_IOS,
            'OTHER_LDFLAGS=' + flags, 'LD_GENERATE_MAP_FILE=YES', 'LD_MAP_FILE_PATH=' + str(work / 'link.map')]
    settings, = [s['buildSettings'] for s in json.loads(run(*args, '-showBuildSettings', '-json'))
                 if s['target'] == 'GachaDot']
    for key, value in {'ARCHS': 'arm64', 'PLATFORM_NAME': 'iphoneos', 'IPHONEOS_DEPLOYMENT_TARGET': MIN_IOS,
                       'CODE_SIGNING_ALLOWED': 'NO', 'CODE_SIGNING_REQUIRED': 'NO', 'DEAD_CODE_STRIPPING': 'YES',
                       'TARGETED_DEVICE_FAMILY': '1,2', 'WRAPPER_NAME': 'GachaDot.app',
                       'PRODUCT_BUNDLE_IDENTIFIER': 'com.gachadot.app'}.items():
        require(settings[key].replace(' ', '') == value, 'Unexpected Xcode setting: ' + key)
    effective = settings['OTHER_LDFLAGS']
    require('-Wl,-u,' + ENTRY in effective and '-Wl,-exported_symbol,' + ENTRY in effective
            and '-export_dynamic' not in effective, 'Unexpected static link flags')
    print('Device settings verified, linker flags:', flags, flush=True)
    subprocess.run([*args, 'build'], check=True)
    link = (work / 'link.map').read_text(errors='replace')
    require(LIB in link and ENTRY in link, 'No static bridge in link map')
    return Path(settings['TARGET_BUILD_DIR']) / settings['WRAPPER_NAME']


def package(work, app, main_pack):
    exe = app / 'GachaDot'
    require(sha(app / 'GachaDot.pck') == sha(main_pack), 'Xcode changed the main PCK')
    for path in sorted(app.rglob('*'), reverse=True):
        require(not path.is_symlink(), 'Symlink in app')
        if seal(path.relative_to(app).as_posix()):
            path.rmdir() if path.is_dir() else path.unlink()
    if 'LC_CODE_SIGNATURE' in run('xcrun', 'otool', '-l', exe):
        subprocess.run(['codesign', '--remove-signature', exe], check=True)
    print(run('file', exe), run('xcrun', 'lipo', '-info', exe))
    require(run('xcrun', 'lipo', '-archs', exe) == 'arm64', 'Non-device executable')
    require(run('xcrun', 'nm', '-gU', exe).split().count(ENTRY) == 1 and
            ENTRY in run('xcrun', 'dyld_info', '-exports', exe).split(), 'Initializer not exported for RTLD_SELF')
    deps = run('xcrun', 'otool', '-L', exe)
    require(all(s.strip().startswith(('/System/Library/', '/usr/lib/')) for s in deps.splitlines()[1:]),
            'Unexpected dynamic dependency')
    require('OpenGLES.framework/' in deps, 'Template lacks the required Apple OpenGL ES driver')
    print(deps, '\nVerified static', ENTRY, 'and no embedded frameworks')
    print(run('plutil', '-lint', app / 'Info.plist'))
    dest = work / 'candidate'
    dest.mkdir()
    ipa = dest / 'gachadot-ios-clean.ipa'
    with ZipFile(ipa, 'x', allowZip64=False) as z:
        for path in sorted(app.rglob('*')):
            if path.is_file():
                info = ZipInfo.from_file(path, 'Payload/' + path.relative_to(app.parent).as_posix())
                info.date_time = (1980, 1, 1, 0, 0, 0)
                info.compress_type = ZIP_DEFLATED
                with path.open('rb') as src, z.open(info, 'w') as dst:
                    shutil.copyfileobj(src, dst, MIB)
    require(5 * MIB <= ipa.stat().st_size <= 160 * MIB, 'Unexpected clean IPA size')
    members = verify(ipa)
    require(members[MAIN][0] == sha(main_pack) and members[EXE][0] == sha(exe), 'Archive changed resources')
    print('Clean bytes:', ipa.stat().st_size)
    checksum(ipa)
    dest.rename(work / 'verified')


def main():
    work = Path(os.environ['RUNNER_TEMP'])
    require(os.environ['IPHONEOS_DEPLOYMENT_TARGET'] == MIN_IOS, 'Rust deployment target mismatch')
    project = stage(work)
    host = work / 'host/libchara_gdext.dylib'
    host.parent.mkdir()
    shutil.copyfile(ROOT / 'gdext/target/debug' / host.name, host)
    with (project / 'native/chara.gdextension').open('a', encoding='utf-8') as f:
        f.write('\nmacos.debug.arm64 = "res://../host/libchara_gdext.dylib"\n')
    archive = xcframework(project)
    out = work / 'export'
    xcode = export(work / 'Godot.app/Contents/MacOS/Godot', project, out)
    app = build(work, xcode, archive)
    package(work, app, out / 'GachaDot.pck')


if __name__ == '__main__':
    main()
