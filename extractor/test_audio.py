import copy
from shutil import copytree
import struct
import subprocess
import sys
import tempfile
import unittest
import wave
from pathlib import Path

from jsonschema import ValidationError

from apk import RAW, digest
from audio import verify_bundle_audio
from bundle import CORE, select_modules
from timelines import read_json, schema_check, write_json


def tag(code, payload=b''):
    return struct.pack('<H', code * 64 + min(63, len(payload))) + (
        struct.pack('<I', len(payload)) if len(payload) >= 63 else b'') + payload


def sound_fixture(path, dangling=False):
    def sound(i, flags, n, data):
        return tag(14, struct.pack('<HBI', i, flags, n) + data)

    # Two silent MPEG-1 Layer III frames, 128 kbps at 44100 Hz, no side info or main data bits set.
    mp3 = (bytes.fromhex('fffb9000') + bytes(413)) * 2
    pcm = struct.pack('<16h', *range(-8, 8))
    # ADPCM: 2-bit codes, mono initial sample + step index, then three zero deltas.
    definitions = (sound(30, 0x2f, 2304, b'\0\0' + mp3) + sound(2, 0x36, 16, pcm) +
                   sound(3, 0x16, 4, bytes(4)) + sound(4, 0x76, 16, bytes(8)))
    links = tag(76, struct.pack('<HH', 1, 30) + b'titlemusic\0')
    child = tag(15, struct.pack('<HB', 99 if dangling else 2, 0)) + tag(89, b'titlemusic\0\0')
    child += tag(45, b'\x06\x06\x10\0') + tag(19, pcm) + tag(1) + tag(0)
    body = bytes.fromhex('080000180100') + definitions + tag(39, struct.pack('<HH', 5, 1) + child) + links + tag(1) + tag(0)
    path.write_bytes(b'FWS\x0b' + struct.pack('<I', len(body) + 8) + body)
    return mp3, pcm


class AudioFFDec(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        RAW.mkdir(exist_ok=True, parents=True)
        tmp = tempfile.TemporaryDirectory(dir=RAW)
        cls.addClassCleanup(tmp.cleanup)
        cls.base = Path(tmp.name)
        cls.swf, cls.root = cls.base / 'fixture.swf', cls.base / 'bundle'
        cls.mp3, cls.pcm = sound_fixture(cls.swf)
        run = cls.cli(cls.swf, cls.root)
        if run.returncode:
            raise RuntimeError(run.stderr)
        cls.manifest = read_json(cls.root / 'bundle.json')
        cls.index = verify_bundle_audio(cls.root)

    @staticmethod
    def cli(swf, out):
        return subprocess.run([sys.executable, '-B', str(Path(__file__).with_name('extract.py')), 'export-bundle',
            '--modules', 'audio', '--swf', str(swf), '--out', str(out), '--allow-unknown-hash'], capture_output=True, text=True)

    def test_native_files_timeline_and_diagnostics(self):
        self.assertEqual(set(self.manifest['modules']), {'audio'})
        self.assertEqual(self.manifest['source_swf_sha256'], digest(self.swf))
        self.assertEqual({p.name for p in self.root.iterdir()}, {'audio', 'bundle.json'})
        self.assertEqual(self.index['tag_counts'], dict(DefineSound=4, StartSound=1, StartSound2=1, DefineButtonSound=0,
            SoundStreamHead=0, SoundStreamHead2=1, SoundStreamBlock=1))
        self.assertEqual(self.index['stream_status'], 'unsupported_blocks')
        rows = {s['id']: s for s in self.index['sounds']}
        self.assertEqual((rows[30]['symbol'], rows[30]['category'], rows[30]['role']), ('titlemusic', None, None))
        self.assertEqual({i for i, row in rows.items() if row['timeline_ref']}, {2, 30})
        self.assertIsNone(rows[2]['symbol'])
        self.assertEqual(rows[4]['diagnostic'], 'unsupported_codec')
        folder = self.root / 'audio'
        self.assertEqual({p.name for p in folder.iterdir()}, {'index.json', '2.wav', '3.wav', '30.mp3'})
        self.assertEqual((folder / '30.mp3').read_bytes(), self.mp3)
        for id, n in [(2, 16), (3, 4)]:
            with wave.open(str(folder / rows[id]['file'])) as wav:
                self.assertEqual((wav.getframerate(), wav.getnchannels(), wav.getsampwidth(), wav.getnframes()), (11025, 1, 2, n))
                if id == 2:
                    self.assertEqual(wav.readframes(n), self.pcm)

    def test_corrupt_manifests_and_missing_files(self):
        root = self.base / 'damaged'
        copytree(self.root, root)
        path = root / 'audio' / 'index.json'
        for key, value in [('file', '../30.mp3'), ('codec_id', 2), ('format', 'ogg'), ('sha256', 'bad'), ('channels', 0)]:
            index = copy.deepcopy(self.index)
            index['sounds'][0][key] = value
            with self.subTest(key=key), self.assertRaises(ValidationError):
                schema_check(index, 'audio-manifest.schema.json')
        for key, value in [('source_swf_sha256', 'a' * 64), ('stream_status', 'absent'), ('sounds', self.index['sounds'][:1]),
                           ('sounds', self.index['sounds'][:-1] + self.index['sounds'][:1])]:
            write_json(path, {**self.index, key: value})
            with self.subTest(key=key), self.assertRaises(ValueError):
                verify_bundle_audio(root)
        write_json(path, self.index)
        mp3 = path.with_name('30.mp3')
        mp3.write_bytes(self.mp3[:-1])
        with self.assertRaisesRegex(ValueError, 'SHA-256'):
            verify_bundle_audio(root)
        index = copy.deepcopy(self.index)
        index['sounds'][-1]['sha256'] = digest(mp3)
        write_json(path, index)
        with self.assertRaisesRegex(ValueError, 'truncada'):
            verify_bundle_audio(root)
        mp3.unlink()
        with self.assertRaises(FileNotFoundError):
            verify_bundle_audio(root)
        path.unlink()
        with self.assertRaises(FileNotFoundError):
            verify_bundle_audio(root)

    def test_visual_only_and_mixed_contracts(self):
        self.assertEqual(select_modules('core,audio'), (*CORE, 'audio'))
        entry = {'timelines': {'board': 'tree.json'}, 'leaf_assets': 'leaves.json'}
        for name in ('character', 'minigames', 'combat'):
            schema_check({**self.manifest, 'modules': {name: entry}}, 'bundle.schema.json')
            schema_check({**self.manifest, 'modules': {name: entry, **self.manifest['modules']}}, 'bundle.schema.json')
        for bad in [entry, {'index': '../bad.json'}, {'index': 'audio/index.json', 'timelines': {}}]:
            with self.assertRaises(ValidationError):
                schema_check({**self.manifest, 'modules': {'audio': bad}}, 'bundle.schema.json')

    def test_dangling_start_never_publishes(self):
        swf, root = self.base / 'broken.swf', self.base / 'rejected'
        sound_fixture(swf, dangling=True)
        run = self.cli(swf, root)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn('Missing DefineSound: 99', run.stderr)
        self.assertFalse(root.exists())
