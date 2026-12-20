import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from apk import digest
from bundle import extend_bundle, modules_for_source
from extra_slots import INDEX, project, validate, verify_bundle_extra_slots
from test_combat_data import guarded_swf
from test_presets import tokens
from timelines import ffdec_home, read_json, write_json


def synthetic_reserve_writes():
    tail = '|'.join(tokens(77, local=False)[1:])
    return [(kind, str(i), name if kind == 'extraname' else name+'|'+tail)
            for kind in ('extraslot', 'extraname') for i in range(90, 0, -1) for name in [f'Fixture {i}']]


class ExtraSlots(unittest.TestCase):
    def test_template_is_lossless_and_refuses_inconsistent_selectors(self):
        writes = synthetic_reserve_writes()
        checksum = 'b'*64
        doc = project(writes, checksum)
        for _, n, record in writes[:90]:
            self.assertEqual(doc['names'][int(n)-1]+'|'+doc['template_tail'], record)
        kind, key, full = writes[0]
        for bad in [writes[1:], writes + [writes[-1]], [('extraslot','91',full),*writes[1:]],
                    [(kind,key,'changed'+full),*writes[1:]], [(kind,key,full[:-1]+'0'),*writes[1:]]]:
            with self.assertRaises(ValueError) as e:
                project(bad, checksum)
            self.assertNotIn('Fixture', str(e.exception))
        for i, wrong in [(0,'x¦y'), (9,'-2147483649'), (277,'01'), (278,'0x112233'), (443,'112233\n')]:
            tail = doc['template_tail'].split('|')
            tail[i] = wrong
            with self.assertRaises(ValueError):
                validate({**doc, 'template_tail':'|'.join(tail)}, checksum)
        with self.assertRaises(ValueError):
            validate(doc, 'a'*64)
        with self.assertRaises(ValueError):
            modules_for_source(('extra_slots',), checksum)

    def test_initializer_to_incremental_bundle_on_synthetic_swf(self):
        # The fixture writer counts ASCII characters rather than UTF-8 bytes.
        writes = [(kind,key,value.replace('¿','?').replace('í','i')) for kind,key,value in synthetic_reserve_writes()]
        fields = [kind+key for kind,key,_ in writes]+[value for _,_,value in writes]

        def emit(q, lit, write, guard):
            literal = lambda s: b'\x2c'+q(s)
            straight = b''.join(write(kind+key,literal(value)) for kind,key,value in writes)
            decoy = write('extraname1',literal(writes[0][-1]))
            return {'frame5': straight+guard('extraname1', 0, decoy)}

        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            swf, root = base/'reserve.swf', base/'copy'
            swf.write_bytes(guarded_swf(['frame5'], fields, emit))
            checksum = digest(swf)
            root.mkdir()
            previous = dict(schema_version=1, scale=2, source_swf_sha256=checksum,
                            modules={'texts': {'index':'texts/index.json'}})
            write_json(root/'bundle.json', previous)
            self.assertIsNone(verify_bundle_extra_slots(root))
            args = dict(apk=None, swf=swf, bundle=root, ffdec=ffdec_home(), jjs=os.environ.get('JJS'),
                        modules='extra_slots', allow_unknown_hash=True)
            with patch('bundle.RAW',base), patch('bundle.AUDITED',checksum):
                extend_bundle(**args)
                self.assertEqual(verify_bundle_extra_slots(root), project(writes, checksum))
                with self.assertRaisesRegex(ValueError, 'ya contiene'):
                    extend_bundle(**args)
            manifest = read_json(root/'bundle.json')
            self.assertEqual(manifest['modules'].pop('extra_slots'), {'index':INDEX})
            self.assertEqual(manifest, previous)
