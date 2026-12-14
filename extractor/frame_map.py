"""Map static sprite frames to dictionary leaves, never to composited images."""


def build_frame_map(root, back, back_frame, clips, rows, checksum):
    def frames(i):
        if i not in clips:
            raise ValueError(f'CharacterID {i}: se esperaba un clip DefineSprite, no {rows[i]["kind"]}')
        return clips[i]['frames']

    def resolve(i, number):
        # Only a single placement through single-frame wrappers has an unambiguous phase.
        seen = set()
        while i not in seen:
            seen.add(i)
            children = frames(i)[number-1]['placements']
            context = {'clipId': i, 'frame': number}
            controls = [c for c in rows[i].get('unknownControls', ()) if c['frame'] <= number]
            if controls:
                return None, dict(context, reason='unsupported-control', controls=controls)
            if not children:
                return None, dict(context, reason='empty')
            if len(children) != 1:
                return None, dict(context, reason='composite', placements=[
                    {'depth': p['depth'], 'symbolId': p['symbolId'], 'tag': rows[p['symbolId']]['kind']}
                    for p in children])
            p, = children
            child = p['symbolId']
            context.update(depth=p['depth'], symbolId=child)
            if p['visible'] is False or p['clipDepth'] is not None:
                return None, dict(context, reason='hidden' if p['visible'] is False else 'mask')
            if child not in clips:
                if 'geometry' in rows[child]:
                    return child, None
                return None, dict(context, reason='unsupported', tag=rows[child]['kind'])
            count = len(frames(child))
            if count != 1:
                return None, dict(context, reason='nested-timeline', frameCount=count)
            i, number = child, 1
        return None, {'clipId': i, 'frame': number, 'reason': 'cycle'}

    mapping = {'swfSha256': checksum, 'faces': {}}
    report = {'swfSha256': checksum, 'clipId': root, 'frameCount': len(frames(root)), 'unresolved': {}}
    for f in frames(root):
        key = str(f['number'])
        leaf, issue = resolve(root, f['number'])
        if issue is None:
            mapping['faces'][key] = leaf
        else:
            report['unresolved'][key] = issue
    if back is not None:
        count = len(frames(back))
        if not 1 <= back_frame <= count:
            raise ValueError(f'Clip {back}: --back-frame {back_frame} fuera de 1..{count}')
        leaf, issue = resolve(back, back_frame)
        report['back'] = {'clipId': back, 'frame': back_frame, 'frameCount': count}
        if issue is None:
            mapping['back'] = leaf
        else:
            report['back']['unresolved'] = issue
    controls = {str(i): row['unknownControls'] for i, row in rows.items() if row.get('unknownControls')}
    if controls:
        report['unsupportedControls'] = controls
    return mapping, report
