import os
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from apk import RAW, digest
from bundle import extend_bundle, modules_for_source, select_modules
from combat_data import INDEX, SHADOW, STORY, project, read_writes, validate, verify_bundle_combat_data
from test_audio import tag
from timelines import ffdec_home, read_json, write_json


def synthetic_writes():
    src = {k: [] for k in ('cards', 'encounters', 'bosses', 'units', 'auxiliary', 'defaultArena', 'towerCard',
                           'towerXp', 'trainingCard', 'shadowXp', 'shadowLevel', 'shadowStats', 'bonus')}
    def add(section, guards, fields):
        g = {k: [v] if type(v) is int else v for k, v in guards.items()}
        src[section].extend((g, k, v) for k, v in fields.items())
    def ref(name, lexical=False):
        return dict(read=name, lexical=lexical)
    def slots(section, g, values):
        add(section, g, {f'enemy{i}': v for i, v in enumerate(values, 1)})
    aux = 'auxiliary'
    pattern = {f'bossattack{i}': 3 for i in range(1, 5)}
    pattern.update({p+k: 0.75 for p in ('bossbuff', 'bossdebuff') for k in ('atk', 'def', 'critrate', 'critdmg')})
    drop = dict(dropgemschance=7, dropgoldchance=0, dropgoldamount=123)
    drop.update({p+str(i): i for p in ('dropchestchance','dropchesttype') for i in (1, 2, 3)})
    add('defaultArena', {}, {'bgbattle': 7})
    for mode in range(1, 6):
        add(aux, dict(battlemode=mode), drop)
        add('bonus', dict(battlemode=mode), {'bonusgems': mode})
    for key in STORY:
        ch = 1 if key <= 28 else 2
        pick = key-(ch-1)*30
        n = 1 if pick == 28 else ch+1
        add('cards', dict(chp=ch, chapterpart=(pick-1)//4+1, stagepart=(pick-1)%4+1),
            dict(stagelevel=12*ch, bxp=30*ch, stagewaves=n))
        g = dict(battlemode=1, chp=ch, battlepick=pick)
        if pick % 2:
            for section in ('encounters', aux):
                add(section, g, {'bgbattle': 12})
        for w in range(1, n+1):
            slots('encounters', dict(g, wave=w), [w, 0, 0, 0, 1])
    for j in range(1, 278):
        add('units', {}, {f'u{k}x{j}': v for k,v in dict(name=f'Fixture {j}', element=4, skill=21, passive=2,
                                                          hp=j, atk=10, **{'def': 0}).items()})
    for j in range(1, 16):
        g = dict(battlemode=3, battlepick=j)
        add(aux, g, {'bgbattle': 4}); add('trainingCard', dict(battlepick=j), dict(stagelevel=j, bxp=4*j))
        for w in range(1, 4):
            v = [ref('rndene2'), 0, 3, 4, 2]
            if j <= 12 and (j-1)%4 >= 2 and w == 3:
                v[-1] = ref('rnddjenex6', True)
            slots('encounters', dict(g, wave=w), v)
    for j in SHADOW:
        add('bosses', dict(battlepick=j), dict(bossname=f'Card {j}', bossnum=j, bossele=7))
        add('encounters', dict(battlemode=4, battlepick=j), pattern)
    for d in (1, 2):
        add('shadowStats', dict(bossdifficulty=d), {f'start{k}': d*4 for k in ('maxhp','atk','atkbuff','defbuff','critbuff','critdmgbuff')})
        add('shadowLevel', dict(bossdifficulty=d), {'stagelevel': 12*d})
        add('towerXp', dict(towerset=d), {'bxp': 12*d})
        add('towerCard', dict(towerset=d, towerpick=7), dict(stagelevel=d*10, stagewaves=1))
        add('towerCard', {'towerset':d, '!towerpick':7}, dict(stagelevel=[d,3], stagewaves=3))
    add('shadowXp', {}, {'bxp': 400})
    for mode in (4, 5):
        add(aux, dict(battlemode=mode), {'bgbattle': mode})
    add(aux, dict(battlemode=4, bossdifficulty=2), {'dropgoldamount': 90})
    add(aux, dict(battlemode=4, firsttimestage=3), {'dropgoldamount': 30})
    for route in range(1, 7):
        add(aux, dict(battlemode=2, towerpick=route), dict(bgbattle=ref('towerpick'), battleaddnum=route))
    add(aux, dict(battlemode=2), {p+str(i): [i, 2] for p in ('rndene','rndenex') for i in range(1, 6)})
    for floor in (*range(1, 21), 101, 102):
        g = dict(battlemode=2, battlepick=floor)
        if floor >= 101:
            add(aux, g, dict(pattern, bgbattle=9))
        for w in range(1, 2 if floor>=101 else 4):
            slots(aux, dict(g, wave=w), [1 if floor >=101 else ref('rndenex2'), 0, 0, 0, 3])
    for i in (*range(1, 54), 61, 62, 71, 72, 121):
        add(aux, dict(enemy_id=i), dict(enenname=f'E{i}', eele=2, enehp=[42,3], eneatk=4,
                                        enedef=5, enecrit=15, enecritdmg=1.25, eneatkbuff=3))
    return src


def synthetic_index():
    return project(synthetic_writes(), 'a'*64)


def guarded_swf(methods, fields, emit, *, extra_classes=None):
    # Small, never-executed ABC; branch targets delimit the supplied method writes.
    def u(n):
        return bytes([n]) if n < 128 else bytes([128 | n % 128]) + u(n >> 7)
    def seq(rows):
        return u(len(rows)) + b''.join(rows)
    owners = {'MainTimeline': methods, **(extra_classes or {})}
    methods = [key for group in owners.values() for key in group]
    names = [*owners, *methods, *fields]
    def q(name):
        return u(names.index(name)+1)
    def literal(n):
        return b'\x24'+bytes([n])
    def write(name, rhs):
        return b'\xd0'+rhs+b'\x68'+q(name)
    def guard(name, n, body):
        return b'\xd0\x66'+q(name)+literal(n)+b'\x14'+len(body).to_bytes(3,'little')+body
    text = u(38376) + b''.join(u(len(n))+n.encode() for n in names) + bytes(38375-len(names))
    pool = bytes(3)+text+b'\x02\x16\x00\x00'+u(1+len(names))+b''.join(b'\x07\x01'+q(n) for n in names)
    count = 3+len(methods)
    instances = [q(owner)+bytes(4)+seq([q(n)+b'\x01\x00'+u(methods.index(n)+3) for n in group])
                 for owner, group in owners.items()]
    headers = (u(count)+bytes(4)*count+b'\x00'+seq(instances)+b'\x01\x00'*len(owners)+b'\x01\x02'+
               seq([q(owner)+b'\x04\x01'+u(i) for i,owner in enumerate(owners)]))
    bodies = []
    codes = emit(q, literal, write, guard)
    for i in range(count):
        code = (codes.get(methods[i-3], b'') if i >= 3 else b'') + b'\x47'
        bodies.append(u(i)+b'\x03\x01\x00\x01'+u(len(code))+code+b'\x00\x00')
    abc = struct.pack('<HH',16,46)+pool+headers+seq(bodies)
    body = bytes.fromhex('080000180100')+tag(82,bytes(5)+abc)+tag(1)+tag(0)
    return b'FWS\x0b'+struct.pack('<I',8+len(body))+body


class CombatData(unittest.TestCase):
    def test_static_reader_on_synthetic_abc(self):
        methods = 'frame6 pickthestage enemysetup bossdetails frame84 picktowerstage starttowerpick picktrainingstage frame47 shadowpage resultsupdate'.split()
        fields = 'battlemode battlepick wave enemy1 enemy2 rndene4 unamex1 bgbattle'.split()
        def emit(q, literal, write, guard):
            return {'frame84':write('bgbattle',literal(11)),
                    'enemysetup':guard('battlemode',3,guard('battlepick',14,guard('wave',2,
                                      write('enemy1',b'\xd0\x66'+q('rndene4'))+write('enemy2',literal(7)))))}
        RAW.mkdir(exist_ok=True,parents=True)
        with tempfile.TemporaryDirectory(dir=RAW) as tmp:
            path = Path(tmp)/'guarded.swf'
            path.write_bytes(guarded_swf(methods, fields, emit))
            writes = read_writes(path,ffdec_home(),os.environ.get('JJS'),Path(tmp))
        guards = dict(battlemode=[3], battlepick=[14], wave=[2])
        self.assertEqual(writes['encounters'], [[guards,'enemy1',dict(read='rndene4',lexical=False)], [guards,'enemy2',7]])
        self.assertEqual(writes['defaultArena'], [[{},'bgbattle',11]])

    def test_projection_preserves_selectors_roles_and_optional_background(self):
        doc = validate(synthetic_index(), 'a'*64)
        self.assertNotIn('29', doc['story'])
        self.assertNotIn('background', doc['story']['2'])
        self.assertEqual(doc['arenas']['story']['2'], 7)
        self.assertEqual(doc['training']['3'], {'1': [{'bank':'normal','suffix':2},0,3,4,2]})
        self.assertEqual(doc['tower']['floors']['14']['level'], 44)
        self.assertEqual(doc['tower']['routes']['3']['high'][1], [5,6])
        self.assertEqual(doc['rewards']['shadow']['1']['hard']['first']['gold_base'], 30)
        self.assertEqual(doc['rewards']['shadow']['1']['hard']['repeat']['gold_base'], 90)
        self.assertEqual(doc['enemies']['51']['hp'], [42,3]); self.assertEqual(doc['enemies']['61']['atk'], [4,0])
        self.assertEqual(doc['units'][-1]['label'], 'Fixture 277')

    def test_extend_checks_source_and_rolls_back_incomplete_extraction(self):
        RAW.mkdir(exist_ok=True, parents=True)
        with tempfile.TemporaryDirectory(dir=RAW) as tmp:
            base = Path(tmp); root = base/'bundle'; root.mkdir(); swf = base/'fixture.swf'; swf.write_bytes(b'FWSfixture')
            sha = digest(swf); src = synthetic_writes(); before = dict(schema_version=1, scale=2, source_swf_sha256=sha,
                                                                      modules={'audio':{'index':'audio/index.json'}})
            write_json(root/'bundle.json', before); self.assertIsNone(verify_bundle_combat_data(root))
            args = dict(apk=None, swf=swf, bundle=root, modules='combat_data', ffdec=None, jjs=None, allow_unknown_hash=True)
            with self.assertRaisesRegex(ValueError, 'SHA-256 auditado'): extend_bundle(**args)
            with patch('bundle.AUDITED',sha), patch('combat_data.read_writes',return_value=src):
                missing = src['units'].pop()
                with self.assertRaises(ValueError): extend_bundle(**args)
                self.assertFalse((root/INDEX).exists()); self.assertEqual(read_json(root/'bundle.json'),before)
                src['units'].append(missing); extend_bundle(**args)
                with self.assertRaisesRegex(ValueError,'ya contiene'): extend_bundle(**args)
            doc = verify_bundle_combat_data(root); self.assertEqual(doc['source_swf_sha256'],sha)
            doc['units'].reverse(); write_json(root/INDEX,doc)
            with self.assertRaisesRegex(ValueError,'consecutivos'): verify_bundle_combat_data(root)
            with self.assertRaisesRegex(ValueError,'otro SWF'): validate(doc, '0'*64)

    def test_reject_ambiguous_writes_and_reserved_wave(self):
        src = synthetic_writes(); src['cards'].append(src['cards'][0])
        with self.assertRaisesRegex(ValueError, 'duplicada'): project(src,'a'*64)
        doc = synthetic_index(); doc['training']['3']['3'] = doc['training']['3']['1']
        with self.assertRaisesRegex(ValueError,'interna'): validate(doc,'a'*64)
        self.assertNotIn('combat_data', modules_for_source(select_modules('all'), '0'*64, implicit_all=True))
