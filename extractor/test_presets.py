import json
import os
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from jsonschema import ValidationError

from apk import RAW, digest
from bundle import AUDITED, extend_bundle, export_bundle, modules_for_source, select_modules
from presets import CATALOG, INDEX, OBJECTS, check_clubs, object_records, slot_records, verify_bundle_presets
from test_audio import tag
from timelines import ffdec_home, read_json, schema_check, write_json


def tokens(n, *, local):
    return ([f'fixture {n}', '', '¿?', 'dos\nlíneas', '"', '\\', '', ' ', '', ''] +
            [str(i - 99) if i != 20 else ('1' if local else '4') for i in range(10, 279)] +
            [('0x' if local else '') + '0aB0cD'] * 166)


def synthetic_index():
    return {'schema_version': 1, 'source_swf_sha256': 'a' * 64,
            'slots': ['|'.join(tokens(n, local=True)) for n in range(1, 11)]}


def synthetic_catalog():
    code = '|'.join(tokens(42, local=False))
    clubs = [{'id': n, 'entries': [{'pick': p, 'code': code} for p in range(1, 81 if n == 1 else 11)]}
             for n in range(1, 41)]
    clubs[0]['entries'][0] = {'pick': 1, 'status': 'randomizer'}
    clubs[0]['entries'][66] = {'pick': 67, 'status': 'NO VERIFICADO'}
    return {'schema_version': 1, 'source_swf_sha256': 'a'*64, 'clubs': clubs}


def synthetic_objects():
    def row(n):
        return {'modelo': 350-n, 'intensidad del tinte': n % 21, 'desplazamiento Y': -n, 'contorno': 1+n%2,
                'sombra': n % 11, **{f'color {k}': f'0x{n:02X}aB0{k}' for k in range(1, 5)},
                'RGB del tinte': f'0x000a{n:02x}'}
    return {'schema_version': 1, 'source_swf_sha256': 'a'*64, 'objects': [row(n) for n in range(1, 31)]}


def synthetic_swf(path):
    # Independent selectors in pool order, not output order. Only synthetic records and instructions.
    selectors = {29911: 1, 29912: 2, 29913: 9, 29914: 10, 29915: 3, 29917: 5,
                 29918: 6, 29919: 8, 29920: 7, 30282: 4}

    def u30(n):
        return bytes([n]) if n < 128 else bytes([128 | (n & 127)]) + u30(n >> 7)

    fields = {'modelo': 'objectx', 'intensidad del tinte': 'objecttintx', 'desplazamiento Y': 'objectyx',
              'contorno': 'objectoutlinex', 'sombra': 'objectshadowx', 'RGB del tinte': 'objecttintcolorx',
              **{f'color {k}': f'objectcolor{k}x' for k in range(1, 5)}}
    symbols = ['MainTimeline', 'frame5'] + [f'{f}{n}' for n in range(1, 31) for f in fields.values()]
    strings = symbols.copy()
    def ref(s):
        return u30(symbols.index(s)+1)
    def write(prop, v):
        if isinstance(v, str):
            strings.append(v)
            rhs = b'\x2c'+u30(len(strings))
        else:
            rhs = b'\x24'+bytes([v & 255]) if -128 <= v < 128 else b'\x25'+u30(v)
        return b'\xd0'+rhs+b'\x68'+ref(prop)
    code = bytearray()
    for n, row in reversed(list(enumerate(synthetic_objects()['objects'], 1))):
        for key, value in row.items():
            code.extend(write(f'{fields[key]}{n}', value))
    decoy = write('objectx1', 122)
    code.extend(b'\x26\x11'+len(decoy).to_bytes(3, 'little')+decoy+b'\x47')
    pool = bytearray(u30(38376))
    names = dict(zip([35048, *range(33201, 33212, 2), *range(35049, 35082)], range(1, 41), strict=True))
    for i in range(1, 38376):
        if i <= len(strings):
            data = strings[i-1].encode()
        elif i in names:
            data = f'Club de prueba {names[i]}'.encode()
        elif 29910 <= i <= 30382:
            row = tokens(selectors.get(i, i), local=False)
            if i == 29976:
                row[402] = ' ' + row[402]
            data = '|'.join(row).encode()
        else:
            data = b''
        pool.extend(u30(len(data)) + data)
    multinames = u30(1+len(symbols))+b''.join(b'\x07\x01'+ref(s) for s in symbols)
    pool += b'\x02\x16\x00\x00'+multinames
    # Four methods: iinit, cinit, script init and frame5, selected through its instance method trait.
    methods = b'\x04'+bytes(4*4)+b'\x00\x01'+ref('MainTimeline')+bytes(4)+b'\x01'+ref('frame5')+b'\x01\x00\x03'
    methods += b'\x01\x00\x01\x02\x01'+ref('MainTimeline')+b'\x04\x01\x00'
    bodies = bytearray(b'\x04')
    for i in range(4):
        payload = code if i == 3 else b'\x47'
        bodies += u30(i)+b'\x02\x01\x00\x01'+u30(len(payload))+payload+b'\x00\x00'
    abc = struct.pack('<HH', 16, 46) + bytes(3) + pool + methods + bodies
    constants = tag(82, bytes(5) + abc)
    body = bytes.fromhex('080000180100') + constants + tag(1) + tag(0)
    path.write_bytes(b'FWS\x0b' + struct.pack('<I', len(body) + 8) + body)
    return constants


class Presets(unittest.TestCase):
    def test_ambiguous_and_missing_initial_object_assignments(self):
        write = [1, 'objectx', 350]
        for writes, symptom in (([write, write], 'duplicada'), ([write], 'inicializacion completa'),
                                ([[31, 'objectx', 1]], 'destino'), ([[1, 'objecton', 1]], 'destino')):
            with self.subTest(symptom=symptom), self.assertRaisesRegex(ValueError, symptom):
                object_records(writes)

    def test_declared_objects_without_catalog_fail_closed(self):
        doc = synthetic_objects()
        RAW.mkdir(exist_ok=True, parents=True)
        with tempfile.TemporaryDirectory(dir=RAW) as temp:
            root = Path(temp)
            (root / INDEX).parent.mkdir()
            write_json(root / INDEX, synthetic_index())
            write_json(root / 'bundle.json', dict(schema_version=1, scale=4, source_swf_sha256=doc['source_swf_sha256'],
                                                  modules={'presets': {'index': INDEX, 'objects': OBJECTS}}))
            with self.assertRaisesRegex(ValueError, 'objetos anunciado ausente'):
                verify_bundle_presets(root)
            (root / OBJECTS).write_bytes(b'invalid JSON')
            with self.assertRaisesRegex(ValueError, 'JSON ilegible'):
                verify_bundle_presets(root)
            for diff in ({'schema_version': 2}, {'source_swf_sha256': 'b'*64}, {'objects': doc['objects'][:-1]},
                         {'objects': doc['objects']+[doc['objects'][0]]}):
                write_json(root / OBJECTS, {**doc, **diff})
                with self.assertRaises(ValueError):
                    verify_bundle_presets(root)
            first, *rest = doc['objects']
            for diff in ({'modelo': 387}, {'modelo': True}, {'contorno': 0}, {'sombra': 11}, {'desplazamiento Y': -201},
                         {'intensidad del tinte': 21}, {'color 1': '#010203'}, {'RGB del tinte': '0x1a2B3C\n'}, {'slot': 1}):
                write_json(root / OBJECTS, {**doc, 'objects': [{**first, **diff}, *rest]})
                with self.subTest(field=next(iter(diff))), self.assertRaisesRegex(ValueError, 'estructura'):
                    verify_bundle_presets(root)
            write_json(root / OBJECTS, doc)
            self.assertEqual(verify_bundle_presets(root), synthetic_index())

    def test_all_includes_presets_for_audited_origin_only(self):
        self.assertIn('presets', modules_for_source(select_modules('all'), AUDITED, implicit_all=True))
        self.assertNotIn('presets', select_modules('core'))
        with self.assertRaisesRegex(ValueError, 'SHA-256 auditado'):
            modules_for_source(select_modules('audio,presets'), '0' * 64)

    def test_offline_bypass_without_paste_gate(self):
        codes = [tokens(n, local=False) for n in range(1, 11)]
        codes[0][10], codes[0][278] = '+0007', '-2147483648'
        result = slot_records(['|'.join(t) for t in codes], offline=True)
        expected = synthetic_index()['slots']
        first = tokens(1, local=True)
        first[10], first[278] = '7', '-2147483648'
        expected[0] = '|'.join(first)
        self.assertEqual(result, expected)
        schema_check({**synthetic_index(), 'slots': result}, 'initial-slots.schema.json')

    def test_reject_invalid_records_without_echoing_text(self):
        for i, bad, offline in [(0, 'x¦y', False), (14, '2.0', True), (20, 'bad', True),
                                (21, '2147483648', False), (278, '-2147483649', True), (20, '4', False),
                                (278, '-0', False), (279, '#112233', True), (279, '112233', False),
                                (310, '0X112233', False), (444, 'ABCDEF\n', True), (444, '0x12345g', False)]:
            record = tokens(2, local=not offline)
            record[i] = bad
            with self.subTest(i=i, bad=bad), self.assertRaisesRegex(ValueError, rf'slot 2, \[{i}\]') as error:
                slot_records(['|'.join(tokens(1, local=not offline)), '|'.join(record)] * 5, offline=offline)
            self.assertNotIn('fixture', str(error.exception))
        good = synthetic_index()['slots']
        for broken in ([], good[:9], good * 2, good[:9] + [42], good[:9] + [good[-1] + '|'],
                       good[:9] + [good[-1].split('|', 1)[1]]):
            with self.assertRaises(ValueError):
                slot_records(broken, offline=False)
            with self.assertRaises(ValidationError):
                schema_check({**synthetic_index(), 'slots': broken}, 'initial-slots.schema.json')

    def test_declared_index_is_required_local_and_same_source(self):
        index = synthetic_index()
        RAW.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=RAW) as temp:
            root = Path(temp)
            manifest = {'schema_version': 1, 'scale': 1, 'source_swf_sha256': index['source_swf_sha256'],
                        'modules': {'audio': {'index': 'audio/index.json'}}}
            write_json(root / 'bundle.json', manifest)
            self.assertIsNone(verify_bundle_presets(root))
            for entry in ({}, {'index': 'other/index.json'}, {'index': '../initial_slots.json'},
                          {'catalog': CATALOG}, {'objects': OBJECTS}, {'index': INDEX, 'objects': 'other/objects.json'},
                          {'index': INDEX, 'catalog': 'presets/../catalog.json'},
                          {'index': INDEX, 'leaf_assets': 'leaf-assets.json'}):
                with self.assertRaises(ValidationError):
                    schema_check({**manifest, 'modules': {'presets': entry}}, 'bundle.schema.json')
            manifest['modules'] = {'presets': {'index': INDEX}}
            write_json(root / 'bundle.json', manifest)
            with self.assertRaisesRegex(ValueError, 'ausente'):
                verify_bundle_presets(root)
            (root / INDEX).parent.mkdir()
            for change, symptom in [({'source_swf_sha256': 'b' * 64}, 'otro SWF'), ({'slots': []}, 'diez slots'),
                                    ({'schema_version': 2}, 'version'), ({'extra': 1}, 'estructura')]:
                write_json(root / INDEX, {**index, **change})
                with self.assertRaisesRegex(ValueError, symptom):
                    verify_bundle_presets(root)

    def test_catalog_validation_order_exclusivity_and_private_errors(self):
        catalog = synthetic_catalog()
        check_clubs(catalog['clubs'])
        schema_check(catalog, 'preset-catalog.schema.json')
        for change in ({'id': 2}, {'entries': []}):
            with self.assertRaises(ValueError):
                check_clubs([{**catalog['clubs'][0], **change}, *catalog['clubs'][1:]])
        club = catalog['clubs'][3]
        entry = club['entries'][0]
        for index, value in ((0, 'x¦y'), (10, '+01'), (278, '2147483648'), (279, '0x001234'), (444, 'F00000\n')):
            parts = entry['code'].split('|')
            parts[index] = value
            club['entries'][0] = {'pick': 1, 'code': '|'.join(parts)}
            with self.assertRaisesRegex(ValueError, f'club 4, pick 1, \\[{index}\\]') as err:
                check_clubs(catalog['clubs'])
            self.assertNotIn('fixture', str(err.exception))
        for invalid in ({'pick': 1}, {**entry, 'status': 'NO VERIFICADO'}, {'pick': 1, 'status': 'other'}):
            club['entries'][0] = invalid
            with self.assertRaises(ValidationError):
                schema_check(catalog, 'preset-catalog.schema.json')
        for invalid in ({'pick': 2, 'status': 'NO VERIFICADO'}, {'pick': 1, 'status': 'randomizer'}):
            club['entries'][0] = invalid
            with self.assertRaises(ValueError):
                check_clubs(catalog['clubs'])

    def test_real_reader_on_synthetic_swf_and_atomic_extension(self):
        RAW.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=RAW) as temp:
            base = Path(temp)
            swf, root = base / 'fixture.swf', base / 'mixed'
            synthetic_swf(swf)
            args = dict(apk=None, swf=swf, ffdec=ffdec_home(), jjs=os.environ.get('JJS'), allow_unknown_hash=True)
            old = export_bundle(**args, output=root, scale=2, modules='audio')
            manifest = root / 'bundle.json'
            before, audio = manifest.read_bytes(), (root / 'audio' / 'index.json').read_bytes()
            for call in [lambda: extend_bundle(**args, bundle=root, modules='presets'),
                         lambda: export_bundle(**args, output=base/'rejected', scale=1, modules='presets')]:
                with self.assertRaisesRegex(ValueError, 'presets requiere el SHA-256 auditado'):
                    call()
            self.assertFalse((base / 'rejected').exists())
            self.assertEqual(manifest.read_bytes(), before)
            write_json(manifest, {**old, 'source_swf_sha256': '0' * 64})
            with patch('bundle.AUDITED', digest(swf)), self.assertRaisesRegex(ValueError, 'origen del bundle'):
                extend_bundle(**args, bundle=root, modules='presets')
            self.assertFalse((root / 'presets').exists())
            manifest.write_bytes(before)
            invalid = base / 'invalid.swf'
            invalid.write_bytes(swf.read_bytes().replace(b'0aB0cD', b'0aB0cZ'))
            write_json(manifest, {**old, 'source_swf_sha256': digest(invalid)})
            damaged_before = manifest.read_bytes()
            with patch('bundle.AUDITED', digest(invalid)), self.assertRaisesRegex(ValueError, 'RGB invalido'):
                extend_bundle(**{**args, 'swf': invalid}, bundle=root, modules='presets')
            self.assertEqual(manifest.read_bytes(), damaged_before)
            self.assertFalse((root / 'presets').exists())
            manifest.write_bytes(before)
            with patch('bundle.AUDITED', digest(swf)):
                (root / 'presets').mkdir()
                with self.assertRaisesRegex(ValueError, 'ya contiene'):
                    extend_bundle(**args, bundle=root, modules='presets')
                (root / 'presets').rmdir()
                merged = extend_bundle(**args, bundle=root, modules='presets')
                self.assertEqual(verify_bundle_presets(root), {**synthetic_index(), 'source_swf_sha256': digest(swf)})
                self.assertEqual(merged['modules'].pop('presets'), {'index': INDEX, 'catalog': CATALOG, 'objects': OBJECTS})
                self.assertEqual(merged, old)
                self.assertEqual((root / 'audio' / 'index.json').read_bytes(), audio)
                self.assertEqual({p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()},
                                 {'bundle.json', 'audio/index.json', INDEX, CATALOG, OBJECTS})
                self.assertEqual(read_json(root / OBJECTS), {**synthetic_objects(), 'source_swf_sha256': digest(swf)})
                clubs = read_json(root / CATALOG)['clubs']
                self.assertEqual([c['name'] for c in clubs], [f'Club de prueba {i}' for i in range(1, 41)])
                self.assertEqual(clubs[0]['entries'][0], {'pick': 1, 'status': 'randomizer'})
                self.assertEqual(clubs[0]['entries'][66], {'pick': 67, 'status': 'NO VERIFICADO'})
                for c, p, n in [(1, 2, 1), (1, 80, 29989), (2, 1, 29992), (40, 1, 30372), (40, 10, 30381)]:
                    self.assertEqual(clubs[c-1]['entries'][p-1], {'pick': p, 'code': '|'.join(tokens(n, local=False))})
                with self.assertRaisesRegex(ValueError, 'ya contiene'):
                    extend_bundle(**args, bundle=root, modules='presets')

    def test_extend_existing_slots_rollback_and_preserve_bytes(self):
        RAW.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=RAW) as temp:
            base = Path(temp)
            swf, root = base / 'fixture.swf', base / 'legacy'
            synthetic_swf(swf)
            checksum = digest(swf)
            (root / INDEX).parent.mkdir(parents=True)
            manifest = {'schema_version': 1, 'scale': 4, 'source_swf_sha256': checksum, 'modules': {'presets': {'index': INDEX}}}
            write_json(root / 'bundle.json', manifest)
            old_manifest = (root / 'bundle.json').read_bytes()
            doc = {**synthetic_index(), 'source_swf_sha256': checksum}
            # Valid old indexes need not have the exporter's exact whitespace or escaping.
            before = json.dumps(doc, indent=2).encode('ascii')
            (root / INDEX).write_bytes(before)
            mtime = (root / INDEX).stat().st_mtime_ns
            args = dict(apk=None, swf=swf, bundle=root, ffdec=ffdec_home(), jjs=os.environ.get('JJS'),
                        modules='presets', allow_unknown_hash=False)
            replace = Path.replace

            def fail_commit(src, dst):
                if dst == root / 'bundle.json':
                    raise PermissionError('fixture: manifest busy')
                return replace(src, dst)

            with patch('bundle.AUDITED', checksum):
                (root / CATALOG).write_bytes(b'occupied')
                with self.assertRaisesRegex(ValueError, 'ya contiene'):
                    extend_bundle(**args)
                self.assertEqual((root / CATALOG).read_bytes(), b'occupied')
                (root / CATALOG).unlink()
                with patch.object(Path, 'replace', fail_commit), self.assertRaisesRegex(PermissionError, 'manifest busy'):
                    extend_bundle(**args)
                self.assertFalse((root / CATALOG).exists())
                self.assertFalse((root / OBJECTS).exists())
                self.assertEqual((root / 'bundle.json').read_bytes(), old_manifest)
                self.assertEqual((root / INDEX).stat().st_mtime_ns, mtime)
                extended = extend_bundle(**args)
                self.assertEqual((root / INDEX).read_bytes(), before)
                self.assertEqual((root / INDEX).stat().st_mtime_ns, mtime)
                self.assertEqual(extended['modules']['presets'].pop('catalog'), CATALOG)
                self.assertEqual(extended['modules']['presets'].pop('objects'), OBJECTS)
                self.assertEqual(extended, manifest)
                catalog = read_json(root / CATALOG)
                legacy = {**manifest, 'modules': {'presets': {'index': INDEX, 'catalog': CATALOG}}}
                write_json(root / 'bundle.json', legacy)
                with self.assertRaisesRegex(ValueError, 'ya contiene la ruta'):
                    extend_bundle(**args)
                (root / OBJECTS).unlink()
                good_name = catalog['clubs'][0]['name']
                catalog['clubs'][0]['name'] = 'changed fixture'
                write_json(root / CATALOG, catalog)
                with self.assertRaisesRegex(ValueError, 'catalog.json no corresponden'):
                    extend_bundle(**args)
                self.assertFalse((root / OBJECTS).exists())
                self.assertEqual(read_json(root / 'bundle.json'), legacy)
                catalog['clubs'][0]['name'] = good_name
                catalog_bytes = json.dumps(catalog, indent=1).encode('ascii')
                (root / CATALOG).write_bytes(catalog_bytes)
                catalog_mtime = (root / CATALOG).stat().st_mtime_ns
                upgraded = extend_bundle(**args)
                self.assertEqual(upgraded['modules']['presets'].pop('objects'), OBJECTS)
                self.assertEqual(upgraded, legacy)
                self.assertEqual((root / CATALOG).read_bytes(), catalog_bytes)
                self.assertEqual((root / CATALOG).stat().st_mtime_ns, catalog_mtime)
                self.assertEqual((root / INDEX).read_bytes(), before)
                self.assertEqual((root / INDEX).stat().st_mtime_ns, mtime)
                write_json(root / CATALOG, {**catalog, 'source_swf_sha256': '0'*64})
                with self.assertRaisesRegex(ValueError, 'otro SWF'):
                    verify_bundle_presets(root)
                (root / CATALOG).unlink()
                with self.assertRaisesRegex(ValueError, 'ausente'):
                    verify_bundle_presets(root)
                write_json(root / 'bundle.json', manifest)
                (root / OBJECTS).unlink()
                wrong = {**doc, 'slots': doc['slots'][::-1]}
                write_json(root / INDEX, wrong)
                with self.assertRaisesRegex(ValueError, 'no corresponden'):
                    extend_bundle(**args)
                self.assertFalse((root / CATALOG).exists())
                self.assertEqual(read_json(root / INDEX), wrong)
