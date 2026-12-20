import copy
import os
import tempfile
import unittest
from pathlib import Path

from bundle import verify_visual_texts
from gacha_data import ELEMENTS, SPECIAL, intervals, project, read_facts, validate
from test_combat_data import guarded_swf
from timelines import ffdec_home, write_json


def synthetic_facts():
    names = [*(f'maxgacha{x}' for x in (*ELEMENTS, *SPECIAL)), 'maxpet', 'maxlpet']
    def guards(values):
        return [v for i,n in enumerate(values) for v in [('first' if i == 0 else 'hi', n), ('lo', n+1)]]
    rates = {'gpull1':guards([100,300,700]), 'gpull2':[('lo',1),('hi',500),('lo',501)],
             'gpull3':guards([50,150,250,350,450])+guards([10,20,30,40,50]), 'gpull4':guards([400,600,800])}
    offers = {}
    for mode, count in enumerate((1,10,40,1,10,1,10,40,1,10,40), 1):
        key = 'o2' if mode >= 9 else 'o3' if mode in (4,5) else 'o1'
        offers[str(mode)] = {'gachagopulls':count, key:count*3}
        if mode < 9:
            offers[str(mode)]['o5'] = count
    pages = {str(i):{'featurednum':0 if i == 8 else 4, **{f'fc{n}':10+i+n for n in range(1,6)}} for i in range(1,19)}
    return dict(widths=dict.fromkeys(names,2), starts={k:3*i+1 for i,k in enumerate(names)}, pages=pages,
                rolls={k:{'denominator':1000,'bounds':v} for k,v in rates.items()}, offers=offers,
                overflow={f'gachagold{i}':i for i in (1,2,3)})


class GachaData(unittest.TestCase):
    def test_static_reader_separates_pages_and_debits(self):
        methods = 'frame11 frame65 switchgachachar gpull1 gpull2 gpull3 gpull4'.split()
        fields = 'maxgachawind gachapage fc1 featurednum gachaselect o1 gachagopulls'.split()
        def emit(q, lit, write, guard):
            return {'frame11': write('maxgachawind', lit(3)),
                    'switchgachachar': guard('gachapage', 2, write('fc1', lit(17))) +
                                       guard('gachapage', 4, write('fc1', lit(9))),
                    'frame65': guard('gachaselect', 1, write('o1', b'\xd0\x66'+q('o1')+lit(7)+b'\xa1') +
                                     write('gachagopulls', lit(1)))}
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'guarded.swf'
            path.write_bytes(guarded_swf(methods, fields, emit))
            facts = read_facts(path, ffdec_home(), os.environ.get('JJS'), Path(tmp))
        self.assertEqual(facts['pages'], {'2': {'fc1': 17}, '4': {'fc1': 9}})
        self.assertEqual(facts['offers'], {'1': {'o1': 7, 'gachagopulls': 1}})
        self.assertEqual(facts['widths'], {'maxgachawind': 3})

    def test_delta_checks_old_text_ids_without_copying(self):
        with tempfile.TemporaryDirectory() as tmp:
            old, stage = (Path(tmp) / name for name in ('old', 'stage'))
            old.mkdir()
            stage.mkdir()
            for module in ('gacha', 'units'):
                manifest = dict(source_swf_sha256='a'*64, modules={'texts': {'index': 'text.json'},
                                                                   module: {'leaf_assets': 'delta.json'}})
                write_json(stage / 'delta.json', {'unsupported': {'6': 'DefineEditText'}})
                for tag in ('DefineEditText', 'DefineText', None):
                    rows = [] if tag is None else [{'id': 6, 'tag': tag}]
                    write_json(old / 'text.json', dict(source_swf_sha256='a'*64, texts=rows))
                    if tag == 'DefineEditText':
                        verify_visual_texts(manifest, stage, old)
                    else:
                        with self.subTest(module=module, tag=tag), self.assertRaisesRegex(ValueError, 'texto incompatible'):
                            verify_visual_texts(manifest, stage, old)
            self.assertFalse((stage / 'text.json').exists())

    def test_projection_keeps_draw_order_and_preview_separate(self):
        facts = synthetic_facts()
        doc = validate(project(facts, 'a'*64), 'a'*64)
        standard, ticket, gold, feature = (doc['banners'][i-1] for i in (1,7,8,9))
        self.assertEqual([b['through'] for b in standard['bands']], [100,300,700,1000])
        self.assertEqual(ticket['bands'][0]['pools'], list(ELEMENTS))
        self.assertEqual([o['counter'] for o in gold['offers']], [0,0,0])
        common, fixed = [doc['pools'][band['pools'][0]] for band in feature['bands'][3:5]]
        self.assertEqual(common['choices'], feature['preview'][1:4])
        self.assertEqual(fixed['fixed'], feature['preview'][0])
        self.assertNotIn('choices', fixed)
        self.assertEqual(doc['pools']['wind'], {'kind':'unit', 'first':4, 'count':2})

    def test_rejects_gaps_and_malformed_indices(self):
        with self.assertRaisesRegex(ValueError, 'hueco'):
            intervals([('first', 5), ('lo', 7)], 10)
        raw = synthetic_facts()
        del raw['pages']['4']
        with self.assertRaisesRegex(ValueError, 'selectores'):
            project(raw, 'a'*64)
        doc = project(synthetic_facts(), 'a'*64)
        for field, value in [('through', 1000), ('pools', ['absent'])]:
            bad = copy.deepcopy(doc)
            bad['banners'][0]['bands'][0][field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate(bad, 'a'*64)
        doc['pools']['wind']['count'] = 277
        with self.assertRaisesRegex(ValueError, 'dominio'):
            validate(doc, 'a'*64)
