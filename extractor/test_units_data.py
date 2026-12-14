import copy
import os
import tempfile
import unittest
from pathlib import Path

from test_combat_data import guarded_swf
from timelines import ffdec_home
from units_data import project, read_facts, validate


def synthetic_units():
    defaults = {f'{prefix}{i}': value for prefix, count, value in
                [('c', 277, -1), ('xp', 277, 0), ('sk', 277, 1), ('pa', 277, 1), ('p', 150, 0)]
                for i in range(1, count + 1)}
    defaults.update(c8=0, p14=2, party=3, petparty=4)
    for key, count, width, first in [('unit', 10, 7, 8), ('pet', 6, 10, 14)]:
        defaults.update({f'{key}{s}x{t}': first if s == 1 else 0 for s in range(1, width+1) for t in range(1, count+1)})
    def price(n):
        return {'1': n, '2': n+1, '3': n+2, 'gold': 11*n}
    limits = [6, 17, 28, 39, 50, 100]
    return dict(defaults=defaults, levels={str(i): dict(xphigh=(i-1)*7, xpneed=7) for i in range(1, 101)},
                prices={**{k: {str(i): price(i*j) for i in range(1, 6)} for k,j in [('sk',2), ('pa',3)]},
                        'awaken': {str(i): price(i) for i in limits}}, caps=[(i-1)*7 for i in limits],
                awakenXp={str(i): i*7 for i in limits[:-1]}, gains={'1': 3, '2': 7, '3': 17}, gold=4, batch=9)


class UnitsData(unittest.TestCase):
    def test_static_reader_uses_initializer_and_guarded_rank(self):
        panel = 'updateall enhanceupdate enhancego awakengo enhbt1x enhbt2x enhbt3x'.split()
        fields = 'c8 currentchar sk needski1 enhpick enhgainexp enhtotal'.split()
        def emit(q, lit, write, guard):
            data = write('needski1', lit(13))
            return {'frame5': write('c8', lit(4)) + guard('c8', 0, write('c8', lit(6))),
                    'updateall': b'\xd0\x2c'+q('sk')+b'\xd0\x66'+q('currentchar')+b'\xa0\x66'+q('sk')+lit(3)+
                                 b'\x14'+len(data).to_bytes(3, 'little')+data,
                    'enhanceupdate': guard('enhpick', 2, write('enhgainexp', b'\xd0\x66'+q('enhgainexp')+lit(9)+b'\xa0'))}
        with tempfile.TemporaryDirectory() as tmp:
            movie = Path(tmp) / 'units.swf'
            movie.write_bytes(guarded_swf(['frame5','updatelevel'], fields, emit,
                                          extra_classes={'enhancescreen_11446': panel}))
            facts = read_facts(movie, ffdec_home(), os.environ.get('JJS'), Path(tmp))
        self.assertEqual(facts['defaults'], {'c8': 4})
        self.assertEqual(facts['prices'], {'sk': {'3': {'1': 13}}, 'pa': {}, 'awaken': {}})
        self.assertEqual(facts['gains'], {'2': 9})

    def test_independent_skill_prices_caps_and_teams(self):
        raw = synthetic_units()
        sha = 'a'*64
        doc = validate(project(raw, sha), sha)
        self.assertEqual((doc['initial']['parties'][2], doc['initial']['pet_parties'][3]), ([8]+[0]*6, [14]+[0]*9))
        self.assertEqual((doc['skills']['active'][1]['gold'], doc['skills']['passive'][1]['materials']), (44, [6,7,8]))
        self.assertEqual((doc['awaken'][1]['cap_xp'], doc['awaken'][1]['next_xp']), (112,119))
        for mutate in [lambda d: d['initial']['copies'].__setitem__(7,-1),
                       lambda d: d['initial']['pet_parties'][0].__setitem__(1,14),
                       lambda d: d['awaken'][2].update(next_xp=0), lambda d: d['levels'][3].update(width=6),
                       lambda d: d.update(source_swf_sha256='b'*64)]:
            bad = copy.deepcopy(doc)
            mutate(bad)
            with self.assertRaises(ValueError):
                validate(bad, sha)
        del raw['prices']['sk']['2']
        with self.assertRaisesRegex(ValueError, 'selectores'):
            project(raw, sha)
