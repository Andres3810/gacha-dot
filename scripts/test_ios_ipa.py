"""Synthetic IPA round trip. No Apple SDK, licensed files or release builds."""

import io
import json
from pathlib import Path
import plistlib
import struct
import tempfile
import unittest
from unittest.mock import patch
from zipfile import BadZipFile, ZIP_DEFLATED, ZIP_STORED, ZipFile, ZipInfo

from build_ios import remove_empty_usage_descriptions, stage
from bundle_ios_ipa import assemble, hd_files, write_pack
from ios_archive import APP, DATA, EXE, MAIN, PUBLIC, ROOT, check_macho, pack_files, sha, verify


# A solid blue-green 2x2 VP8L image.
PIXEL = bytes.fromhex('524946461e000000574542505650384c110000002f014000000750ad7a14afff8188e87f0000')
MANIFEST = json.dumps({'schema_version': 1, 'scale': 2, 'source_swf_sha256': 'a' * 64,
                       'modules': {'ui': {'leaf_assets': 'art.json'}}}).encode()
FIXTURE = [('embedded_data/bundle.json', MANIFEST), ('embedded_data/leaves/sample.webp', PIXEL)]


def delimiter(label):
    return b'-----BEGIN ' + label + b'PRIVATE KEY-----'


# The seven parser/writer string constants in the official arm64 release template.
LITERALS = b''.join(delimiter(label) + suffix for label in (b'RSA ', b'EC ', b'')
                    for suffix in (b'\0', b'\n\0')) + delimiter(b'ENCRYPTED ') + b'\0'


def executable(*, signed=False, platform=2, minimum=15 << 16, literals=LITERALS, tail=b''):
    commands = struct.pack('<6I', 0x32, 24, platform, minimum, 0, 0)
    if signed:
        commands += struct.pack('<4I', 0x1d, 16, 0, 0)
    offset = 32 + len(commands) + 72 + 80
    length = offset + len(literals)
    commands += struct.pack('<II16s4Q4I', 0x19, 152, b'__TEXT', 0, length, 0, length, 5, 5, 1, 0)
    commands += struct.pack('<16s16s2Q8I', b'__cstring', b'__TEXT', offset, len(literals), offset, 0, 0, 0, 2, 0, 0, 0)
    header = struct.pack('<8I', 0xfeedfacf, 0x100000c, 0, 2, 2 + signed, len(commands), 0, 0)
    return header + commands + literals + tail


def shell(root, *, extra=None, **binary):
    orientations = ['UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight']
    info = dict(CFBundleIdentifier='com.gachadot.app', CFBundleExecutable='GachaDot', CFBundleDisplayName='Gacha Dot',
                CFBundlePackageType='APPL', CFBundleShortVersionString='1.0', CFBundleVersion='1',
                MinimumOSVersion='15.0', UIDeviceFamily=[1, 2], CFBundleSupportedPlatforms=['iPhoneOS'],
                UIFileSharingEnabled=True, LSSupportsOpeningDocumentsInPlace=True, UIRequiresFullScreen=True,
                UISupportedInterfaceOrientations=orientations)
    info['UISupportedInterfaceOrientations~ipad'] = orientations
    main = root / 'main.pck'
    public = {name: (ROOT / 'viewer' / name).read_bytes() for name in sorted(PUBLIC)}
    public.update({'project.binary': b'ECFG\0gachadot_ios_sidecar_v1', 'title/title.tscn.remap': b'[remap]',
                   'common/bundle.gdc': b'GDSC', 'common/ios_policy.gdc': b'GDSC',
                   'native/chara.gdextension': (ROOT / 'viewer/native/chara.gdextension').read_bytes(),
                   '.godot/extension_list.cfg': b'res://native/chara.gdextension\n'})
    if extra:
        public[extra] = b'unexpected'
    write_pack(main, public.items())
    ipa = root / 'clean.ipa'
    with ZipFile(ipa, 'x', ZIP_DEFLATED) as z:
        exe = ZipInfo(EXE, (2026, 1, 1, 0, 0, 0))
        exe.create_system = 3
        exe.external_attr = 0o100755 << 16
        z.writestr(exe, executable(**binary))
        z.writestr(APP + 'Info.plist', plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
        z.writestr(MAIN, main.read_bytes())
        z.writestr(APP + '_CodeSignature/CodeResources', b'stale')
        z.writestr(APP + 'embedded.mobileprovision', b'stale')
        z.writestr(APP + 'nested/_CodeSignature/CodeResources', b'stale')
    return ipa


def round_trip(root):
    clean = shell(root)
    output = root / 'result/bundled.ipa'
    assemble(clean, sha(clean), FIXTURE, output)
    return output


class ArchiveTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_round_trip(self):
        result = round_trip(self.root)
        clean = self.root / 'clean.ipa'
        with ZipFile(clean) as old, ZipFile(result) as new:
            self.assertIsNone(new.testzip())
            self.assertEqual(set(new.namelist()), {EXE, MAIN, APP + 'Info.plist', DATA})
            for name in (EXE, MAIN, APP + 'Info.plist'):
                self.assertEqual(old.read(name), new.read(name))
                self.assertEqual(old.getinfo(name).external_attr, new.getinfo(name).external_attr)
            self.assertEqual(new.getinfo(DATA).compress_type, ZIP_STORED)
            self.assertEqual(list(pack_files(io.BytesIO(new.read(DATA)))), FIXTURE)
        self.assertEqual(result.with_name('SHA256SUMS.txt').read_text(), f'{sha(result)}  bundled.ipa\n')
        previous = sha(result)
        assemble(clean, sha(clean), FIXTURE, result)
        self.assertEqual(sha(result), previous)
        with self.assertRaisesRegex(ValueError, 'SHA-256'):
            assemble(clean, '0' * 64, FIXTURE, result)
        with self.assertRaises(ValueError):
            assemble(clean, sha(clean), hd_files(self.root), result)
        self.assertEqual(sha(result), previous)

    def test_credentials_after_engine_literals(self):
        payload = b'notRealKeyMaterial'
        for i, marker in enumerate((delimiter(b'RSA ') + b'\n' + payload + b'\n-----END RSA PRIVATE KEY-----',
                                    delimiter(b'') + b'\r\n' + payload, delimiter(b'OPENSSH ') + b'\0',
                                    payload + delimiter(b'EC ') + b'\0',
                                    b'ghp_' + payload * 2, b'github_pat_' + payload * 3)):
            with self.subTest(i=i):
                case = self.root / str(i)
                case.mkdir()
                ipa = shell(case, literals=LITERALS + marker)
                with self.assertRaisesRegex(ValueError, EXE + r': (PEM private key|GitHub token) at byte \d+') as error:
                    verify(ipa, allow_seals=True)
                self.assertNotIn(payload.decode(), str(error.exception))

    def test_delimiter_outside_string_section(self):
        with self.assertRaisesRegex(ValueError, 'PEM private key'):
            verify(shell(self.root, tail=delimiter(b'EC ') + b'\0'), allow_seals=True)

    def test_delimiter_in_resource(self):
        ipa = shell(self.root)
        with ZipFile(ipa, 'a') as z:
            z.writestr(APP + 'Assets.car', LITERALS)
        with self.assertRaisesRegex(ValueError, 'Assets.car: PEM private key'):
            verify(ipa, allow_seals=True)

    def test_credential_before_script_compilation(self):
        source = self.root / 'repo/viewer'
        source.mkdir(parents=True)
        (source / 'sample.gd').write_bytes(b'ghs_' + b'x' * 36)
        with patch('build_ios.ROOT', source.parent), self.assertRaisesRegex(ValueError, 'sample.gd: GitHub token'):
            stage(self.root)

    def test_executable_sidecar(self):
        ipa = shell(self.root)
        pack = self.root / 'data.pck'
        write_pack(pack, FIXTURE)
        with ZipFile(ipa, 'a') as z:
            info = ZipInfo(DATA)
            info.create_system = 3
            info.external_attr = 0o100755 << 16
            z.writestr(info, pack.read_bytes())
        with self.assertRaisesRegex(ValueError, 'executable resource'):
            verify(ipa, sidecar_sha=sha(pack), allow_seals=True)

    def test_device_only(self):
        for raw in (executable(platform=7), executable(minimum=(15 << 16) + 1), executable()[:-1]):
            with self.assertRaises(ValueError):
                check_macho(raw)

    def test_xcode_resources(self):
        ipa = shell(self.root)
        resources = ['AppIcon60x60@2x.png', 'AppIcon76x76@2x~ipad.png', 'PrivacyInfo.xcprivacy', 'Assets.car',
                     'en.lproj/InfoPlist.strings', 'Launch Screen.storyboardc/Info.plist',
                     'Launch Screen.storyboardc/01J-lp-oVM-view-Ze5-6b-2t3.nib', 'PkgInfo']
        with ZipFile(ipa, 'a') as z:
            for name in resources:
                z.writestr(APP + name, b'resource')
        self.assertEqual(len(verify(ipa, allow_seals=True)), 3 + len(resources))
        with ZipFile(ipa, 'a') as z:
            z.writestr(APP + 'Frameworks/Chara.framework/Chara', b'unexpected')
        with self.assertRaisesRegex(ValueError, 'Unexpected app resource'):
            verify(ipa, allow_seals=True)

    def test_only_empty_usage_descriptions_removed(self):
        plist = self.root / 'GachaDot-Info.plist'
        plist.write_bytes(plistlib.dumps({'NSCameraUsageDescription': '', 'NSMicrophoneUsageDescription': 'Record',
                                           'CFBundleIdentifier': '$(PRODUCT_BUNDLE_IDENTIFIER)'}))
        strings = self.root / 'en.lproj/InfoPlist.strings'
        strings.parent.mkdir()
        strings.write_text('NSCameraUsageDescription = "";\nNSMicrophoneUsageDescription = "Record";\n')
        remove_empty_usage_descriptions(self.root)
        self.assertEqual(plistlib.loads(plist.read_bytes()), {'NSMicrophoneUsageDescription': 'Record',
                                                               'CFBundleIdentifier': '$(PRODUCT_BUNDLE_IDENTIFIER)'})
        self.assertEqual(strings.read_text().strip(), 'NSMicrophoneUsageDescription = "Record";')

    def test_signed_executable(self):
        with self.assertRaisesRegex(ValueError, 'Signed Mach-O'):
            verify(shell(self.root, signed=True), allow_seals=True)

    def test_data_in_main(self):
        with self.assertRaisesRegex(ValueError, 'non-public'):
            verify(shell(self.root, extra='embedded_data/sample.gdc'), allow_seals=True)

    def test_bad_pack(self):
        path = self.root / 'data.pck'
        write_pack(path, FIXTURE)
        raw = bytearray(path.read_bytes())
        raw[112] ^= 1
        with self.assertRaisesRegex(ValueError, 'checksum'):
            list(pack_files(io.BytesIO(raw)))
        with self.assertRaises((ValueError, struct.error)):
            list(pack_files(io.BytesIO(raw[:-1])))

    def test_reject_unsafe_zip(self):
        ipa = shell(self.root)
        with ZipFile(ipa, 'a') as z:
            z.writestr(APP + '../escape', b'no')
        with self.assertRaisesRegex(ValueError, 'Unsafe'):
            verify(ipa, allow_seals=True)
        ipa.write_bytes(ipa.read_bytes()[:-24])
        with self.assertRaises(BadZipFile):
            verify(ipa)


if __name__ == '__main__':
    unittest.main()
