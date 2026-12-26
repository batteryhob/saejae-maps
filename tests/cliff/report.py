"""Summarize one trace. Each field is listed separately and hard failures are explicit."""
import hashlib
import json
import math
from pathlib import Path
from statistics import median


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return json.loads(path.read_text())


def wall_record(folder, issues):
    command = read(folder / 'command.json')
    wall = command['wall']
    seen = []
    gains = []
    missing = 0
    pulse = None
    wall_ticks = 0
    waiting = 0
    rests = 0
    last_state = ''
    most = 0.0
    lateral = 0
    starting = None
    ending = None
    for s in (folder / 'climb.jsonl').open():
        v = json.loads(s)
        if pulse is not None and pulse + 1 != v['frame']:
            issues.append([wall, 'physics skip', v['tick']])
        pulse = v['frame']
        state = v['snapshot']['state']
        if state == 'ground' and last_state == 'mantle':
            rests += 1
        for e in v['events']:
            if e['signal'] == 'slipped':
                issues.append([wall, 'slipped', v['tick']])
            elif e['signal'] == 'topped' and e['wall'] == wall:
                gains.append(e['gain'])
        if state == 'climb':
            wall_ticks += 1
            if starting is None:
                starting = v['body_pos']
            ending = v['body_pos']
            lateral += int('move_left' in v['hold'] or 'move_right' in v['hold'])
            if last_state == 'climb':
                most = max(most, v['step_m'])
            at_rest = v['step_m'] <= 1e-4
            waiting += int(at_rest)
            if (v['snapshot']['wall'] != wall or v['verified_count'] < (4 if at_rest else 2)):
                missing += 1
            step = command['steps'][v['step']]
            if 'frame_id' in step and v['step_tick'] == step['ticks'] and v['verified_count'] == 4:
                seen.append(step['frame_id'])
        last_state = state
    if missing or not gains or most > 0.15001 or last_state != 'ground' or not wall_ticks:
        issues.append([wall, 'climb trace', missing, gains, most, last_state])
    return dict(id=wall, ticks=wall_ticks, at_rest=waiting, lateral_inputs=lateral,
                topped_m=[round(g, 3) for g in gains], grip_shortfalls=missing,
                max_climb_step_m=round(most, 4), four_grip_labels=seen,
                first_climb=starting, last_climb=ending, mantle_to_ground=rests)


def check_relief(per_wall, profile, errors):
    taper, sides = [], []
    for wall, data in per_wall.items():
        for key, site in data['perches'].items():
            row = profile[key]
            head, middle, base = row['centre_m']
            flank = max(row['sides_m'])
            if row['wall'] != wall or row['kind'] != site['kind']:
                errors.append([key, 'profile ID mismatch'])
            if not (head > middle > base and head > flank):
                errors.append([key, 'inspect taper', row])
            taper.append(head - base)
            sides.append(head - flank)
    if len(profile) != len(taper):
        errors.append(['extra profile', len(profile), len(taper)])
    if not taper:
        return {}
    return dict(count=len(taper), min_centre_drop_m=round(min(taper), 3),
                min_side_drop_m=round(min(sides), 3))


def summarize(out, render):
    out = Path(out)
    errors = []
    work = out / 'play'
    plan = read(work / 'run.json')
    manifest = read(out / 'manifest.json')
    if any(digest(out / k) != v for k, v in manifest.items()):
        errors.append('input snapshot changed')
    goals = [cmd['wall'] for cmd in plan['steps'] if cmd['op'] == 'climb']
    records = [wall_record(folder, errors) for folder in sorted(work.glob('climb-*'))]
    if not goals or goals != [r['id'] for r in records]:
        errors.append('missing climb')
    result = read(work / 'result.json')
    if result['error'] or result['step'] != len(plan['steps']) - 1:
        errors.append('route incomplete')
    wants_boss = any(cmd['op'] == 'gate' and cmd.get('expect') == 'open' for cmd in plan['steps'])
    if wants_boss and result['boss_events'] != 1:
        errors.append('gate not reached')
    shots = {}
    sections = {}
    walls = {}
    for line in (work / 'events.jsonl').open():
        item = json.loads(line)
        kind, data, field = item['event'], item['data'], item['map']
        if kind == 'section':
            sections.setdefault(field, []).append(min(data['sides_m']))
        elif kind == 'wall_geometry':
            walls.setdefault(field, {})[data['id']] = data
            for key, row in data['perches'].items():
                if not row['support'] or not row['clear']:
                    errors.append([field, key, 'perch', row])
        elif kind == 'observation':
            key = data['name']
            if key in shots:
                errors.append([key, 'duplicate shot label'])
            if 'chest' in data:
                m = data['chest']
                if m['outside'] or m['blocked']:
                    errors.append([key, 'camera', m])
            if render:
                f = work / (key + '.png')
                if not f.exists() or f.stat().st_size < 1000:
                    errors.append([key, 'capture missing'])
                else:
                    data['png_sha256'] = digest(f)
            data.update(tick=item['tick'], map=field)
            shots[key] = data
    fields = {}
    profiles = read(out / 'relief.json')
    for mid, per_wall in walls.items():
        a = sections.get(mid, [])
        if not a:
            errors.append([mid, 'no terrain sections'])
            continue
        perches = [r for wall in per_wall.values() for r in wall['perches'].values()]
        slopes = [r['slope_deg'] for r in perches if r['support']]
        limits = [round(min(slopes), 2), round(max(slopes), 2)] if slopes else []
        fields[mid] = dict(section_count=len(a), median_lower_side_m=round(median(a), 2),
                           both20=sum(x >= 20 for x in a), one_side_below5=sum(x < 5 for x in a),
                           wall_heights_m={k: round(v['max_profile_m'], 3) for k, v in per_wall.items()},
                           cone=sum(r['kind'] == 'cone' for r in perches),
                           fan=sum(r['kind'] == 'fan' for r in perches),
                           support_slopes_deg=limits,
                           relief=check_relief(per_wall, profiles[mid], errors),
                           supported=sum(r['support'] for r in perches), clear=sum(r['clear'] for r in perches))
    for rec in records:
        wall = rec['id']
        labels = [k for k in shots if shots[k]['wall'] == wall and k.endswith('_normal')]
        if len(labels) < 2 or wall + '_base_normal' not in labels or wall + '_top' not in shots:
            errors.append([wall, 'need base pair, suspended pair and summit'])
        elif shots[wall + '_top'].get('chest', {}).get('ticks', 0) < rec['ticks']:
            errors.append([wall, 'incomplete chest checks'])
        rec['pairs'] = []
        for label in labels:
            other = label.removesuffix('_normal') + '_up'
            if other not in shots:
                errors.append([label, 'unpaired'])
                continue
            lo, hi = shots[label], shots[other]
            state = 'ground' if label == wall + '_base_normal' else 'climb'
            if lo['state'] != state or hi['state'] != state or hi['wall'] != wall:
                errors.append([label, 'wrong wall or player state'])
            delta = math.dist(lo['player'], hi['player'])
            if delta > .01 or hi['pitch_deg'] - lo['pitch_deg'] < 10:
                errors.append([label, 'different position or little tilt', delta])
            if '_base_' not in label and not {label, other}.issubset(rec['four_grip_labels']):
                errors.append([label, 'needs four grips before and after'])
            revealed = sorted(set(hi['visible']) - set(lo['visible']))
            rec['pairs'].append(dict(name=label.removesuffix('_normal'), delta_m=round(delta, 4), added=revealed))
        if not any(t['added'] for t in rec['pairs'] if not t['name'].endswith('_base')):
            errors.append([wall, 'no new relief samples on upward glance'])
    hashes = {k.removeprefix('project/'): v for k, v in manifest.items()
              if not k.startswith(('project/docs/', 'project/brief.md'))}
    return dict(hashes=hashes, frames_sha256=digest(work / 'frames.jsonl'),
                relief_sha256=digest(out / 'relief.json'),
                ticks=result['ticks'], boss_events=result['boss_events'],
                fields=fields, climbs=records, images=shots, errors=errors)


if __name__ == '__main__':
    import sys
    place = Path(sys.argv[1])
    summary = summarize(place, '--render' in sys.argv)
    (place / 'summary.json').write_text(json.dumps(summary, indent=2, ensure_ascii=False) + '\n')
    print(summary['errors'])
