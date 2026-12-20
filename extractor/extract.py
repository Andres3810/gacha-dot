"""CLI local de estructura SWF y exportacion de hojas."""

import argparse
import os
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from jsonschema import ValidationError

from apk import RAW, digest, extract
from catalog import Catalog, Graph, tsv
from report import report
from timelines import ffdec_home, read_json, read_tree_v2, scan, schema_check, stage_tree, write_json
from verify import verify, verify_v2


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['run', 'verify', 'export-leaves', 'export-bundle', 'extend-bundle'],
                        nargs='?', default='run')
    parser.add_argument('--ffdec', default=ffdec_home())
    parser.add_argument('--jjs', default=os.environ.get('JJS'))
    parser.add_argument('--isolated', action='store_true',
                        help=f'Para run/verify: buscar un solo APK en {RAW} y escribir en su subcarpeta extractor-v2')
    inputs = parser.add_mutually_exclusive_group()
    inputs.add_argument('--swf', type=Path, help='SWF de entrada para exportar')
    inputs.add_argument('--apk', type=Path, help='APK AIR para export-bundle y extend-bundle')
    parser.add_argument('--out', type=Path, help='Directorio de salida de la exportacion')
    parser.add_argument('--bundle', type=Path, help='extend-bundle: destino existente para los modulos nuevos')
    parser.add_argument('--modules', help='export-bundle: core (default), nombres por comas o all; '
                        'extend-bundle: screens, arcade_menu, arcade_play, combat_ui, combat_secret, gacha, units o studio (a la escala publicada), audio, fonts, texts, arcade_messages, gacha_data, units_data, '
                        'combat_data, extra_slots (plantillas de reserva) o presets (slots, catalogo y objetos; permite completar indices ausentes). '
                        'all omite combat_data, gacha_data, units_data, extra_slots y presets para otros origenes')
    parser.add_argument('--allow-unknown-hash', action='store_true', help='Autorizar un SWF no auditado en export-bundle')
    parser.add_argument('--scale', type=float, metavar='FACTOR', help='Escala vectorial (default 1; bundle: 1, 2 o 4)')
    source = parser.add_mutually_exclusive_group()
    source.add_argument('--timelines', type=Path, help='Todas las hojas alcanzables en timelines v2')
    source.add_argument('--from-drawlist', type=Path, help='Solo las hojas de items y geometria de masks')
    source.add_argument('--root-id', type=int, action='extend', nargs='+', metavar='ID',
                        help='CharacterIDs raiz del SWF (lista o flag repetido)')
    parser.add_argument('--frame-map', metavar='ARCHIVO.json', help='Mapa de frames del primer --root-id, junto al indice')
    parser.add_argument('--back-id', type=int, metavar='ID', help='Clip adicional para la entrada opcional back')
    parser.add_argument('--back-frame', type=int, metavar='N', help='Frame de --back-id, desde 1 (default: 1)')
    args = parser.parse_args()
    if args.action == 'export-bundle':
        if not (args.out and (args.swf or args.apk)) or args.isolated or any(x is not None for x in (
                args.bundle, args.timelines, args.from_drawlist, args.root_id, args.frame_map, args.back_id, args.back_frame)):
            parser.error('export-bundle requiere (--apk | --swf) y --out, sin opciones de otros modos')
        if args.scale is not None and args.scale not in (1, 2, 4):
            parser.error('export-bundle: --scale debe ser 1, 2 o 4')
        from bundle import export_bundle
        try:
            export_bundle(apk=args.apk, swf=args.swf, output=args.out, ffdec=args.ffdec, jjs=args.jjs,
                          scale=1 if args.scale is None else int(args.scale), modules='core' if args.modules is None else args.modules,
                          allow_unknown_hash=args.allow_unknown_hash)
        except (OSError, ValueError, subprocess.CalledProcessError, ValidationError, zipfile.BadZipFile) as exc:
            sys.exit(f'ERROR export-bundle: {exc}')
        print(f'Bundle completo: {args.out / "bundle.json"}')
        return
    if args.action == 'extend-bundle':
        if args.scale is not None:
            parser.error('extend-bundle hereda la escala del manifiesto; no admite --scale')
        if not (args.bundle and args.modules and (args.swf or args.apk)) or args.isolated or any(x is not None for x in (
                args.out, args.timelines, args.from_drawlist, args.root_id, args.frame_map, args.back_id,
                args.back_frame)):
            parser.error('extend-bundle requiere (--apk | --swf), --bundle y --modules, sin opciones de otros modos')
        from bundle import extend_bundle
        try:
            extend_bundle(apk=args.apk, swf=args.swf, bundle=args.bundle, ffdec=args.ffdec, jjs=args.jjs,
                          modules=args.modules, allow_unknown_hash=args.allow_unknown_hash)
        except (OSError, ValueError, subprocess.CalledProcessError, ValidationError, zipfile.BadZipFile) as exc:
            sys.exit(f'ERROR extend-bundle: {exc}')
        print(f'Bundle ampliado: {args.bundle / "bundle.json"}')
        return
    if args.apk is not None or args.modules is not None or args.allow_unknown_hash or args.bundle is not None:
        parser.error('--apk, --modules, --bundle y --allow-unknown-hash requieren export-bundle o extend-bundle')
    if args.action == 'export-leaves':
        if not (args.swf and args.out and (args.timelines or args.from_drawlist or args.root_id)) or args.isolated:
            parser.error('export-leaves requiere --swf, --out y (--timelines | --from-drawlist | --root-id), sin --isolated')
        from leaves import export_leaves
        try:
            index = export_leaves(args.swf, args.out, args.ffdec, args.jjs,
                                  timelines=args.timelines, from_drawlist=args.from_drawlist,
                                  root_ids=args.root_id, frame_map=args.frame_map, back_id=args.back_id, back_frame=args.back_frame,
                                  scale=1.0 if args.scale is None else args.scale)
        except (OSError, ValueError, subprocess.CalledProcessError, ValidationError) as exc:
            sys.exit(f'ERROR export-leaves: {exc}')
        print(f'{len(index["assets"])} PNG, {len(index["unsupported"])} no soportados: {args.out / "leaf-assets.json"}')
        if args.frame_map is not None:
            report = read_json(args.out / 'frame-map-report.json')
            n, missing = report['frameCount'], len(report['unresolved'])
            print(f'{n-missing}/{n} frames resueltos: {args.out / args.frame_map}; diagnosticos: {args.out / "frame-map-report.json"}')
        return
    if any(x is not None for x in (args.swf, args.out, args.timelines, args.from_drawlist, args.scale,
                                    args.root_id, args.frame_map, args.back_id, args.back_frame)):
        parser.error('Las opciones de hojas y mapas solo se aplican a export-leaves')
    output = RAW / 'extractor-v2' if args.isolated else RAW
    try:
        run(args, output)
    except (OSError, ValueError, subprocess.CalledProcessError, ValidationError) as exc:
        source = output / 'actor-source.swf'
        sys.exit(f'ERROR (SWF={digest(source) if source.is_file() else "no extraido"}): {exc}')


def run(args, output):
    layers, colors = tsv('layer-bindings.tsv'), tsv('color-bindings.tsv')
    swf = output / 'actor-source.swf'
    if args.action == 'run':
        swf, sha = extract(output)
        print('1. SWF extraido:', sha, flush=True)
        tree, definitions = stage_tree(swf, args.ffdec, args.jjs)
        print('2. Timelines guardadas y esquema validado.', flush=True)
        root = tree['rootSymbolId']
        g = Graph(tree, definitions)
        g.check_expansion()
        cat = Catalog(g, layers, colors)
        manifest, crops = cat.build()
        schema_check(manifest, 'asset-manifest.schema.json')
        write_json(output / 'crop-rects.json', crops)
        write_json(output / 'manifest.json', manifest)
        print('3. Manifiesto guardado y esquema validado.', flush=True)
        del manifest, crops, tree, cat, g
    else:
        with tempfile.TemporaryDirectory(dir=output) as tmp:
            root, definitions = scan(swf, args.ffdec, Path(tmp) / 'tags', jjs=args.jjs)
    manifest = read_json(output / 'manifest.json')
    tree = read_json(output / 'timelines.json')
    cat, results = verify(swf, output / 'swf-hash.txt', root, definitions,
                          tree, manifest, read_json(output / 'crop-rects.json'), layers, colors)
    v2_results = verify_v2(tree, read_tree_v2(output / 'timelines-v2.json'), definitions)
    print('4. ' + '\n   '.join('PASO: ' + r for r in results), flush=True)
    print('\n'.join(v2_results), flush=True)
    text = report(cat, results, manifest)
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        draft = Path(tmp) / 'cross-check.md'
        draft.write_text(text, encoding='utf-8')
        draft.replace(output / 'cross-check.md')
        summary = Path(tmp) / 'verificacion-v2.txt'
        summary.write_text('\n'.join(v2_results) + '\n', encoding='utf-8')
        summary.replace(output / summary.name)
    print('5. Informes guardados en:', output, flush=True)


if __name__ == '__main__':
    main()
