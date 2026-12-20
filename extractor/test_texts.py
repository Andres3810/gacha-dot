import copy
import tempfile
import unittest
from pathlib import Path

from jsonschema import ValidationError

from apk import RAW
from test_fonts import FontsFFDec as _Fixture, fixture, snapshot
from texts import verify_bundle_texts
from timelines import read_json, schema_check, write_json

cli = _Fixture.cli
del _Fixture  # unittest discovery must not rerun the imported TestCase.


class TextsFFDec(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory(dir=RAW)
        cls.addClassCleanup(tmp.cleanup)
        swf = Path(tmp.name) / 'text.swf'
        cls.root = swf.with_name('bundle')
        fixture('font_fixture.js', swf, 'texts')
        result = cli('export-bundle', '--modules', 'fonts', '--swf', swf, '--out', cls.root)
        if result.returncode:
            raise RuntimeError(result.stderr)
        cls.before = snapshot(cls.root)
        result = cli('extend-bundle', '--modules', 'texts', '--swf', swf, '--bundle', cls.root)
        if result.returncode:
            raise RuntimeError(result.stderr)
        cls.index = verify_bundle_texts(cls.root)
        cls.rows = {r['id']: r for r in cls.index['texts']}

    def test_effective_runs_and_edit_layout(self):
        self.assertEqual(self.index['tag_counts'], {'DefineText': 1, 'DefineText2': 2, 'DefineEditText': 4})
        self.assertEqual(self.rows[10]['runs'][0]['text'], 'AB')
        self.assertEqual([r['text'] for r in self.rows[11]['runs']], ['ñ', '01'])
        self.assertEqual(self.rows[20]['text_matrix'], [1, 0, 0, 1, 0, 0])
        first, second = self.rows[20]['runs']
        self.assertEqual((first['x_offset'], first['y_offset'], first['glyphs']), (-2, 13, [[2, -1]]))
        self.assertEqual((second['font_id'], second['color'], second['font_height'], second['x_offset']), (1, [12,34,56,78], 22, -3))
        edit = self.rows[21]
        self.assertEqual([edit[k] for k in ('bounds','initial_text','variable_name','align','font_height','left_margin','right_margin','indent','leading')],
                         [[0,0,100,30],'AB','fixtureField','center',23,2,4,3,-1])
        self.assertTrue(edit['word_wrap'] and edit['multiline'] and edit['read_only'])
        self.assertIsNone(self.rows[14]['initial_text'])
        self.assertEqual(self.rows[13]['font_id'], 1)

    def test_extension_preserves_existing_files(self):
        after = snapshot(self.root)
        self.assertEqual(after.keys() - self.before.keys(), {'texts/index.json'})
        for name, stamp in self.before.items():
            if name != 'bundle.json':
                self.assertEqual(after[name], stamp)

    def test_invalid_schema_and_inventory(self):
        for row_id, key, value in [(20,'text_matrix',[1]),(21,'align','middle'),(21,'color',[0,0,0,256]),(21,'font_id',-1)]:
            broken = copy.deepcopy(self.index)
            next(r for r in broken['texts'] if r['id'] == row_id)[key] = value
            with self.assertRaises(ValidationError):
                schema_check(broken, 'texts-manifest.schema.json')
        with tempfile.TemporaryDirectory(dir=RAW) as directory:
            out = Path(directory); (out/'texts').mkdir()
            write_json(out/'bundle.json', read_json(self.root/'bundle.json'))
            for change in ({'texts':self.index['texts']*2}, {'source_swf_sha256':'0'*64}):
                write_json(out/'texts'/'index.json', {**self.index, **change})
                with self.assertRaises(ValueError):
                    verify_bundle_texts(out)
