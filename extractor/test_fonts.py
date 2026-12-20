import copy
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from jsonschema import ValidationError

from apk import RAW, digest
from bundle import CORE, OPTIONAL, ROOTS, select_modules
from fonts import CmapOverflow, check_coverage, check_ttf, verify_bundle_fonts
from timelines import ffdec_home, nashorn, read_json, schema_check, write_json


HERE = Path(__file__).parent
GODOT = os.environ.get('GODOT')


def fixture(script, path, mode='base'):
    subprocess.run(nashorn(ffdec_home(), os.environ.get('JJS')) + [str(HERE / script), '--', str(path), mode], check=True)


def snapshot(root):
    return {p.relative_to(root).as_posix(): (digest(p), p.stat().st_mtime_ns) for p in root.rglob('*') if p.is_file()}


class FontsFFDec(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        RAW.mkdir(exist_ok=True, parents=True)
        tmp = tempfile.TemporaryDirectory(dir=RAW)
        cls.addClassCleanup(tmp.cleanup)
        cls.base = Path(tmp.name)
        cls.swf, cls.root = cls.base / 'fixture.swf', cls.base / 'bundle'
        fixture('font_fixture.js', cls.swf)
        run = cls.cli('export-bundle', '--modules', 'fonts', '--swf', cls.swf, '--out', cls.root)
        if run.returncode:
            raise RuntimeError(run.stderr)
        cls.manifest = read_json(cls.root / 'bundle.json')
        cls.index = verify_bundle_fonts(cls.root)

    @staticmethod
    def cli(action, *flags):
        return subprocess.run([sys.executable, '-B', str(HERE / 'extract.py'), action, *map(str, flags),
                               '--allow-unknown-hash'], capture_output=True, text=True)

    def test_inventory_files_and_diagnostics(self):
        self.assertEqual(self.manifest['modules'], {'fonts': {'index': 'fonts/index.json'}})
        self.assertEqual(self.manifest['source_swf_sha256'], digest(self.swf))
        self.assertEqual({p.name for p in self.root.iterdir()}, {'fonts', 'bundle.json'})
        folder = self.root / 'fonts'
        self.assertEqual({p.name for p in folder.iterdir()}, {'index.json', '1.ttf', '2.ttf'})
        self.assertEqual(self.index['tag_counts'], dict(DefineFont=0, DefineFont2=1, DefineFont3=2, DefineFont4=1,
            DefineFontInfo=0, DefineFontInfo2=0, DefineFontName=1, DefineFontAlignZones=0, CSMTextSettings=0,
            DefineText=1, DefineText2=1, DefineEditText=3))
        self.assertEqual(self.index['roles'], {})
        rows = {row['id']: row for row in self.index['fonts']}
        self.assertEqual(list(rows), [1, 2, 3, 4])
        sans, mono = rows[1], rows[2]
        self.assertEqual((sans['tag'], sans['symbol'], sans['name'], sans['bold'], sans['italic'], sans['glyph_count']),
                         ('DefineFont3', 'fixture.Sans', 'Fixture Sans', False, False, 4))
        self.assertEqual(sans['layout'], dict(em_square=20480, ascent=16000, descent=4000, leading=600))
        # Two static texts use it; one of the two editable references arrives through its linkage class.
        self.assertEqual((sans['static_text_refs'], sans['edit_text_refs']), (2, 1))
        self.assertEqual((mono['tag'], mono['symbol'], mono['bold'], mono['italic'], mono['layout']),
                         ('DefineFont2', None, True, True, None))
        self.assertEqual((mono['static_text_refs'], mono['edit_text_refs']), (1, 1))
        self.assertEqual({k: rows[3][k] for k in ('tag', 'glyph_count', 'diagnostic')},
                         dict(tag='DefineFont4', glyph_count=None, diagnostic='unsupported_tag'))
        self.assertEqual({k: rows[4][k] for k in ('tag', 'glyph_count', 'diagnostic')},
                         dict(tag='DefineFont3', glyph_count=0, diagnostic='no_glyphs'))
        for row in (rows[3], rows[4]):
            self.assertFalse({'file', 'format', 'sha256', 'codepoints'} & row.keys())
        units, mapping, widths = check_ttf((folder / '1.ttf').read_bytes(), 1)
        self.assertEqual((units, sans['units_per_em'], sans['codepoints'], sans['unmapped_codes']), (1024, 1024, 4, []))
        self.assertEqual({code: widths[glyph] for code, glyph in mapping.items()}, {32: 300, 65: 640, 66: 560, 241: 470})
        # A font without a space receives one from the exporter; nothing else is added.
        units, mapping, _ = check_ttf((folder / '2.ttf').read_bytes(), 2)
        self.assertEqual((set(mapping), mono['codepoints'], mono['unmapped_codes']), ({32, 48, 49}, 3, []))
        self.assertEqual(digest(folder / '2.ttf'), mono['sha256'])

    def test_table_checks(self):
        data = (self.root / 'fonts' / '1.ttf').read_bytes()
        units, mapping, widths = check_ttf(data, 1)
        self.assertEqual(check_coverage(1, [13, 32, 65, 66, 241, 8364], None, units, mapping, widths), [8364])
        with self.assertRaisesRegex(ValueError, 'ajenos'):
            check_coverage(1, [32, 65, 66], None, units, mapping, widths)
        with self.assertRaisesRegex(ValueError, r'avance distinto del tag en U\+0041'):
            check_coverage(1, [32, 65, 66, 241], [300, 700, 560, 470], units, mapping, widths)
        for damaged, reason in [(b'OTTO' + data[4:], 'firma'), (data[:200], 'directorio'), (data[:14], 'truncada'),
                                (data.replace(b'cmap', b'cmaq', 1), 'faltan tablas: cmap'),
                                (data.replace(b'\x5f\x0f\x3c\xf5', b'\x5f\x0f\x3c\xf4', 1), 'head')]:
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                check_ttf(damaged, 1)

    def test_overflow_is_a_diagnostic_without_file(self):
        swf, out = self.base / 'overflow.swf', self.base / 'overflow'
        fixture('font_fixture.js', swf, 'overflow')
        run = self.cli('export-bundle', '--modules', 'fonts', '--swf', swf, '--out', out)
        self.assertEqual(run.returncode, 0, run.stderr)
        index = verify_bundle_fonts(out)
        rows = {row['id']: row for row in index['fonts']}
        # 5: five glyphs spread over large blocks, rejected after export. 6: too many codes, never exported.
        self.assertEqual({i: (rows[i]['glyph_count'], rows[i]['diagnostic']) for i in (5, 6)},
                         {5: (5, 'cmap_overflow'), 6: (32768, 'cmap_overflow')})
        self.assertEqual(rows[5]['layout'], dict(em_square=20480, ascent=16000, descent=4000, leading=600))
        self.assertEqual({p.name for p in (out / 'fonts').iterdir()}, {'index.json', '1.ttf', '2.ttf'})
        self.assertEqual({k: v for k, v in rows[1].items() if k != 'sha256'},
                         {k: v for k, v in self.index['fonts'][0].items() if k != 'sha256'})

    def test_corrupt_indexes_and_missing_files(self):
        root = self.base / 'damaged'
        shutil.copytree(self.root, root)
        path = root / 'fonts' / 'index.json'
        exported = self.index['fonts'][0]
        for key, value in [('file', '../1.ttf'), ('file', '1.otf'), ('format', 'woff'), ('sha256', 'bad'), ('codepoints', 0),
                           ('units_per_em', 8), ('unmapped_codes', [31]), ('unmapped_codes', [65, 65]), ('glyph_count', 0),
                           ('glyph_count', None), ('tag', 'DefineFont4'), ('diagnostic', 'no_glyphs'), ('id', 0),
                           ('layout', {'em_square': 2048, 'ascent': 1, 'descent': 1, 'leading': 0}), ('extra', 1)]:
            index = copy.deepcopy(self.index)
            index['fonts'][0][key] = value
            with self.subTest(key=key, value=value), self.assertRaises(ValidationError):
                schema_check(index, 'fonts-manifest.schema.json')
        for change in [{'roles': {'Title': 1}}, {'roles': {'title': 0}}, {'roles': {'title': '1'}}, {'schema_version': 2},
                       {'source_swf_sha256': 'A' * 64}, {'tag_counts': {'DefineFont3': 2}}, {'fonts': {}},
                       {'fonts': [{k: v for k, v in exported.items() if k != 'sha256'}]},
                       {'fonts': [{**self.index['fonts'][2], 'file': '3.ttf'}]},
                       {'tag_counts': {**self.index['tag_counts'], 'DefineSound': 0}}]:
            with self.subTest(change=change), self.assertRaises(ValidationError):
                schema_check({**self.index, **change}, 'fonts-manifest.schema.json')
        missing = {k: v for k, v in self.index.items() if k != 'roles'}
        with self.assertRaises(ValidationError):
            schema_check(missing, 'fonts-manifest.schema.json')
        schema_check({**self.index, 'roles': {'title': 1, 'body': 2}}, 'fonts-manifest.schema.json')

        fonts = self.index['fonts']
        for change, reason in [({'source_swf_sha256': 'a' * 64}, 'otro SWF'), ({'fonts': fonts[:-1]}, 'incompleto'),
                               ({'fonts': fonts[:-1] + [{**fonts[3], 'id': 1}]}, 'duplicado'),
                               ({'roles': {'title': 3}}, 'Rol tipografico'), ({'roles': {'title': 77}}, 'Rol tipografico'),
                               ({'fonts': [{**fonts[0], 'codepoints': 5}, *fonts[1:]]}, 'cobertura'),
                               ({'fonts': [{**fonts[0], 'unmapped_codes': [65]}, *fonts[1:]]}, 'cobertura'),
                               ({'fonts': [{**fonts[0], 'file': '2.ttf'}, *fonts[1:]]}, 'incorrecto')]:
            write_json(path, {**self.index, **change})
            with self.subTest(change=reason), self.assertRaisesRegex(ValueError, reason):
                verify_bundle_fonts(root)
        write_json(path, {**self.index, 'roles': {'title': 1}})
        self.assertEqual(verify_bundle_fonts(root)['roles'], {'title': 1})
        write_json(path, self.index)
        ttf = path.with_name('1.ttf')
        ttf.write_bytes(ttf.read_bytes()[:1200])
        with self.assertRaisesRegex(ValueError, 'SHA-256'):
            verify_bundle_fonts(root)
        index = copy.deepcopy(self.index)
        index['fonts'][0]['sha256'] = digest(ttf)
        write_json(path, index)
        with self.assertRaisesRegex(ValueError, 'TTF 1'):
            verify_bundle_fonts(root)
        ttf.unlink()
        with self.assertRaises(FileNotFoundError):
            verify_bundle_fonts(root)
        path.unlink()
        with self.assertRaises(FileNotFoundError):
            verify_bundle_fonts(root)

    def test_bundles_without_fonts_stay_valid(self):
        self.assertEqual(select_modules('core'), CORE)
        self.assertNotIn('fonts', CORE)
        self.assertEqual(select_modules('all'), (*ROOTS, *OPTIONAL))
        self.assertEqual(select_modules('core,fonts'), (*CORE, 'fonts'))
        self.assertIn('fonts', OPTIONAL)
        visual = {'timelines': {'actor': 'trees/3.json'}, 'leaf_assets': 'leaf-assets.json'}
        legacy = {**self.manifest, 'modules': {'character': visual}}
        for modules in [legacy['modules'], {'audio': {'index': 'audio/index.json'}}, {'character': visual, **self.manifest['modules']},
                        {'audio': {'index': 'audio/index.json'}, **self.manifest['modules']}]:
            schema_check({**legacy, 'modules': modules}, 'bundle.schema.json')
        for bad in [visual, {'index': '../fonts/index.json'}, {'index': 'fonts/index.ttf'}, {'index': 'fonts/index.json', 'timelines': {}},
                    {}, 'fonts/index.json']:
            with self.subTest(bad=bad), self.assertRaises(ValidationError):
                schema_check({**legacy, 'modules': {'fonts': bad}}, 'bundle.schema.json')
        # A bundle published without the module is read exactly as before.
        out = self.base / 'sound only'
        run = self.cli('export-bundle', '--modules', 'audio', '--swf', self.swf, '--out', out)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(set(read_json(out / 'bundle.json')['modules']), {'audio'})
        self.assertIsNone(verify_bundle_fonts(out))
        self.assertFalse((out / 'fonts').exists())

    def test_extend_keeps_every_published_file(self):
        from audio import verify_bundle_audio
        shapes = self.base / 'shapes.swf'
        fixture('fixture.js', shapes, 'bundle')
        for name, swf, first, added in [('typed', self.swf, 'audio', 'fonts'), ('drawn', shapes, 'character', 'audio,fonts')]:
            with self.subTest(base=name):
                out = self.base / name
                run = self.cli('export-bundle', '--modules', first, '--swf', swf, '--out', out)
                self.assertEqual(run.returncode, 0, run.stderr)
                before, manifest = snapshot(out), read_json(out / 'bundle.json')
                run = self.cli('extend-bundle', '--modules', added, '--swf', swf, '--bundle', out)
                self.assertEqual(run.returncode, 0, run.stderr)
                self.assertIn('Bundle ampliado', run.stdout)
                after, merged = snapshot(out), read_json(out / 'bundle.json')
                del before['bundle.json']
                self.assertEqual({k: after[k] for k in before}, before)
                self.assertEqual(set(merged['modules']), {first, *added.split(',')})
                self.assertEqual({k: v for k, v in merged.items() if k != 'modules'},
                                 {k: v for k, v in manifest.items() if k != 'modules'})
                self.assertEqual(merged['modules'][first], manifest['modules'][first])
                self.assertEqual(merged['modules']['fonts'], {'index': 'fonts/index.json'})
                index = verify_bundle_fonts(out)
                verify_bundle_audio(out)
                self.assertEqual(index['source_swf_sha256'], digest(swf))
                self.assertEqual(sorted(after.keys() - before.keys() - {'bundle.json'}), sorted(
                    [f'{m}/index.json' for m in added.split(',')] + [f'fonts/{row["file"]}' for row in index['fonts'] if 'file' in row]))
        self.assertEqual([row['id'] for row in verify_bundle_fonts(self.base / 'typed')['fonts']], [1, 2, 3, 4])
        self.assertEqual({p.name for p in (self.base / 'drawn' / 'leaves').iterdir()}, {'1.png'})
        self.assertEqual(verify_bundle_fonts(self.base / 'drawn')['fonts'], [])
        self.assertEqual({p.name for p in self.base.iterdir() if p.name.startswith('tmp')}, set())

    def test_rejected_extensions_change_nothing(self):
        out = self.base / 'guarded'
        run = self.cli('export-bundle', '--modules', 'audio', '--swf', self.swf, '--out', out)
        self.assertEqual(run.returncode, 0, run.stderr)
        other = self.base / 'other.swf'
        fixture('font_fixture.js', other, 'dangling')
        before = snapshot(out)
        empty = self.base / 'not a bundle'
        empty.mkdir()
        for flags, reason in [(['--swf', other, '--bundle', out, '--modules', 'fonts'], 'distinto del origen del bundle'),
                              (['--swf', self.swf, '--bundle', out, '--modules', 'audio'], 'ya contiene: audio'),
                              (['--swf', self.swf, '--bundle', out, '--modules', 'ui'], 'autonomos'),
                              (['--swf', self.swf, '--bundle', out, '--modules', 'core,fonts'], 'autonomos'),
                              (['--swf', self.swf, '--bundle', out, '--modules', 'fonts,fonts'], '--modules'),
                              (['--swf', self.swf, '--bundle', out], '--modules'),
                              (['--bundle', out, '--modules', 'fonts'], '--apk'),
                              (['--swf', self.swf, '--bundle', out, '--modules', 'fonts', '--out', out], 'otros modos'),
                              (['--swf', self.swf, '--bundle', out, '--modules', 'fonts', '--scale', 2], 'hereda la escala'),
                              (['--swf', self.swf, '--bundle', empty, '--modules', 'fonts'], 'bundle.json'),
                              (['--swf', self.swf, '--bundle', HERE, '--modules', 'fonts'], 'directorio privado')]:
            with self.subTest(reason=reason):
                run = self.cli('extend-bundle', *flags)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn(reason, run.stderr)
                self.assertEqual(snapshot(out), before)
        self.assertEqual(list(empty.iterdir()), [])
        run = self.cli('export-bundle', '--swf', self.swf, '--out', self.base / 'never', '--bundle', out)
        self.assertIn('otros modos', run.stderr)
        self.assertFalse((self.base / 'never').exists())
        # A folder with the module name that the manifest does not declare is never merged or overwritten.
        (out / 'fonts').mkdir()
        run = self.cli('extend-bundle', '--swf', self.swf, '--bundle', out, '--modules', 'fonts')
        self.assertIn('ya contiene: fonts', run.stderr)
        self.assertEqual(list((out / 'fonts').iterdir()), [])

    def test_dangling_reference_never_publishes(self):
        swf, out = self.base / 'broken.swf', self.base / 'rejected'
        fixture('font_fixture.js', swf, 'dangling')
        run = self.cli('export-bundle', '--modules', 'fonts', '--swf', swf, '--out', out)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn('Missing font definition: 99', run.stderr)
        self.assertFalse(out.exists())

    @unittest.skipUnless(GODOT, 'Definir GODOT con el ejecutable de consola de Godot 4.7.2')
    def test_godot_loads_and_rasterizes(self):
        # Outside any project: nothing is imported and no .import file can appear next to the fonts.
        with tempfile.TemporaryDirectory(dir=self.base) as cwd:
            run = subprocess.run([GODOT, '--headless', '--script', str(HERE / 'check_fonts.gd'), '--',
                                  str(self.root / 'fonts' / 'index.json')], cwd=cwd, capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
            self.assertIn('Fuentes: 2 cargadas y rasterizadas, 0 roles', run.stdout)
            self.assertEqual(os.listdir(cwd), [])
            damaged = Path(cwd) / 'fonts'
            shutil.copytree(self.root / 'fonts', damaged)
            (damaged / '1.ttf').write_bytes(b'not a font')
            run = subprocess.run([GODOT, '--headless', '--script', str(HERE / 'check_fonts.gd'), '--',
                                  str(damaged / 'index.json')], cwd=cwd, capture_output=True, text=True)
            self.assertNotEqual(run.returncode, 0)
        self.assertEqual({p.name for p in (self.root / 'fonts').iterdir()}, {'index.json', '1.ttf', '2.ttf'})
