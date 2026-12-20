"""Publish selected scene roots as existing v2 trees and one shared leaf index."""

import os
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

from apk import RAW, air_entry, digest
from leaves import collect_batch, leaf_index, png_size, reachable_ids, timeline_ids, validate_index
from timelines import nashorn, read_json, read_tree_v2, replay, scan, schema_check, write_json


AUDITED = 'e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37'
ROOTS = {
    'character': {'actor': 24343},
    'units': {'plate': 28919, 'detail': 29044, 'party': 29082, 'hint': 29086, 'heading': 29089,
              'enhance': 29195, 'grid': 29279, 'pets': 29323, 'pet_notice': 29327, 'pet_heading': 29330},
    'gacha': {'preview': 29852, 'materials': 29867, 'banner': 29949, 'pages': 29976,
              'heading': 29979, 'insufficient': 29984, 'rates': 30030, 'results': 30115,
              'result_actions': 30131, 'result_heading': 30133, 'speed': 30135, 'chat': 30137,
              'invocation': 30166, 'unit_reveal': 30183, 'skip': 30186},
    'studio': {'scene_tools': 31198, 'actor_tools': 31214, 'actor_slots': 31222,
               'scene_slots': 31285, 'objects': 31311, 'pets': 31332, 'move': 31341,
               'chat': 31374, 'face': 31400, 'pose': 31407, 'narrator': 31479,
               'narrator_display': 31481, 'quick_edit': 31523, 'stage_border': 31524,
               'pet_entity': 2250, 'object_entity': 4272},
    'backgrounds': {'base': 24708, 'backdrop': 25165, 'foreground': 25649},
    'ui': {'top_bar': 25541, 'slots': 25837, 'navigation': 25905, 'customizer': 28001,
           'background_picker': 28303, 'palette': 28343,
           'home_beats': 24517, 'news_banner': 25568, 'gift_button': 25572, 'tool_strip': 25576,
           'free_gems': 25680, 'editor_slot': 25842, 'gift_panel': 28074, 'news_panel': 28117,
           'slot_exchange': 28161, 'home_profile': 28179, 'restore_ui': 28345, 'release_input': 28347,
           'code_panel': 28413, 'ad_panel': 28456, 'ad_wait': 28460, 'tutorial': 28645,
           'music_transition': 28654, 'rating': 28671, 'player_profile': 28729, 'loading': 28734},
    'memory_match': {'board': 30526},
    'minigames': {'dance_stage': 30190, 'left_dancer': 30226, 'right_dancer': 30232,
                  'left_panel': 30214, 'right_panel': 30207, 'cue': 30249, 'dance_hud': 30258,
                  'whack_hud': 30348, 'whack_hole': 30355, 'usagi_back': 30358,
                  'usagi_ground': 30364, 'usagi_front': 30384, 'usagi_target': 30372, 'usagi_hud': 30482},
    'combat': {'arena': 30608, 'enemy': 30877, 'party': 30901, 'hud': 30931},
    'combat_secret': {'illustration': 29255},
    'combat_ui': {'modes': 29333, 'shadow_lock': 29338, 'heading': 29341, 'discs': 29358,
                  'stages': 29373, 'guide': 24461, 'card_plate': 29376, 'card': 29393,
                  'back': 29395, 'start': 29407, 'chapter': 29410, 'chapters': 29428,
                  'towers': 29485, 'tower_set': 29488, 'tower_sets': 29496,
                  'shadow_training': 29524, 'grade_lock': 29528, 'grade': 29540,
                  'shadow_grades': 29555, 'bosses': 29582, 'boss_card': 29711,
                  'difficulty': 29723, 'clear_mark': 29728, 'boss_notice': 29731, 'reset': 29740,
                  'fire': 30879, 'auto_message': 30914, 'target_stats': 30944, 'mp': 30966,
                  'team_stats': 30969, 'team_boost': 30987, 'enemy_boost': 31005,
                  'wave_intro': 31020, 'skill': 31042, 'pause': 31073, 'repeat': 30591,
                  'last_actor': 31078, 'result_shade': 31081, 'secret_end': 31087,
                  'result_plate': 31088, 'outcome': 31094, 'rewards': 31137, 'level_up': 31108,
                  'xp_bar': 31145, 'result_actions': 31158},
    'arcade_menu': {'backdrop': 28917, 'cards': 29752, 'bits': 29755,
                    'heading': 29758, 'exchange': 29786, 'memory_stage': 30524},
    'arcade_play': {'click': 24492, 'info_plate': 29789, 'info': 29813, 'difficulty': 29821,
                    'back': 29823, 'start': 29832, 'record': 29838, 'rates': 29848,
                    'checks': 30200, 'green_pad': 30217, 'pink_pad': 30220, 'gains': 30236,
                    'round_clear': 30239, 'arrow_hit': 30241, 'dance_lives': 30261, 'pause': 30263,
                    'loss': 30267, 'confirm': 30277, 'results': 30328, 'ready': 30334,
                    'zone': 199, 'usagi_controls': 30511, 'release': 30513, 'threat': 30522,
                    'memory_hud': 30538, 'bonus': 30542},
    'screens': {
        'title_background': 24516, 'title_beats': 24518, 'title_caption': 24520,
        'title_brand': 24468, 'title_prompt': 24528, 'title_restore': 24531,
        'title_terms': 24534, 'title_language': 24551, 'title_exit_fade': 24553,
        'title_particle': 4281, 'screen_fade': 24496,
        'options_beats': 28736, 'options_toggle': 28739, 'options_panel': 28741,
        'options_reset_data': 28745, 'options_reset_studio': 28748, 'options_labels': 28769,
        'options_language_icon': 24550, 'options_header_plate': 28771, 'options_header': 28774,
    },
}
CORE = ('character', 'backgrounds', 'ui', 'memory_match')
LEAF_ROOTS = {'minigames': {'whack_usagi_backplate': 30335}, 'screens': {'title_logo': 24426}}
LEAF_ROOTS['gacha'] = {'retry_plate': 30065, 'pull_plate': 30067}
LEAF_ROOTS['units'] = {'pet_plate': 29280}
LEAF_ROOTS['combat_ui'] = {f'stage_{i}': i for i in (28026, 28027, 28028, 28033, 28034, 28035,
                                                      28037, 28038, 28039, 29342, 29497, 29510)}
# Self-contained modules: one folder named after the module, no entry in the shared leaf index.
OPTIONAL = ('audio', 'fonts', 'texts', 'arcade_messages', 'presets', 'combat_data', 'gacha_data', 'units_data', 'extra_slots')
AUDITED_ONLY = ('presets', 'combat_data', 'gacha_data', 'units_data', 'extra_slots')
VISUAL_DELTAS = ('screens', 'arcade_menu', 'arcade_play', 'combat_ui', 'combat_secret', 'studio', 'gacha', 'units')


def optional_module(name):
    if name == 'extra_slots':
        from extra_slots import export_extra_slots, verify_bundle_extra_slots
        return export_extra_slots, verify_bundle_extra_slots
    if name == 'units_data':
        from units_data import export_units_data, verify_bundle_units_data
        return export_units_data, verify_bundle_units_data
    if name == 'gacha_data':
        from gacha_data import export_gacha_data, verify_bundle_gacha_data
        return export_gacha_data, verify_bundle_gacha_data
    if name == 'combat_data':
        from combat_data import export_combat_data, verify_bundle_combat_data
        return export_combat_data, verify_bundle_combat_data
    if name == 'presets':
        from presets import export_presets, verify_bundle_presets
        return export_presets, verify_bundle_presets
    if name == 'arcade_messages':
        from texts import export_arcade_messages, verify_arcade_messages
        return export_arcade_messages, verify_arcade_messages
    if name == 'texts':
        from texts import export_texts, verify_bundle_texts
        return export_texts, verify_bundle_texts
    if name == 'audio':
        from audio import export_audio, verify_bundle_audio
        return export_audio, verify_bundle_audio
    from fonts import export_fonts, verify_bundle_fonts
    return export_fonts, verify_bundle_fonts


def select_modules(value):
    available = (*ROOTS, *OPTIONAL)
    if value == 'all':
        return available
    names = tuple(name for part in value.split(',') for name in (CORE if part.strip() == 'core' else (part.strip(),)))
    if len(names) != len(set(names)) or any(name not in available for name in names):
        raise ValueError('--modules: usar core, all o nombres distintos separados por comas: ' + ', '.join(available))
    return names


def modules_for_source(selected, checksum, *, implicit_all=False):
    if checksum == AUDITED:
        return selected
    for name in AUDITED_ONLY:
        if name in selected:
            if not implicit_all:
                raise ValueError(f'{name} requiere el SHA-256 auditado; no hay selectores verificados para este origen')
            print(f'ADVERTENCIA: se omite {name} en all: origen no auditado', file=sys.stderr, flush=True)
    return tuple(name for name in selected if name not in AUDITED_ONLY)


def memory_recipe(clips, checksum, timeline):
    card, face = 30525, 25546
    frames = clips.get(card, {}).get('frames', [])
    if (len(frames) < 5 or face not in clips or not any(p['depth'] == 1 and p['symbolId'] == face
                                                       for p in frames[4]['placements'])):
        raise ValueError('La receta Memory Match no corresponde a la estructura de la carta')
    return {'swfSha256': checksum, 'timelines': timeline, 'clips': {
        'back': {'root': card, 'frame': 1}, 'front': {'root': card, 'frame': 5, 'face_depth_path': [1]}}}


def publish(stage, output):
    # Windows may deny a directory rename briefly while a freshly written PNG is open.
    for attempt in range(6):
        try:
            stage.rename(output)
            return
        except PermissionError as exc:
            if getattr(exc, 'winerror', None) not in (5, 32) or attempt == 5 or output.exists():
                raise
            print(f'Publicacion temporalmente bloqueada ({exc.winerror}); reintentando...', file=sys.stderr)
            time.sleep(0.25 * 2**attempt)


def open_source(apk, swf, scratch, allow_unknown_hash):
    if (apk is None) == (swf is None):
        raise ValueError('Indicar exactamente uno de --apk y --swf')
    if apk is not None:
        swf = scratch / 'input.swf'
        with zipfile.ZipFile(apk) as archive, archive.open(air_entry(archive)) as src, swf.open('xb') as dst:
            shutil.copyfileobj(src, dst, 1024 * 1024)
    swf = swf.resolve(strict=True)
    with swf.open('rb') as stream:
        if stream.read(3) not in (b'FWS', b'CWS', b'ZWS'):
            raise ValueError('Firma SWF no admitida')
    checksum = digest(swf)
    if checksum != AUDITED:
        msg = f'SHA-256 {checksum} distinto del auditado {AUDITED}'
        if not allow_unknown_hash:
            raise ValueError(msg + '; --allow-unknown-hash acepta IDs no verificados')
        print('ADVERTENCIA:', msg, file=sys.stderr, flush=True)
    return swf, checksum


def export_optional(selected, swf, ffdec, jjs, scratch, stage, manifest):
    """Export the self-contained modules into the stage, write its manifest and reread what was written."""
    checksum = manifest['source_swf_sha256']
    chosen = [name for name in OPTIONAL if name in selected]
    for name in chosen:
        manifest['modules'][name] = optional_module(name)[0](swf, ffdec, jjs, scratch, stage, checksum, checksum == AUDITED)
    schema_check(manifest, 'bundle.schema.json')
    write_json(stage / 'bundle.json', manifest)
    for name in chosen:
        optional_module(name)[1](stage)
    return chosen


def export_bundle(*, apk, swf, output, ffdec, jjs, scale, modules, allow_unknown_hash):
    selected = select_modules(modules)
    if scale not in (1, 2, 4):
        raise ValueError('--scale debe ser 1, 2 o 4')
    if (apk is None) == (swf is None):
        raise ValueError('Indicar exactamente uno de --apk y --swf')
    output = output.resolve()
    if not output.is_relative_to(RAW.resolve()) or output == RAW.resolve():
        raise ValueError('--out debe ser un subdirectorio nuevo del directorio privado de extraccion')
    if os.path.lexists(output):
        raise ValueError('--out ya existe; elegir un directorio nuevo')
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        scratch = Path(temp)
        swf, checksum = open_source(apk, swf, scratch, allow_unknown_hash)
        selected = modules_for_source(selected, checksum, implicit_all=modules == 'all')
        stage = scratch / 'bundle'
        stage.mkdir()
        manifest = {'schema_version': 1, 'source_swf_sha256': checksum, 'scale': scale, 'modules': {}}
        visual = [name for name in selected if name in ROOTS]
        if visual:
            export_visuals(visual, swf, ffdec, jjs, scratch, stage, manifest)
        export_optional(selected, swf, ffdec, jjs, scratch, stage, manifest)
        verify_visual_texts(manifest, stage)
        if visual:
            verify_visuals(stage)
        publish(stage, output)
    return manifest


def extend_bundle(*, apk, swf, bundle, ffdec, jjs, modules, allow_unknown_hash):
    """Publish new files first and atomically commit the manifest last. Existing assets are immutable."""
    selected = select_modules(modules)
    if any(name not in (*OPTIONAL, *VISUAL_DELTAS) for name in selected):
        raise ValueError('extend-bundle admite deltas visuales o modulos autonomos: ' + ', '.join((*VISUAL_DELTAS, *OPTIONAL)))
    if len(set(selected).intersection(VISUAL_DELTAS)) > 1:
        raise ValueError('Aplicar los deltas visuales de uno en uno para reutilizar sus PNG')
    if (apk is None) == (swf is None):
        raise ValueError('Indicar exactamente uno de --apk y --swf')
    bundle = bundle.resolve()
    if not bundle.is_relative_to(RAW.resolve()) or bundle == RAW.resolve():
        raise ValueError('--bundle debe ser un subdirectorio del directorio privado de extraccion')
    lock = bundle.with_name(f'.{bundle.name}.extend.lock')
    with lock.open('xb'):
        pass
    try:
        return _extend_locked(apk, swf, bundle, ffdec, jjs, selected, allow_unknown_hash)
    finally:
        lock.unlink()


def _extend_locked(apk, swf, bundle, ffdec, jjs, selected, allow_unknown_hash):
    original = bundle / 'bundle.json'
    require_local(original, bundle)
    manifest = read_json(original)
    schema_check(manifest, 'bundle.schema.json')
    preset_additions = []
    previous_presets = manifest['modules'].get('presets', {})
    if 'presets' in selected and previous_presets:
        from presets import CATALOG, OBJECTS, verify_bundle_presets
        preset_additions = [path for key, path in [('catalog', CATALOG), ('objects', OBJECTS)] if key not in previous_presets]
    present = [name for name in selected if not (preset_additions and name == 'presets') and
               (name in manifest['modules'] or os.path.lexists(bundle / name))]
    if present:
        raise ValueError('El bundle ya contiene: ' + ', '.join(present))
    if preset_additions:
        for path in preset_additions:
            if os.path.lexists(bundle / path):
                raise ValueError(f'El bundle ya contiene la ruta {path}')
        verify_bundle_presets(bundle)
    visual = next((name for name in selected if name in VISUAL_DELTAS), None)
    if visual:
        index_name = f'{visual}-leaf-assets.json'
        if os.path.lexists(bundle / index_name):
            raise ValueError(f'El indice de {visual} ya existe')
    indices = list(prior_indices(bundle, manifest))
    with tempfile.TemporaryDirectory(dir=bundle.parent) as temp:
        scratch = Path(temp)
        swf, checksum = open_source(apk, swf, scratch, allow_unknown_hash)
        if checksum != manifest['source_swf_sha256']:
            raise ValueError(f'SHA-256 {checksum} distinto del origen del bundle {manifest["source_swf_sha256"]}')
        selected = modules_for_source(selected, checksum)
        stage = scratch / 'bundle'
        stage.mkdir()
        added = {**manifest, 'modules': {}}
        if visual:
            visual_delta(visual, index_name, swf, ffdec, jjs, scratch, stage, bundle, indices, added)
        export_optional(selected, swf, ffdec, jjs, scratch, stage, added)
        if preset_additions:
            for path in previous_presets.values():
                if read_json(bundle / path) != read_json(stage / path):
                    raise ValueError(f'presets: los datos existentes en {path} no corresponden al SWF')
        merged = {**manifest, 'modules': {**manifest['modules'], **added['modules']}}
        schema_check(merged, 'bundle.schema.json')
        if {'texts', 'gacha', 'units'}.intersection(selected):
            verify_visual_texts(merged, stage, bundle)
        write_json(stage / 'bundle.json', merged)
        moved = []
        try:
            paths = [p for name in selected for p in (preset_additions if name == 'presets' and preset_additions else [name])]
            for name in [*paths, *([index_name] if visual else [])]:
                if os.path.lexists(bundle / name):
                    raise ValueError(f'La salida {name} ya existe')
                publish(stage / name, bundle / name)
                moved.append(name)
            (stage / 'bundle.json').replace(original)
        except BaseException:
            for name in reversed(moved):
                path = bundle / name
                if path.is_dir():
                    shutil.rmtree(path)
                else:
                    path.unlink()
            raise
    return merged


def export_trees(selected, swf, ffdec, jjs, scratch, stage, manifest, tree_dir='trees'):
    checksum, scale = manifest['source_swf_sha256'], manifest['scale']
    ids = {i for name in selected for roots in (ROOTS[name], LEAF_ROOTS.get(name, {})) for i in roots.values()}
    print(f'Leyendo {len(ids)} raices de {", ".join(selected)}...', flush=True)
    _, rows = scan(swf, ffdec, scratch / 'tags', jjs=jjs, root_ids=ids)
    clips = {i: replay(r, rows, checksum, v2=True) for i, r in rows.items() if r['kind'] == 'DefineSprite'}
    (stage / tree_dir).mkdir(parents=True)
    leaves = set()
    for name in selected:
        entry = {'timelines': {}, 'leaf_assets': 'leaf-assets.json'}
        manifest['modules'][name] = entry
        if name in LEAF_ROOTS:
            entry['leaf_roots'] = LEAF_ROOTS[name]
            for root in entry['leaf_roots'].values():
                if 'geometry' not in rows[root]:
                    raise ValueError(f'{name}: {root} no es una hoja rasterizable')
                leaves.add(root)
        for role, root in ROOTS[name].items():
            if root not in clips:
                raise ValueError(f'{name}.{role}: {root} no es DefineSprite')
            closure = reachable_ids([root], clips)
            sprites = sorted(closure & clips.keys())
            for i in sprites:
                if rows[i].get('unknownControls'):
                    raise ValueError(f'Clip {i}: controles no soportados: {rows[i]["unknownControls"]}')
            leaves.update(closure - clips.keys())
            tree = {'schemaVersion': 2, 'rootSymbolId': root, 'swfSha256': checksum,
                    'timelines': [clips[i] for i in sprites]}
            path = 'timelines-v2.json' if name == 'memory_match' else f'{tree_dir}/{root}.json'
            schema_check(tree, 'layer-tree.schema.v2.json')
            write_json(stage / path, tree)
            entry['timelines'][role] = path
            if name == 'memory_match':
                entry['clip_map'] = 'memory-match-map.json'
                write_json(stage / entry['clip_map'], memory_recipe({i: clips[i] for i in sprites}, checksum, path))
    return leaf_index(leaves, rows, checksum, scale)


def rasterize(swf, ffdec, jjs, scratch, stage, assets, batch, scale):
    print(f'Rasterizando {len(batch)} hojas a {scale}x...', flush=True)
    if not batch:
        return
    selection = scratch / 'selection.json'
    write_json(selection, batch)
    render = scratch / 'raster'
    render.mkdir()
    subprocess.run(nashorn(ffdec, jjs) + [str(Path(__file__).with_name('ffdec.js')), '--', str(swf),
                   str(render), '_', 'raster', str(selection), str(scale)], check=True)
    collect_batch(render, stage, batch, assets, scale)


def export_visuals(selected, swf, ffdec, jjs, scratch, stage, manifest):
    index = export_trees(selected, swf, ffdec, jjs, scratch, stage, manifest)
    (stage / 'leaves').mkdir()
    rasterize(swf, ffdec, jjs, scratch, stage, index['assets'], sorted(map(int, index['assets'])), manifest['scale'])
    validate_index(index, map(int, index['assets'].keys() | index['unsupported'].keys()), stage)
    write_json(stage / 'leaf-assets.json', index)


def require_local(path, root):
    if path.resolve(strict=True) != path.absolute() or not path.is_relative_to(root) or not path.is_file():
        raise ValueError(f'Archivo ausente, externo o enlazado: {path.name}')


def verify_visual_texts(manifest, stage, previous=None):
    modules = manifest['modules']
    visuals = [name for name in ('gacha', 'units') if name in modules]
    if not visuals or 'texts' not in modules:
        return

    def document(rel):
        base = previous if previous and not os.path.lexists(stage / rel) else stage
        require_local(base / rel, base)
        return read_json(base / rel)

    texts = document(modules['texts']['index'])
    if texts['source_swf_sha256'] != manifest['source_swf_sha256']:
        raise ValueError('El inventario de textos corresponde a otro SWF')
    tags = {str(row['id']): row['tag'] for row in texts['texts']}
    for rel in {modules[name]['leaf_assets'] for name in visuals}:
        for key, tag in document(rel)['unsupported'].items():
            if tag in ('DefineText', 'DefineText2', 'DefineEditText') and tags.get(key) != tag:
                raise ValueError(f'{rel}: referencia de texto incompatible para {key}')


def prior_indices(bundle, previous):
    for rel in sorted({m['leaf_assets'] for m in previous['modules'].values() if 'leaf_assets' in m}):
        path = bundle / rel
        require_local(path, bundle)
        old = read_json(path)
        schema_check(old, 'leaf-assets.schema.json')
        if old['swfSha256'] != previous['source_swf_sha256'] or old.get('scale', 1) != previous['scale']:
            raise ValueError(f'{rel}: el origen o la escala del indice difieren del bundle')
        yield rel, path, old


def verify_visuals(root):
    """Reread the staged files, not the exporter's in-memory trees or asset lists."""
    from PIL import Image

    manifest = read_json(root / 'bundle.json')
    schema_check(manifest, 'bundle.schema.json')
    indexed = {rel: (path.parent, index, set()) for rel, path, index in prior_indices(root, manifest)}
    for name, entry in manifest['modules'].items():
        if 'leaf_assets' not in entry:
            continue
        _, index, refs = indexed[entry['leaf_assets']]
        for symbol in entry.get('leaf_roots', {}).values():
            if str(symbol) not in index['assets']:
                raise ValueError(f'{name}: hoja directa {symbol} sin PNG')
            refs.add(symbol)
        for role, rel in entry['timelines'].items():
            path = root / rel
            require_local(path, root)
            tree = read_tree_v2(path)
            if tree['swfSha256'] != manifest['source_swf_sha256'] or tree['rootSymbolId'] != ROOTS[name][role]:
                raise ValueError(f'{name}.{role}: raiz u origen incompatible')
            refs.update(timeline_ids(tree))
            if name == 'memory_match':
                clip_map = root / entry['clip_map']
                require_local(clip_map, root)
                expected = memory_recipe({t['symbolId']: t for t in tree['timelines']}, tree['swfSha256'], path.name)
                if clip_map.parent != path.parent or read_json(clip_map) != expected:
                    raise ValueError('memory_match: mapa de cartas incompatible')
    for rel, (folder, index, refs) in indexed.items():
        assets, unsupported = index['assets'], index['unsupported']
        if assets.keys() & unsupported.keys() or refs != set(map(int, assets.keys() | unsupported.keys())):
            raise ValueError(f'{rel}: cobertura de hojas inconsistente')
        for key, item in assets.items():
            path = folder / item['png']
            require_local(path, root)
            with Image.open(path, formats=['PNG']) as image:
                if image.size != png_size(item, manifest['scale']) or image.mode != 'RGBA':
                    raise ValueError(f'{rel}: PNG incompatible para {key}')
                image.load()


def visual_delta(name, index_name, swf, ffdec, jjs, scratch, stage, bundle, indices, added):
    """One root-relative index references old PNGs in place and new PNGs in the staged folder."""
    from PIL import Image

    scale = added['scale']
    expected = export_trees([name], swf, ffdec, jjs, scratch, stage, added, f'{name}/trees')
    entry = added['modules'][name]
    entry['leaf_assets'] = index_name
    reused = {}
    for rel, path, old in indices:
        assets, unsupported = old['assets'], old['unsupported']
        if (assets.keys() & unsupported.keys() or assets.keys() & expected['unsupported'].keys()
                or unsupported.keys() & expected['assets'].keys() or any(
                    unsupported[i] != expected['unsupported'][i] for i in unsupported.keys() & expected['unsupported'].keys())):
            raise ValueError(f'{rel}: tipos de hoja incompatibles')
        for i in assets.keys() & expected['assets'].keys():
            item = assets[i]
            if {**item, 'png': expected['assets'][i]['png']} != expected['assets'][i]:
                raise ValueError(f'{rel}: geometria incompatible para {i}')
            png = path.parent / item['png']
            require_local(png, bundle)
            with Image.open(png, formats=['PNG']) as image:
                if image.size != png_size(item, scale) or image.mode != 'RGBA':
                    raise ValueError(f'PNG incompatible para {i}')
                image.verify()
            reused[i] = png.relative_to(bundle).as_posix()

    delta = sorted(map(int, expected['assets'].keys() - reused.keys()))
    (stage / name / 'leaves').mkdir()
    for i, item in expected['assets'].items():
        item['png'] = reused.get(i) or f'{name}/' + item['png']
    rasterize(swf, ffdec, jjs, scratch, stage, expected['assets'], delta, scale)
    write_json(stage / index_name, expected)
    index = read_json(stage / index_name)
    schema_check(index, 'leaf-assets.schema.json')
    referenced = set(entry.get('leaf_roots', {}).values())
    for role, rel in entry['timelines'].items():
        tree = read_tree_v2(stage / rel)
        if tree['rootSymbolId'] != ROOTS[name][role] or tree['swfSha256'] != index['swfSha256']:
            raise ValueError(f'{name}.{role}: raiz u origen incompatible')
        referenced.update(timeline_ids(tree))
    if referenced != set(map(int, index['assets'].keys() | index['unsupported'].keys())):
        raise ValueError(f'{name}: el indice no coincide con los cierres de los arboles publicados')
    for i, asset in index['assets'].items():
        base = bundle if i in reused else stage
        require_local(base / asset['png'], base)
    print(f'{name}: {len(reused)} PNG reutilizados, {len(delta)} nuevos, {len(expected["unsupported"])} no rasterizados', flush=True)
