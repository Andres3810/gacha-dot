import copy
import os
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

from jsonschema import Draft202012Validator, ValidationError
from PIL import Image

from apk import RAW, SPEC, digest
from bundle import CORE, OPTIONAL, ROOTS, extend_bundle, select_modules
from leaves import timeline_ids, validate_index
from presets import CATALOG, INDEX, OBJECTS, verify_bundle_presets
from test_presets import synthetic_catalog, synthetic_index, synthetic_objects, synthetic_swf
from test_combat_data import synthetic_index as combat_index, synthetic_writes
from test_gacha_data import synthetic_facts
from gacha_data import project as gacha_index
from test_units_data import synthetic_units
from test_extra_slots import synthetic_reserve_writes
from extra_slots import project as extra_index
from units_data import project as units_index
from timelines import ffdec_home, nashorn, read_json, read_tree_v2, schema_check, write_json


class BundleSchemas(unittest.TestCase):
    def test_optional_studio_document(self):
        visual = {'timelines': {'chat': 'studio/trees/31374.json'}, 'leaf_assets': 'studio-leaf-assets.json'}
        manifest = dict(schema_version=1, source_swf_sha256='a'*64, scale=2, modules={'studio': visual})
        validator = Draft202012Validator(read_json(SPEC / 'bundle.schema.json'))
        validator.validate(manifest)
        self.assertNotIn('studio', select_modules('core'))
        self.assertIn('studio', select_modules('all'))
        for bad in ({'index': 'studio/index.json'}, {**visual, 'timelines': {}},
                    {**visual, 'leaf_assets': '../leaf-assets.json'}):
            with self.subTest(bad=bad), self.assertRaises(ValidationError):
                validator.validate({**manifest, 'modules': {'studio': bad}})

    def test_optional_ui_roles_keep_v1_paths(self):
        legacy = {role: f'trees/{root}.json' for role, root in ROOTS['ui'].items()
                  if role in ('top_bar', 'slots', 'navigation', 'customizer', 'background_picker', 'palette')}
        entry = {'timelines': legacy.copy(), 'leaf_assets': 'leaf-assets.json'}
        manifest = {'schema_version': 1, 'source_swf_sha256': '0' * 64, 'scale': 1, 'modules': {'ui': entry}}
        schema = read_json(SPEC / 'bundle.schema.json')
        validator = Draft202012Validator(schema)
        validator.validate(manifest)
        declared = schema['properties']['modules']['properties']['ui']['properties']['timelines']['properties']
        self.assertEqual(declared.keys(), ROOTS['ui'].keys() - legacy.keys())
        for role in declared:
            entry['timelines'] = {**legacy, role: 'optional/tree.json'}
            validator.validate(manifest)
            for invalid in (42, '../tree.json'):
                entry['timelines'][role] = invalid
                with self.subTest(role=role, invalid=invalid), self.assertRaises(ValidationError):
                    validator.validate(manifest)
        del entry['leaf_assets']
        entry['timelines'] = legacy
        with self.assertRaises(ValidationError):
            validator.validate(manifest)

    def test_every_schema(self):
        sha = 'a' * 64
        tree = {'rootSymbolId': 3, 'swfSha256': sha, 'timelines': [
            {'symbolId': 3, 'className': None, 'frames': [{'number': 1, 'labels': [], 'placements': []}]}]}
        fields = read_json(SPEC / 'character-state.schema.json')['$defs']['character']['properties']
        state = {'slotId': 1, 'character': {k: v['default'] if 'default' in v else v['x-defaultBySlot']['1']
                                            for k, v in fields.items()}, 'frameRequests': [],
                 'studio': dict(actorPresence=1, studioFacing=1, chatText='', studioZoomStep=1, sceneX=80, sceneY=414),
                 'runtime': {'updateScope': 1, 'emoteHeightOffset': 1, 'tintStrength': 0,
                             'pass': dict(studioPoseUpdate=1, studioBankOffset=1, studioBlinkCountdown=0)}}
        entry = {'timelines': {'actor': 'trees/3.json'}, 'leaf_assets': 'leaf-assets.json'}
        bundle = {'schema_version': 1, 'source_swf_sha256': sha, 'scale': 2, 'modules': {'character': entry}}
        cases = {'bundle.schema.json': (bundle, 'schema_version', 2),
                 'extra-slots.schema.json': (extra_index(synthetic_reserve_writes(), sha), 'names', []),
                 'units-data.schema.json': (units_index(synthetic_units(), sha), 'levels', []),
                 'gacha-data.schema.json': (gacha_index(synthetic_facts(), sha), 'pools', {}),
                 'combat-data.schema.json': (combat_index(), 'story', {}),
                 'initial-slots.schema.json': (synthetic_index(), 'slots', []),
                 'preset-catalog.schema.json': (synthetic_catalog(), 'clubs', []),
                 'preset-objects.schema.json': (synthetic_objects(), 'objects', []),
                 'arcade-messages.schema.json': (dict(schema_version=1, source_swf_sha256=sha, intro=[], roll=[]), 'roll', ['unbound']),
                 'texts-manifest.schema.json': (dict(schema_version=1, source_swf_sha256=sha, texts=[],
                     tag_counts=dict.fromkeys(('DefineText', 'DefineText2', 'DefineEditText'), 0)), 'texts', {}),
                 'audio-manifest.schema.json': (dict(schema_version=1, source_swf_sha256=sha, sounds=[],
                     tag_counts=dict.fromkeys(('DefineSound', 'StartSound', 'StartSound2', 'DefineButtonSound',
                         'SoundStreamHead', 'SoundStreamHead2', 'SoundStreamBlock'), 0), stream_status='absent'), 'sounds', {}),
                 'fonts-manifest.schema.json': (dict(schema_version=1, source_swf_sha256=sha, roles={}, fonts=[],
                     tag_counts=dict.fromkeys(('DefineFont', 'DefineFont2', 'DefineFont3', 'DefineFont4', 'DefineFontInfo',
                         'DefineFontInfo2', 'DefineFontName', 'DefineFontAlignZones', 'CSMTextSettings', 'DefineText',
                         'DefineText2', 'DefineEditText'), 0)), 'fonts', {}),
                 'character-state.schema.json': (state, 'slotId', 0),
                 'asset-manifest.schema.json': (dict(schemaVersion=1, swfSha256=sha, assets=[]), 'assets', {}),
                 'leaf-assets.schema.json': (dict(schemaVersion=1, swfSha256=sha, assets={}, unsupported={}), 'scale', 0),
                 'layer-tree.schema.json': (dict(tree, schemaVersion=1), 'rootSymbolId', 0),
                 'layer-tree.schema.v2.json': (dict(tree, schemaVersion=2), 'schemaVersion', 1)}
        self.assertEqual(set(cases), {p.name for p in SPEC.glob('*.schema*.json')})
        for name, (valid, key, bad) in cases.items():
            with self.subTest(schema=name):
                schema = read_json(SPEC / name)
                self.assertEqual(schema['$schema'], 'https://json-schema.org/draft/2020-12/schema')
                Draft202012Validator.check_schema(schema)
                validator = Draft202012Validator(schema)
                validator.validate(valid)
                with self.assertRaises(ValidationError):
                    validator.validate({**valid, key: bad})
        for key, value in [('modules', {}), ('modules', {'other': entry}), ('modules', {'memory_match': entry}),
                           ('modules', {'memory_match': {'clip_map': 'clips.json'}}), ('scale', 3),
                           ('source_swf_sha256', 'z' * 64)]:
            with self.subTest(key=key, value=value), self.assertRaises(ValidationError):
                schema_check({**bundle, key: value}, 'bundle.schema.json')
        for path in ('/x.json', 'C:/x.json', '../x.json', 'x/./y.json', 'x\\y.json', 'x//y.json',
                     'x.json\n', 'con.json', 'folder/lpt1/tree.json'):
            bad = copy.deepcopy(bundle)
            bad['modules']['character']['timelines']['actor'] = path
            with self.subTest(path=path), self.assertRaises(ValidationError):
                schema_check(bad, 'bundle.schema.json')


class BundleFFDec(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Synthetic inputs never need the game. Match the private output policy of the CLI.
        RAW.mkdir(parents=True, exist_ok=True)
        tmp = tempfile.TemporaryDirectory(dir=RAW)
        cls.addClassCleanup(tmp.cleanup)
        cls.base = Path(tmp.name)
        cls.swf = cls.base / 'test.swf'
        subprocess.run(nashorn(ffdec_home(), os.environ.get('JJS')) + [str(Path(__file__).with_name('fixture.js')),
                       '--', str(cls.swf), 'bundle'], check=True)
        cls.apk = cls.base / 'test.apk'
        with zipfile.ZipFile(cls.apk, 'w') as z:
            z.writestr('assets/decoy.swf', b'not the AIR entry')
            z.writestr('assets/META-INF/AIR/application.xml',
                       '<application xmlns="urn:fixture"><initialWindow><content>movie.swf</content></initialWindow></application>')
            z.write(cls.swf, 'assets/movie.swf')

    def cli(self, *flags):
        return subprocess.run([sys.executable, '-B', str(Path(__file__).with_name('extract.py')), 'export-bundle',
                               *map(str, flags)], capture_output=True, text=True)

    def test_all_with_synthetic_audited_catalog(self):
        import struct
        import zlib
        from bundle import export_bundle, optional_module

        movie = self.base / 'all-with-pool.swf'
        subprocess.run(nashorn(ffdec_home(), os.environ.get('JJS')) + [str(Path(__file__).with_name('fixture.js')),
                       '--', str(movie), 'bundle-all'], check=True)
        constants = synthetic_swf(self.base / 'pool-only.swf')
        raw = movie.read_bytes()
        self.assertIn(raw[:3], (b'FWS', b'CWS'))
        body = zlib.decompress(raw[8:]) if raw[:3] == b'CWS' else raw[8:]
        self.assertEqual(body[-2:], b'\0\0')
        body = body[:-2] + constants + body[-2:]
        movie.write_bytes(b'FWS' + raw[3:4] + struct.pack('<I', len(body)+8) + body)
        out = self.base / 'all-with-catalog'

        # The synthetic SWF is audited only for this test's preset selectors, not other modules' inventories.
        def for_fixture(name):
            exporter, verifier = optional_module(name)
            return (lambda *args: exporter(*args[:-1], name in ('presets', 'combat_data', 'gacha_data', 'units_data', 'extra_slots'))), verifier

        with (patch('bundle.AUDITED', digest(movie)), patch('bundle.optional_module', side_effect=for_fixture),
              patch('combat_data.read_writes', return_value=synthetic_writes()),
              patch('units_data.read_facts', return_value=synthetic_units()),
              patch('extra_slots.read_writes', return_value=synthetic_reserve_writes()),
              patch('gacha_data.read_facts', return_value=synthetic_facts())):
            manifest = export_bundle(apk=None, swf=movie, output=out, ffdec=ffdec_home(), jjs=os.environ.get('JJS'),
                                    scale=2, modules='all', allow_unknown_hash=False)
        self.assertEqual(set(manifest['modules']), set(select_modules('all')))
        self.assertEqual(manifest['modules']['presets'], {'index': INDEX, 'catalog': CATALOG, 'objects': OBJECTS})
        self.assertEqual(read_json(out / OBJECTS)['objects'], synthetic_objects()['objects'])
        self.assertEqual(verify_bundle_presets(out)['slots'], synthetic_index()['slots'])
        clubs = read_json(out / CATALOG)['clubs']
        self.assertEqual(sum('code' in e for c in clubs for e in c['entries']), 468)
        from bundle import verify_visuals
        from PIL import Image

        index = read_json(out / 'leaf-assets.json')
        shape = next(item for item in index['assets'].values() if item['type'] == 'shape' and item['width'] > 1)
        Image.new('RGBA', (1, 1)).save(out / shape['png'])
        with self.assertRaisesRegex(ValueError, 'PNG incompatible'):
            verify_visuals(out)

    def test_extended_ui_in_isolation_and_all(self):
        complete = self.base / 'complete.swf'
        subprocess.run(nashorn(ffdec_home(), os.environ.get('JJS')) + [str(Path(__file__).with_name('fixture.js')),
                       '--', str(complete), 'bundle-all'], check=True)
        for selection in ('ui', 'all'):
            out = self.base / selection
            run = self.cli('--swf', complete, '--modules', selection, '--allow-unknown-hash', '--out', out)
            self.assertEqual(run.returncode, 0, run.stderr)
            manifest = read_json(out / 'bundle.json')
            self.assertEqual(set(manifest['modules']), set(select_modules(selection)) - {'presets', 'combat_data', 'gacha_data', 'units_data', 'extra_slots'})
            if selection == 'all':
                self.assertIn('se omite presets', run.stderr)
                self.assertFalse((out / 'presets').exists())
                self.assertIn('se omite combat_data', run.stderr)
                self.assertFalse((out / 'combat_data').exists())
                self.assertIn('se omite gacha_data', run.stderr)
            ui = manifest['modules']['ui']
            self.assertEqual(ui['timelines'].keys(), ROOTS['ui'].keys())
            refs = set()
            for role, path in ui['timelines'].items():
                tree = read_tree_v2(out / path)
                self.assertEqual(tree['rootSymbolId'], ROOTS['ui'][role])
                refs |= timeline_ids(tree)
            self.assertEqual(refs, {1, 6, 7})
            index = read_json(out / ui['leaf_assets'])
            self.assertEqual(index['unsupported'], {'6': 'DefineEditText'})
            if selection == 'ui':
                validate_index(index, refs, out)
                self.assertEqual({p.stem for p in out.rglob('*.png')}, {'1', '7'})
            else:
                previous = self.base / 'ui'
                for path in ui['timelines'].values():
                    self.assertEqual(digest(out / path), digest(previous / path))

    def test_screen_delta_and_publish_failure(self):
        import bundle
        swf, out = self.base / 'delta.swf', self.base / 'incremental'
        subprocess.run(nashorn(ffdec_home(), os.environ.get('JJS')) + [str(Path(__file__).with_name('fixture.js')),
                       '--', str(swf), 'bundle-all'], check=True)
        run = self.cli('--swf', swf, '--out', out, '--modules', 'ui', '--allow-unknown-hash')
        self.assertEqual(run.returncode, 0, run.stderr)
        original = read_json(out / 'bundle.json')
        def snapshot():
            return {p.relative_to(out): (digest(p), p.stat().st_mtime_ns) for p in out.rglob('*') if p.is_file()}
        before = snapshot()
        args = dict(apk=None, swf=swf, bundle=out, ffdec=ffdec_home(), jjs=os.environ.get('JJS'), modules='screens',
                    allow_unknown_hash=True)
        replace = Path.replace
        def fail_commit(src, dst):
            if dst == out / 'bundle.json':
                raise PermissionError('manifest busy')
            return replace(src, dst)
        with patch.object(Path, 'replace', fail_commit), self.assertRaisesRegex(PermissionError, 'manifest busy'):
            extend_bundle(**args)
        self.assertEqual(snapshot(), before)
        self.assertFalse((out / 'screens').exists())
        with patch.object(bundle, 'rasterize', wraps=bundle.rasterize) as raster:
            merged = extend_bundle(**args)
            self.assertEqual(raster.call_count, 1)
            self.assertEqual(raster.call_args.args[-2:], ([24426], 1))
        entry = merged['modules']['screens']
        index = read_json(out / entry['leaf_assets'])
        self.assertEqual(entry['leaf_roots'], {'title_logo': 24426})
        refs = {24426}
        for role, path in entry['timelines'].items():
            tree = read_tree_v2(out / path)
            self.assertEqual(tree['rootSymbolId'], ROOTS['screens'][role])
            refs |= timeline_ids(tree)
        self.assertEqual(refs, {1, 6, 7, 24426})
        self.assertEqual(index['unsupported'], {'6': 'DefineEditText'})
        old = read_json(out / original['modules']['ui']['leaf_assets'])
        self.assertEqual({i: index['assets'][i] for i in ('1', '7')}, old['assets'])
        self.assertEqual(index['assets']['24426']['png'], 'screens/leaves/24426.png')
        after = snapshot()
        del before[Path('bundle.json')]
        self.assertEqual({p: after[p] for p in before}, before)
        self.assertTrue((out / index['assets']['24426']['png']).is_file())
        with self.assertRaisesRegex(ValueError, 'ya contiene'):
            extend_bundle(**args)
        before = snapshot()
        with patch.object(bundle, 'rasterize', wraps=bundle.rasterize) as raster:
            menu = extend_bundle(**{**args, 'modules': 'arcade_menu'})['modules']['arcade_menu']
            self.assertEqual(raster.call_args.args[-2:], ([4], 1))
        assets = read_json(out / menu['leaf_assets'])['assets']
        self.assertEqual(assets['24426']['png'], 'screens/leaves/24426.png')
        self.assertEqual(assets['4']['png'], 'arcade_menu/leaves/4.png')
        after = snapshot()
        self.assertTrue(all(after[p] == v for p, v in before.items() if p != Path('bundle.json')))
        with patch.object(bundle, 'rasterize', wraps=bundle.rasterize) as raster:
            play = extend_bundle(**{**args, 'modules': 'arcade_play'})['modules']['arcade_play']
            self.assertEqual(raster.call_args.args[-2:], ([], 1))
        self.assertEqual(read_json(out / play['leaf_assets'])['assets'], assets)
        self.assertEqual(read_tree_v2(out / play['timelines']['click'])['rootSymbolId'], 24492)
        final = snapshot()
        self.assertTrue(all(final[p] == v for p, v in after.items() if p != Path('bundle.json')))
        with patch.object(bundle, 'rasterize', wraps=bundle.rasterize) as raster:
            combat = extend_bundle(**{**args, 'modules': 'combat_ui'})['modules']['combat_ui']
            self.assertEqual(raster.call_args.args[-2:], (sorted(combat['leaf_roots'].values()), 1))
        index = read_json(out / combat['leaf_assets'])
        self.assertEqual(index['assets']['4'], assets['4'])
        self.assertEqual(index['unsupported'], {'6': 'DefineEditText'})
        self.assertEqual(read_tree_v2(out / combat['timelines']['result_actions'])['rootSymbolId'], 31158)
        published = snapshot()
        self.assertTrue(all(published[p] == v for p, v in final.items() if p != Path('bundle.json')))

    def test_delta_inherits_2x(self):
        from PIL import Image
        from leaves import png_size

        movie, out = self.base / 'hidpi-delta.swf', self.base / 'hidpi-delta'
        subprocess.run(nashorn(ffdec_home(), os.environ.get('JJS')) + [str(Path(__file__).with_name('fixture.js')),
                       '--', str(movie), 'bundle-all'], check=True)
        run = self.cli('--swf', movie, '--out', out, '--scale', 2, '--modules', 'ui', '--allow-unknown-hash')
        self.assertEqual(run.returncode, 0, run.stderr)
        args = dict(apk=None, swf=movie, bundle=out, ffdec=ffdec_home(), jjs=os.environ.get('JJS'), allow_unknown_hash=True)
        prior = read_json(out / 'leaf-assets.json')
        for name in ('screens', 'arcade_menu'):
            merged = extend_bundle(**args, modules=name)
            index = read_json(out / merged['modules'][name]['leaf_assets'])
            self.assertEqual(index['scale'], 2)
            for i, item in index['assets'].items():
                if i in prior['assets']:
                    self.assertEqual(item, prior['assets'][i])
                with Image.open(out / item['png']) as image:
                    self.assertEqual(image.size, png_size(item, 2))
                    image.load()
            prior = index
        before = (out / 'bundle.json').read_bytes()
        write_json(out / merged['modules']['arcade_menu']['leaf_assets'], {**prior, 'scale': 1})
        with self.assertRaisesRegex(ValueError, 'escala'):
            extend_bundle(**args, modules='arcade_play')
        self.assertEqual(before, (out / 'bundle.json').read_bytes())
        self.assertFalse((out / 'arcade_play').exists())

    def test_studio_delta_both_densities_and_rollback(self):
        self.check_visual_delta('studio', {'4','15'})

    def test_gacha_delta_both_densities_and_rollback(self):
        self.check_visual_delta('gacha', {'4','15','30065','30067'})

    def test_units_delta_both_densities_and_rollback(self):
        self.check_visual_delta('units', {'4','15','29280'})

    def check_visual_delta(self, module, new_ids):
        from bundle import verify_visuals

        movie = self.base / f'{module}.swf'
        subprocess.run(nashorn(ffdec_home(), os.environ.get('JJS')) + [str(Path(__file__).with_name('fixture.js')),
                       '--', str(movie), 'bundle-all'], check=True)
        for scale in (1, 2):
            with self.subTest(scale=scale):
                out = self.base / f'{module}-{scale}'
                run = self.cli('--swf', movie, '--modules', 'ui,texts' if module in ('gacha', 'units') else 'ui', '--scale', scale, '--allow-unknown-hash', '--out', out)
                self.assertEqual(run.returncode, 0, run.stderr)
                args = dict(apk=None, swf=movie, bundle=out, modules=module, ffdec=ffdec_home(),
                            jjs=os.environ.get('JJS'), allow_unknown_hash=True)
                index_path = out / 'leaf-assets.json'
                old = read_json(index_path)
                write_json(index_path, {**old, 'scale': 3 - scale})
                with self.assertRaisesRegex(ValueError, 'escala'):
                    extend_bundle(**args)
                write_json(index_path, old)
                def snapshot():
                    return {p.relative_to(out): p.read_bytes() for p in out.rglob('*') if p.is_file()}
                before = snapshot()
                replace = Path.replace
                def fail(src, dst):
                    if dst == out / 'bundle.json':
                        raise PermissionError('publication failed')
                    return replace(src, dst)
                if module in ('gacha', 'units'):
                    data = module + '_data'
                    facts = synthetic_units() if module == 'units' else synthetic_facts()
                    with (patch('bundle.AUDITED', digest(movie)), patch(data+'.read_facts', return_value=facts),
                          patch.object(Path, 'replace', fail), self.assertRaisesRegex(PermissionError, 'publication failed')):
                        extend_bundle(**{**args, 'modules': module+','+data})
                    self.assertFalse((out / data).exists())
                else:
                    with patch.object(Path, 'replace', fail), self.assertRaisesRegex(PermissionError, 'publication failed'):
                        extend_bundle(**args)
                self.assertEqual(snapshot(), before)
                self.assertFalse((out / module).exists())
                entry = extend_bundle(**args)['modules'][module]
                verify_visuals(out)
                index = read_json(out / entry['leaf_assets'])
                self.assertEqual(index['scale'], scale)
                self.assertEqual(entry['timelines'].keys(), ROOTS[module].keys())
                self.assertEqual(index['assets']['1'], old['assets']['1'])
                self.assertEqual(index['unsupported'], {'6': 'DefineEditText'})
                self.assertEqual({p.stem for p in (out / module).rglob('*.png')}, new_ids)
                for key, size in [('4', (1, 1)), ('15', (4 * scale, 3 * scale))]:
                    with Image.open(out / index['assets'][key]['png']) as image:
                        self.assertEqual(image.size, size)
                after = snapshot()
                self.assertTrue(all(after[p] == data for p, data in before.items() if p != Path('bundle.json')))

    def test_invalid_prior_visual_index_aborts_without_rendering(self):
        out = self.base / 'desynchronized'
        run = self.cli('--swf', self.swf, '--out', out, '--modules', 'character', '--allow-unknown-hash')
        self.assertEqual(run.returncode, 0, run.stderr)
        before = (out / 'bundle.json').read_bytes()
        path = out / 'leaf-assets.json'
        base = read_json(path)
        leaf = base['assets']['1']
        def generated(*args):
            args[6]['modules']['screens'] = {'timelines': {}, 'leaf_assets': 'leaf-assets.json'}
            return {**base, 'assets': {'1': {**leaf}}}
        args = dict(apk=None, swf=self.swf, bundle=out, ffdec=ffdec_home(), jjs=None,
                    modules='screens', allow_unknown_hash=True)
        for change, error in (({'scale': 2}, 'escala'), ({'swfSha256': '0'*64}, 'origen'),
                              ({'unsupported': {'1': 'DefineText'}}, 'tipos'),
                              ({'assets': {'1': {**leaf, 'width': leaf['width']+1}}}, 'geometria'),
                              ({'assets': {'1': {**leaf, 'png': 'leaves/missing.png'}}}, '')):
            write_json(path, {**base, **change})
            with self.subTest(error=error), patch('bundle.export_trees', side_effect=generated), \
                    patch('bundle.rasterize', side_effect=AssertionError), \
                    self.assertRaisesRegex((ValueError, FileNotFoundError), error):
                extend_bundle(**args)
            self.assertEqual((out / 'bundle.json').read_bytes(), before)
            self.assertFalse((out / 'screens').exists())

    def test_zip_selection_and_hidpi(self):
        out = self.base / 'from apk'
        run = self.cli('--apk', self.apk, '--modules', 'backgrounds,memory_match', '--scale', 4,
                       '--allow-unknown-hash', '--out', out)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn('ADVERTENCIA', run.stderr)
        manifest = read_json(out / 'bundle.json')
        schema_check(manifest, 'bundle.schema.json')
        self.assertEqual((manifest['source_swf_sha256'], manifest['scale']), (digest(self.swf), 4))
        self.assertEqual(set(manifest['modules']), {'backgrounds', 'memory_match'})
        ids = set()
        for module in manifest['modules'].values():
            for path in module['timelines'].values():
                self.assertNotIn('\\', path)
                tree = read_tree_v2(out / path)
                self.assertEqual(tree['swfSha256'], digest(self.swf))
                ids |= timeline_ids(tree)
            self.assertEqual(module['leaf_assets'], 'leaf-assets.json')
        self.assertEqual(ids, {4, 7, 15})
        index = read_json(out / 'leaf-assets.json')
        validate_index(index, ids, out)
        self.assertEqual(index['scale'], 4)
        with Image.open(out / index['assets']['7']['png']) as img:
            self.assertEqual((img.size, img.getchannel('A').getbbox()), ((21, 17), (4, 4, 20, 16)))
        with Image.open(out / index['assets']['4']['png']) as img:
            self.assertEqual(img.size, (1, 1))
        with Image.open(out / index['assets']['15']['png']) as img:
            self.assertEqual(img.getpixel((8, 6)), (36, 104, 176, 255))
        self.assertFalse((out / 'leaves' / '14.png').exists())
        memory = manifest['modules']['memory_match']
        recipe = read_json(out / memory['clip_map'])
        self.assertEqual(recipe['timelines'], memory['timelines']['board'])
        self.assertEqual(recipe['clips']['front'], {'root': 30525, 'frame': 5, 'face_depth_path': [1]})
        self.assertEqual({f.suffix for f in out.rglob('*') if f.is_file()}, {'.png', '.json'})

    def test_swf_character_subset(self):
        out = self.base / 'actor'
        run = self.cli('--swf', self.swf, '--modules', 'character', '--allow-unknown-hash', '--out', out)
        self.assertEqual(run.returncode, 0, run.stderr)
        manifest = read_json(out / 'bundle.json')
        self.assertEqual(set(manifest['modules']), {'character'})
        self.assertEqual(manifest['scale'], 1)
        tree = read_tree_v2(out / manifest['modules']['character']['timelines']['actor'])
        self.assertEqual([t['symbolId'] for t in tree['timelines']], [2, 24343])
        self.assertEqual([p.name for p in out.rglob('*.png')], ['1.png'])

    def test_direct_background_leaf(self):
        out = self.base / 'games'
        run = self.cli('--swf', self.swf, '--modules', 'minigames', '--scale', 2,
                       '--allow-unknown-hash', '--out', out)
        self.assertEqual(run.returncode, 0, run.stderr)
        manifest = read_json(out / 'bundle.json')
        module = manifest['modules']['minigames']
        self.assertEqual(module['leaf_roots'], {'whack_usagi_backplate': 30335})
        index = read_json(out / module['leaf_assets'])
        validate_index(index, {1, 30335}, out)
        self.assertFalse((out / 'trees' / '30335.json').exists())
        with Image.open(out / index['assets']['30335']['png']) as img:
            self.assertEqual((img.size, img.getpixel((4, 3))), ((8, 6), (17, 99, 180, 255)))

    def test_audio_does_not_change_visual_outputs(self):
        from audio import verify_bundle_audio
        visual, mixed = self.base / 'visual', self.base / 'mixed'
        for root, flags in [(visual, []), (mixed, ['--modules', 'core,audio'])]:
            run = self.cli('--swf', self.swf, '--out', root, *flags, '--allow-unknown-hash')
            self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIsNone(verify_bundle_audio(visual))
        self.assertEqual(verify_bundle_audio(mixed)['sounds'], [])
        manifest = read_json(mixed / 'bundle.json')
        del manifest['modules']['audio']
        self.assertEqual(set(manifest['modules']), set(CORE))
        self.assertEqual(read_json(visual / 'bundle.json'), manifest)
        for file in visual.rglob('*'):
            if file.is_file() and file.name != 'bundle.json':
                self.assertEqual(digest(file), digest(mixed / file.relative_to(visual)))

    def test_invalid_inputs_never_publish(self):
        out = self.base / 'rejected'
        broken = self.base / 'invalid.apk'
        with zipfile.ZipFile(broken, 'w') as z:
            z.writestr('assets/META-INF/AIR/application.xml', '<broken')
        for flags, reason in [(['--apk', self.apk], 'SHA-256'), (['--apk', broken], 'Descriptor AIR'),
                              (['--swf', self.swf, '--modules', 'combat', '--allow-unknown-hash'], 'Missing CharacterID'),
                              (['--swf', self.swf, '--apk', self.apk], '--swf'), ([], '--apk'),
                              (['--swf', self.swf, '--scale', '1.5'], '--scale'),
                              (['--swf', self.swf, '--modules', 'ui,ui'], '--modules'),
                              (['--swf', self.swf, '--modules', 'unknown'], '--modules'),
                              (['--swf', self.swf, '--root-id', '1'], 'otros modos')]:
            with self.subTest(flags=flags):
                run = self.cli('--out', out, *flags)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn(reason, run.stderr)
                self.assertFalse(out.exists())
        self.assertEqual(set(select_modules('all')), set(ROOTS) | set(OPTIONAL))
        self.assertEqual(set(CORE), {'character', 'backgrounds', 'ui', 'memory_match'})
        run = self.cli('--swf', self.swf, '--out', SPEC / 'no-bundle')
        self.assertIn('directorio privado', run.stderr)
        run = self.cli('--swf', self.swf, '--out', self.base)
        self.assertIn('ya existe', run.stderr)
