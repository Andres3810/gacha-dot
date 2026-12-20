"""Join literal binding paths to selectable SWF frames, not file ordinals."""

import csv
import re
from collections import defaultdict
from functools import cache

from apk import SPEC


def tsv(name):
    with (SPEC / name).open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f, delimiter='\t'))


def union(rects):
    result = None
    for r in rects:
        if r is not None:
            result = r if result is None else (
                min(result[0], r[0]), min(result[1], r[1]),
                max(result[2], r[2]), max(result[3], r[3]))
    return result


def transform(r, m):
    if r is None:
        return None
    points = [(m['a']*x + m['c']*y + m['tx'], m['b']*x + m['d']*y + m['ty'])
              for x in (r[0], r[2]) for y in (r[1], r[3])]
    xs, ys = zip(*points)
    return min(xs), min(ys), max(xs), max(ys)


def intersection(a, b):
    if a is None or b is None:
        return None
    x, y, u, v = max(a[0], b[0]), max(a[1], b[1]), min(a[2], b[2]), min(a[3], b[3])
    return (x, y, u, v) if x <= u and y <= v else None


class Graph:
    def __init__(self, tree, definitions):
        self.hash = tree['swfSha256']
        self.root = tree['rootSymbolId']
        self.timelines = {t['symbolId']: t for t in tree['timelines']}
        self.defs = definitions
        self.names = defaultdict(lambda: defaultdict(set))
        self.frame_names = {}
        self.witness = {}
        self.edges = defaultdict(dict)
        for i, t in self.timelines.items():
            for f in t['frames']:
                by_name = defaultdict(set)
                for p in f['placements']:
                    d, name, child = p['depth'], p['instanceName'], p['symbolId']
                    self.edges[i].setdefault(child, (f['number'], d))
                    if name is not None:
                        by_name[name].add(child)
                        self.names[i][name].add(child)
                        self.witness.setdefault((i, name, child), (f['number'], d))
                self.frame_names[i, f['number']] = by_name

    def check_expansion(self):
        done, visiting = set(), set()

        def visit(i):
            if i in done:
                return
            visiting.add(i)
            for child, (f, d) in self.edges.get(i, {}).items():
                ctx = f'SWF={self.hash} parent={i} frame={f} depth={d}'
                if child in visiting:
                    raise ValueError(f'{ctx}: cycle to {child}')
                if child not in self.defs or (self.defs[child]['kind'] == 'DefineSprite') != (child in self.timelines):
                    raise ValueError(f'{ctx}: unresolved symbol {child}')
                visit(child)
            visiting.remove(i)
            done.add(i)

        if self.root not in self.timelines:
            raise ValueError(f'SWF={self.hash}: missing root {self.root}')
        visit(self.root)
        if self.timelines.keys() - done:
            raise ValueError(f'SWF={self.hash}: unreachable timeline')

    @cache
    def targets(self, path):
        if not path:
            return frozenset([self.root])
        return frozenset(c for i in self.targets(path[:-1]) for c in self.names[i].get(path[-1], ()))

    def location(self, path, child):
        if not path:
            return 'parent=n/a frame=n/a depth=n/a'
        for i in sorted(self.targets(path[:-1])):
            if (i, path[-1], child) in self.witness:
                f, d = self.witness[i, path[-1], child]
                return f'parent={i} frame={f} depth={d}'
        return 'parent/frame/depth: sin placement'

    @cache
    def has_path(self, i, frame, path):
        if not path:
            return True
        names = self.frame_names.get((i, frame), {}) if frame else self.names[i]
        return any(self.has_path(child, 0, path[1:]) for child in names.get(path[0], ()))

    @cache
    def symbol_rect(self, i):
        if i in self.timelines:
            return union(self.frame_rect(i, f['number']) for f in self.timelines[i]['frames'])
        if 'rect' not in self.defs[i]:
            raise ValueError(f'SWF={self.hash}: no local rectangle for {self.defs[i]["kind"]} ID={i}')
        return tuple(self.defs[i]['rect'])

    @cache
    def frame_rect(self, i, n):
        # Nested selectors stay live. Export an explicit, stable local viewport
        # that includes all their frames; it is not a tight alpha/raster crop.
        masks, visible = [], []
        for p in self.timelines[i]['frames'][n-1]['placements']:
            try:
                r = transform(self.symbol_rect(p['symbolId']), p['matrix'])
            except ValueError as exc:
                raise ValueError(f'parent={i} frame={n} depth={p["depth"]}: {exc}') from exc
            for end, mask in masks:
                if p['depth'] <= end:
                    r = intersection(r, mask)
            if p['clipDepth'] is not None:
                masks.append((p['clipDepth'], r))
            else:
                visible.append(r)
        return union(visible)


LITERAL = {'headlayer': 3, 'headflip': 22, 'hand1x': 22, 'hand2x': 22, 'logopos': 18,
           'highlights': 5, 'headshape': 10, 'emotex': 12, 'fronthairrot': 30}


class Catalog:
    def __init__(self, graph, layers, colors):
        self.g = graph
        self.layers = {tuple(r['instancePath'].split('.')): r for r in layers}
        self.colors = {}
        for r in colors:
            path = tuple(r['layerPath'].split('.'))
            if path in self.colors or r['outlineToggle'] not in ('true', 'false'):
                raise ValueError(f'Invalid/duplicate color binding: {path}')
            self.colors[path] = (r['colorKey'], r['outlineToggle'] == 'true')
        self.masters = {}
        for path, r in self.layers.items():
            if r['maxFromThisClip'] and r['frameKey']:
                self.masters[r['frameKey']] = self.lengths(path)
        self.expected, self.ranges, self.unbounded = {}, [], set()
        for path, r in self.layers.items():
            key = r['frameKey']
            if not key:
                continue
            family = re.sub(r'\d+x$', '1x', key)
            if key == 'special2x':
                family = 'special'
            limits = (LITERAL[key],) if key in LITERAL else self.masters.get(key, self.masters.get(family))
            if not limits:
                self.unbounded.add(key)
                # No documented UI maximum: compare physical domains of all
                # direct targets of this key, never invent a global UI bound.
                limits = {n for p, row in self.layers.items() if row['frameKey'] == key for n in self.lengths(p)}
            if not limits:
                continue
            limit = max(limits)
            for i in sorted(self.g.targets(path)):
                if i not in self.g.timelines:
                    raise ValueError(f'SWF={graph.hash} {graph.location(path, i)}: selector on non-sprite {i}')
                count = len(self.g.timelines[i]['frames'])
                if count != limit:
                    self.ranges.append((key, path, i, count, limit))
                self.expected[key, path, i] = min(count, limit)

    def lengths(self, path):
        return {len(self.g.timelines[i]['frames']) for i in self.g.targets(path) if i in self.g.timelines}

    @cache
    def bindings(self, path):
        return [(p[len(path):], color, outline) for p, (color, outline) in self.colors.items()
                if p[:len(path)] == path]

    def channels(self, path, i, n):
        return [{'path': list(rel), 'colorKey': key, 'outlineToggle': toggle}
                for rel, key, toggle in self.bindings(path) if self.g.has_path(i, n, rel)]

    def build(self):
        assets, rects = [], {}
        for (key, path, i), last in self.expected.items():
            for n in range(1, last + 1):
                r = self.g.frame_rect(i, n)
                rects.setdefault(str(i), {})[str(n)] = list(r) if r is not None else None
                assets.append({'category': key, 'layer': list(path), 'id': n,
                               'sourceSymbol': {'symbolId': i, 'frame': n, 'className': self.g.timelines[i]['className']},
                               'pivot': {'x': -r[0], 'y': -r[1]} if r is not None else None,
                               'tintChannels': self.channels(path, i, n)})
        return ({'schemaVersion': 1, 'swfSha256': self.g.hash, 'assets': assets},
                {'swfSha256': self.g.hash, 'units': 'local pixels at 1:1',
                 'order': ['xmin', 'ymin', 'xmax', 'ymax'], 'rectangles': rects})
