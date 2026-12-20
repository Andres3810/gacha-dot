import copy
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from jsonschema import ValidationError
from PIL import Image

from apk import digest
from catalog import Catalog, Graph
from leaves import collect_batch, export_leaves, validate_index
from timelines import build_tree, ffdec_home, nashorn, read_json, read_tree_v2, scan, schema_check, write_json
from verify import verify, verify_v2


class SyntheticSWF(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        ffdec = ffdec_home()
        jjs = os.environ.get('JJS')
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        base = Path(cls.tmp.name)
        cls.swf, cls.hashfile = base / 'rectangle.swf', base / 'hash'
        subprocess.run(nashorn(ffdec, jjs) + [str(Path(__file__).with_name('fixture.js')), '--', str(cls.swf)], check=True)
        cls.root, cls.defs = scan(cls.swf, ffdec, base / 'tags', jjs=jjs)
        sha = digest(cls.swf)
        cls.hashfile.write_text(sha, encoding='ascii')
        cls.tree = build_tree(cls.root, cls.defs, sha)
        cls.g = Graph(cls.tree, cls.defs)
        cls.layers = [{'instancePath': 'Piece', 'frameKey': 'option', 'maxFromThisClip': 'maxOption'}]
        cls.colors = [{'layerPath': 'Piece.Ink', 'colorKey': 'inkX', 'outlineToggle': 'true'}]
        cls.catalog = Catalog(cls.g, cls.layers, cls.colors)
        cls.manifest, cls.crops = cls.catalog.build()
        cls.author, cls.events = scan(cls.swf, ffdec, base / 'author-tags', root='AuthorState', jjs=jjs)
        cls.v1 = build_tree(cls.author, cls.events, sha)
        cls.v2 = build_tree(cls.author, cls.events, sha, v2=True)

    def test_author_state(self):
        frames = self.v2['timelines'][0]['frames']
        samples = []
        for f in frames:
            by_depth = {p['depth']: p for p in f['placements']}
            plain = by_depth[2]
            self.assertEqual((plain['visible'], plain['ratio'], plain['isImage']), (None, None, False))
            p = by_depth.get(1)
            samples.append(None if p is None else (p['symbolId'], p['visible'], p['ratio'], p['isImage']))
        self.assertEqual(samples, [
            (4, False, 0, True), (4, False, 0, True), (4, False, 65535, True), (4, True, 65535, True),
            (1, None, None, False), (4, False, 17, True), None, (4, None, None, False), (4, None, None, False)])
        verify_v2(self.v1, self.v2, self.events)

    def test_invalid_visible_ui8(self):
        ffdec = ffdec_home()
        jjs = os.environ.get('JJS')
        invalid = Path(self.tmp.name) / 'invalid.swf'
        subprocess.run(nashorn(ffdec, jjs) + [str(Path(__file__).with_name('fixture.js')), '--', str(invalid), 'invalid'], check=True)
        with self.assertRaisesRegex(ValueError, r'Invalid Visible UI8=2 parent=5 frame=1 depth=1'):
            scan(invalid, ffdec, invalid.with_suffix('.tags'), root='AuthorState', jjs=jjs)

    def test_v2_reader(self):
        path = Path(self.tmp.name) / 'reader.json'
        write_json(path, self.v2)
        self.assertEqual(read_tree_v2(path), self.v2)
        for label, tree in [('v1', self.v1), ('unknown', {**self.v2, 'schemaVersion': 3}),
                            ('missing keys', {**self.v1, 'schemaVersion': 2})]:
            with self.subTest(label=label), self.assertRaises(ValidationError):
                write_json(path, tree)
                read_tree_v2(path)

    def test_v2_verification(self):
        for key, value in [('visible', None), ('ratio', None), ('isImage', False), ('instanceName', 'changed')]:
            with self.subTest(key=key):
                altered = copy.deepcopy(self.v2)
                altered['timelines'][0]['frames'][0]['placements'][0][key] = value
                msg = 'proyeccion' if key == 'instanceName' else 'parent=5 frame=1 depth=1'
                with self.assertRaisesRegex(ValueError, msg):
                    verify_v2(self.v1, altered, self.events)

    def test_effective_frames(self):
        a, b, c, d = self.g.timelines[self.root]['frames']
        self.assertEqual(a['labels'], ['MiXeD'])
        self.assertEqual(b['labels'], [])
        self.assertEqual([p['depth'] for p in a['placements']], [4, 5, 7, 8])
        mask, *others = a['placements']
        self.assertEqual([p['depth'] for p in others if mask['depth'] < p['depth'] <= mask['clipDepth']], [5, 7])
        self.assertEqual([p['clipDepth'] for p in c['placements']], [None]*3)
        self.assertIsNone(others[0]['instanceName'])
        piece = a['placements'][-1]
        self.assertEqual(piece['instanceName'], 'Piece')
        self.assertEqual(piece['matrix'], dict(a=-1, b=.5, c=-.25, d=2, tx=.35, ty=-1.65))
        updated = b['placements'][-1]
        self.assertEqual(updated['matrix'], piece['matrix'])
        self.assertEqual(updated['colorTransform'], {'multipliers': [.5, 1, 1, .25], 'offsets': [-9, 0, 0, 0]})
        self.assertEqual(d['placements'][0]['symbolId'], 1)
        self.assertEqual(d['placements'][0]['matrix'], piece['matrix'])

    def test_local_crop_and_channels(self):
        ink, empty = self.manifest['assets']
        self.assertEqual(ink['pivot'], {'x': 1.55, 'y': -.65})
        self.assertEqual(ink['tintChannels'], [{'path': ['Ink'], 'colorKey': 'inkX', 'outlineToggle': True}])
        self.assertIsNone(empty['pivot'])
        self.assertEqual(empty['tintChannels'], [])
        r = self.g.frame_rect(self.root, 4)
        self.assertAlmostEqual(r[0], -3.0125)
        self.assertAlmostEqual(r[1], -1.125)
        self.assertIsNone(self.g.timelines[2]['frames'][0]['placements'][0]['clipDepth'])

    def verify_docs(self, manifest):
        return verify(self.swf, self.hashfile, self.root, self.defs, self.tree, manifest,
                      self.crops, self.layers, self.colors)

    def test_relational_failures(self):
        self.verify_docs(self.manifest)
        for label in ('hash', 'duplicate', 'channel', 'missing', 'pivot'):
            with self.subTest(label=label):
                doc = copy.deepcopy(self.manifest)
                if label == 'hash': doc['swfSha256'] = '1'*64
                if label == 'duplicate': doc['assets'].append(doc['assets'][0])
                if label == 'channel': doc['assets'][0]['tintChannels'][0]['path'] = ['ink']
                if label == 'missing': doc['assets'].pop()
                if label == 'pivot': doc['assets'][0]['pivot'] = None
                with self.assertRaises(ValueError):
                    self.verify_docs(doc)

    def test_cycle_and_dangling_id(self):
        for child in (self.root, 400):
            doc = copy.deepcopy(self.tree)
            doc['timelines'][-1]['frames'][0]['placements'][0]['symbolId'] = child
            with self.assertRaisesRegex(ValueError, 'parent=3 frame=1 depth=4'):
                Graph(doc, self.defs).check_expansion()

    def test_leaf_exports(self):
        base = Path(self.tmp.name)
        ffdec = ffdec_home()
        root, definitions = scan(self.swf, ffdec, base / 'leaf-tags', root='Leaves', jjs=os.environ.get('JJS'))
        checksum = digest(self.swf)
        tree = build_tree(root, definitions, checksum, v2=True)
        tree['timelines'].extend(copy.deepcopy(self.v2['timelines']))  # Disconnected sprite is not a new root.
        tree['timelines'][-1]['frames'][0]['placements'][0]['symbolId'] = 555
        write_json(base / 'tree.json', tree)
        draw = {'schemaVersion': 1, 'swfSha256': checksum, 'items': [{'symbol_id': 7}]*2,
                'masks': [[{'symbol_id': 4}, {'symbol_id': 6}]]}
        write_json(base / 'draw.json', draw)
        cli = [sys.executable, '-B', str(Path(__file__).with_name('extract.py')), 'export-leaves', '--swf', str(self.swf)]
        for flag, source, expected, scale, size, bbox in [
                ('--timelines', 'tree.json', {'1', '4', '7'}, None, (6, 5), (1, 1, 5, 4)),
                ('--from-drawlist', 'draw.json', {'4', '7'}, 1.5, (8, 7), (1, 1, 8, 6)),
                ('--from-drawlist', 'draw.json', {'4', '7'}, 2, (11, 9), (2, 2, 10, 8)),
                ('--from-drawlist', 'draw.json', {'4', '7'}, 4, (21, 17), (4, 4, 20, 16))]:
            with self.subTest(flag=flag, scale=scale):
                out = base / f'export {flag} {scale}'
                args = [] if scale is None else ['--scale', str(scale)]
                result = subprocess.run(cli + [flag, str(base / source), '--out', str(out)] + args,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                doc = read_json(out / 'leaf-assets.json')
                validate_index(doc, {int(k) for k in expected} | {6}, out)
                self.assertEqual(doc['swfSha256'], checksum)
                self.assertEqual(doc['scale'], scale or 1.0)
                self.assertEqual(doc['unsupported'], {'6': 'DefineEditText'})
                self.assertEqual(doc['assets'].keys(), expected)
                self.assertEqual({p.name for p in (out / 'leaves').iterdir()}, {f'{k}.png' for k in expected})
                self.assertEqual(doc['assets']['7'], dict(type='shape', png='leaves/7.png', offset_x=-2.55,
                                                         offset_y=-.35, width=5.05, height=4.05))
                self.assertEqual(doc['assets']['4'], dict(type='bitmap', png='leaves/4.png', offset_x=0,
                                                         offset_y=0, width=1, height=1))
                with Image.open(out / doc['assets']['7']['png']) as shape:
                    self.assertEqual((shape.size, shape.mode), (size, 'RGBA'))
                    self.assertEqual(shape.getchannel('A').getbbox(), bbox)
                    self.assertEqual(shape.getpixel((size[0]//2, size[1]//2)), (17, 99, 180, 255))
                with Image.open(out / doc['assets']['4']['png']) as bitmap:
                    self.assertEqual((bitmap.size, bitmap.mode, bitmap.getpixel((0, 0))), ((1, 1), 'RGBA', (0, 0, 0, 255)))
        failed = base / 'failed export'
        for field, value, reason in [('swfSha256', '0'*64, 'swfSha256'), ('items', [{'symbol_id': 555}], 'CharacterID 555')]:
            write_json(base / 'bad.json', {**draw, field: value})
            result = subprocess.run(cli + ['--from-drawlist', str(base / 'bad.json'), '--out', str(failed)],
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(reason, result.stderr)
            self.assertFalse((failed / 'leaf-assets.json').exists())
            self.assertFalse((failed / 'leaves').exists())

    def test_numeric_roots_hidpi_and_frame_map(self):
        cli = [sys.executable, '-B', str(Path(__file__).with_name('extract.py')), 'export-leaves', '--swf', str(self.swf)]
        for scale, size, flags, back in [
                (1, (6, 5), ['--root-id', '9', '11', '--back-id', '11'], 4),
                (2, (11, 9), ['--root-id', '9', '--root-id', '11', '--back-id', '11', '--back-frame', '2'], 7)]:
            with self.subTest(scale=scale):
                out = Path(self.tmp.name) / f'roots-{scale}'
                result = subprocess.run(cli + flags + ['--frame-map', 'memory-match-map.json', '--scale', str(scale), '--out', str(out)],
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                index = read_json(out / 'leaf-assets.json')
                validate_index(index, {1, 4, 6, 7}, out)
                self.assertEqual(index['unsupported'], {'6': 'DefineEditText'})
                self.assertEqual(index['scale'], scale)
                for i, expected in [('4', (1, 1)), ('7', size)]:
                    with Image.open(out / index['assets'][i]['png']) as image:
                        self.assertEqual((image.mode, image.size), ('RGBA', expected))
                mapping = read_json(out / 'memory-match-map.json')
                self.assertEqual(mapping, {'faces': {'1': 1, '2': 7}, 'back': back, 'swfSha256': digest(self.swf)})
                report = read_json(out / 'frame-map-report.json')
                self.assertEqual(report['frameCount'], 7)
                issues = report['unresolved']
                self.assertEqual({k: v['reason'] for k, v in issues.items()}, {
                    '3': 'empty', '4': 'composite', '5': 'unsupported', '6': 'nested-timeline', '7': 'nested-timeline'})
                self.assertEqual([(p['depth'], p['symbolId']) for p in issues['4']['placements']], [(1, 1), (2, 1)])
                self.assertEqual(issues['5']['tag'], 'DefineEditText')

    def test_roots_without_map_only_follow_effective_frames(self):
        out = Path(self.tmp.name) / 'only-roots'
        export_leaves(self.swf, out, ffdec_home(), os.environ.get('JJS'),
                      root_ids=[2, 13])
        index = read_json(out / 'leaf-assets.json')
        validate_index(index, {1, 4}, out)  # hidden bitmap included, placement removed before ShowFrame excluded
        self.assertEqual(index['assets'].keys(), {'1', '4'})
        self.assertEqual({p.name for p in out.iterdir()}, {'leaves', 'leaf-assets.json'})

    def test_unknown_control_and_unresolved_back(self):
        out = Path(self.tmp.name) / 'partial-map'
        export_leaves(self.swf, out, ffdec_home(), os.environ.get('JJS'),
                      root_ids=[12], frame_map='state-map.json', back_id=9, back_frame=4)
        self.assertEqual(read_json(out / 'state-map.json'), {'swfSha256': digest(self.swf), 'faces': {'1': 1}})
        report = read_json(out / 'frame-map-report.json')
        self.assertEqual(report['back']['unresolved']['reason'], 'composite')
        for key in ('2', '3'):
            self.assertEqual(report['unresolved'][key]['controls'], [{'frame': 2, 'tag': 'SetBackgroundColor'}])
        self.assertIn('7', read_json(out / 'leaf-assets.json')['assets'])  # reachable only through the back clip

    def test_numeric_root_errors_before_publication(self):
        out = Path(self.tmp.name) / 'bad-roots'
        for options, reason in [({'root_ids': [65535]}, 'Missing CharacterID'),
                                ({'root_ids': [1], 'frame_map': 'map.json'}, 'DefineSprite'),
                                ({'root_ids': [9], 'frame_map': 'map.json', 'back_id': 11, 'back_frame': 3}, '--back-frame'),
                                ({'root_ids': [9], 'frame_map': '../map.json'}, 'nombre JSON')]:
            with self.subTest(options=options), self.assertRaisesRegex(ValueError, reason):
                export_leaves(self.swf, out, ffdec_home(),
                              os.environ.get('JJS'), **options)
            self.assertFalse((out / 'leaf-assets.json').exists())
            self.assertFalse((out / 'map.json').exists())
            self.assertFalse((out / 'leaves').exists())


class LeafValidation(unittest.TestCase):
    def test_invalid_scale(self):
        for value in (0, -1, float('nan'), float('inf')):
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, '--scale'):
                export_leaves(None, None, None, None, scale=value)

    def test_contract_paths_and_coverage(self):
        asset = dict(type='bitmap', png='leaves/12.png', offset_x=0, offset_y=0, width=1, height=1)
        doc = dict(schemaVersion=1, swfSha256='a'*64, assets={'12': asset}, unsupported={'65535': 'DefineEditText'})
        schema = 'leaf-assets.schema.json'
        schema_check(doc, schema)
        for value in (0, -0.5, '2', None):
            with self.subTest(scale=value), self.assertRaises(ValidationError):
                schema_check({**doc, 'scale': value}, schema)
        for path in ('/12.png', '../12.png', 'leaves/../12.png', 'D:/12.png', r'\\host\12.png', 'leaves\\12.png',
                     'leaves/12.png\n'):
            with self.subTest(path=path), self.assertRaises(ValidationError):
                schema_check({**doc, 'assets': {'12': {**asset, 'png': path}}}, schema)
        for key in ('0', '01', '+1', '1:1', '65536', '1\n'):
            with self.subTest(key=key), self.assertRaises(ValidationError):
                schema_check({**doc, 'unsupported': {key: 'DefineEditText'}}, schema)
        for field, value in [('type', 'sprite'), ('width', 0), ('height', 1.5), ('offset_y', 1)]:
            with self.subTest(field=field), self.assertRaises(ValidationError):
                schema_check({**doc, 'assets': {'12': {**asset, field: value}}}, schema)
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            (folder / 'leaves').mkdir()
            Image.new('RGBA', (1, 1)).save(folder / 'leaves' / '12.png')
            validate_index(doc, {12, 65535}, folder)
            for ids, changed in [({12}, doc), ({12, 65535, 3}, doc),
                                 ({12}, {**doc, 'unsupported': {'12': 'DefineEditText'}}),
                                 ({13}, {**doc, 'assets': {'13': asset}, 'unsupported': {}})]:
                with self.subTest(ids=ids), self.assertRaises(ValueError):
                    validate_index(changed, ids, folder)
            (folder / 'leaves' / '12.png').unlink()
            with self.assertRaisesRegex(ValueError, 'ausente'):
                validate_index(doc, {12, 65535}, folder)

    def test_ffdec_ids_and_raster_must_match(self):
        for names, size, reason in [([], (2, 2), 'no exporto'), (['5_12'], (2, 2), 'CharacterID'),
                                    (['12', '12_other'], (2, 2), 'duplicado'), (['12'], (1, 2), 'ceil')]:
            with self.subTest(names=names), tempfile.TemporaryDirectory() as tmp:
                stage = Path(tmp)
                raw = stage / 'batch'
                (raw / 'shapes').mkdir(parents=True)
                (stage / 'leaves').mkdir()
                for name in names:
                    Image.new('RGBA', size).save(raw / 'shapes' / f'{name}.png')
                with self.assertRaisesRegex(ValueError, reason):
                    collect_batch(raw, stage, [12], {'12': dict(type='shape', width=1.1, height=2, png='leaves/12.png')}, 1.0)


if __name__ == '__main__':
    unittest.main()
