"""Reference-only tables. Resolve ordered SWF writes against a concrete selection, never RNG."""


def resolved(writes, **selection):
    result = {}
    for guards, field, value in writes:
        if all((selection.get(key.lstrip('!')) in ids) != key.startswith('!') for key, ids in guards.items()):
            if isinstance(value, dict) and 'add_pick' in value:
                value = value['add_pick'] + selection['battlepick']
            result[field] = value
    return result


def loot(fields):
    return {'gem_chance': fields['dropgemschance'], 'gold_chance': fields['dropgoldchance'],
            'gold_base': fields['dropgoldamount'], 'chest_chances': [fields[f'dropchestchance{i}'] for i in (1, 2, 3)],
            'chest_types': [fields[f'dropchesttype{i}'] for i in (1, 2, 3)]}


def reference_tables(src, doc, recipe_entry):
    aux = src['auxiliary']
    modes = ('story', 'tower', 'gate', 'training', 'shadow', 'secret')
    default = resolved(src['defaultArena'])['bgbattle']
    arenas = {m: {} for m in modes}
    rewards = {m: {} for m in modes}
    tower = {'routes': {}, 'floors': {}, 'gates': {}}
    enemies = {}
    for g, f, v in aux:
        for enemy in g.get('enemy_id', []):
            row = enemies.setdefault(str(enemy), {})
            name = {'enenname': 'name', 'eele': 'element', 'enehp': 'hp', 'eneatk': 'atk', 'enedef': 'def',
                    'enecrit': 'crit_rate', 'enecritdmg': 'crit_factor', 'eneatkbuff': 'atk_pct', 'bosscard': 'portrait'}[f]
            if name in row:
                raise ValueError(f'combat_data: atributo enemigo duplicado, {enemy}/{name}')
            row[name] = [v, 0] if name in ('hp', 'atk') and type(v) is int else v
    for key, row in doc['story'].items():
        ch = 1 if int(key) <= 28 else 2
        data = resolved(aux, battlemode=1, chp=ch, battlepick=int(key)-(ch-1)*30)
        arenas['story'][key] = data.get('bgbattle', default)
        rewards['story'][key] = dict(xp=row['xp'], **loot(data))

    for route in range(1, 7):
        data = resolved(aux, battlemode=2, battlepick=1, towerpick=route)
        if data['bgbattle'] != {'read': 'towerpick', 'lexical': False}:
            raise ValueError('combat_data: arena de ruta no resuelta')
        arenas['tower'][str(route)] = route
        banks = {}
        for field, bank in [('rndene', 'normal'), ('rndenex', 'high')]:
            limits = []
            for n in range(1, 6):
                offset, width = data[field + str(n)]
                start = data['battleaddnum'] + offset
                limits.append([start, start + width - 1])
            banks[bank] = limits
        tower['routes'][str(route)] = banks

    for floor in (*range(1, 21), 101, 102):
        gate = floor >= 101
        group = floor - 100 if gate else 1 if floor <= 10 else 2
        card = resolved(src['towerCard'], towerset=group, towerpick=7 if gate else 1)
        level = card['stagelevel']
        if not gate:
            base, step = level
            level = base + step * floor
        xp = resolved(src['towerXp'], towerset=group)['bxp']
        row = {'level': level, 'xp': xp, 'waves': []}
        for w in range(1, card['stagewaves'] + 1):
            data = resolved(aux, battlemode=2, battlepick=floor, wave=w, towerpick=7 if gate else 1)
            row['waves'].append([recipe_entry(data[f'enemy{i}'], None, w, i) for i in range(1, 6)])
        key = str(floor)
        rewards['gate' if gate else 'tower'][key] = dict(xp=xp, **loot(data))
        if gate:
            arenas['gate'][key] = data['bgbattle']
            row['actions'] = [data[f'bossattack{i}'] for i in range(1, 5)]
            for name, prefix in [('increase', 'bossbuff'), ('decrease', 'bossdebuff')]:
                row[name] = [data[prefix+k] for k in ('atk', 'def', 'critrate', 'critdmg')]
        tower['gates' if gate else 'floors'][key] = row

    for key in doc['training']:
        pick = int(key)
        data = resolved(aux, battlemode=3, battlepick=pick)
        card = resolved(src['trainingCard'], battlepick=pick)
        arenas['training'][key] = data['bgbattle']
        rewards['training'][key] = dict(level=card['stagelevel'], xp=card['bxp'], **loot(data))
    for key in doc['shadow']:
        pick = int(key)
        rows = rewards['shadow'][key] = {}
        for d, name in [(1, 'easy'), (2, 'hard')]:
            stats = resolved(src['shadowStats'], battlepick=pick, bossdifficulty=d)
            card = resolved(src['shadowLevel'], bossdifficulty=d)
            data = dict(battlemode=4, battlepick=pick, bossdifficulty=d)
            first = resolved(aux, **data, firsttimestage=3)
            repeat = resolved(aux, **data, firsttimestage=1)
            arenas['shadow'][key] = repeat['bgbattle']
            rows[name] = {'xp': resolved(src['shadowXp'])['bxp'], 'level': card['stagelevel'],
                          'max_hp': stats['startmaxhp'], 'atk': stats['startatk'],
                          'modifiers': [stats['start'+k+'buff'] for k in ('atk', 'def', 'crit', 'critdmg')],
                          'first': loot(first), 'repeat': loot(repeat)}
    secret = resolved(aux, battlemode=5, battlepick=1)
    arenas['secret']['1'] = secret['bgbattle']
    rewards['secret']['1'] = loot(secret)
    bonus = {}
    for guards, _, amount in src['bonus']:
        for mode in guards.get('battlemode', []):
            if mode in bonus and amount != bonus[mode]:
                raise ValueError('combat_data: bono de victoria ambiguo')
            bonus[mode] = amount
    rewards['clear_bonus_gems'] = {name: bonus[i] for i, name in enumerate(('story','tower','training','shadow','secret'), 1)}
    return dict(tower=tower, arenas=arenas, rewards=rewards, enemies=enemies)
