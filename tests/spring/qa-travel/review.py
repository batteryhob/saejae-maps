#!/usr/bin/env python3
"""Check frozen travel QA outputs and print observed, per-process coverage."""
from argparse import ArgumentParser
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys
import play

# Loot a quest-only route may take, same as QUEST in transit.gd. S5 has none.
QUEST = {1:(), 2:('f_skirt',), 3:('g_trace','h_trace','i_trace'), 4:('j_story','l_help'), 5:()}
# Physical buttons from docs/contracts.md §7. Axes do not emit button records.
BUTTONS = dict(attack=2, jump=3, dodge=1, kick=0, run=7, interact=10, map=4, menu=6)
AXES = {'move_left', 'move_right', 'move_forward', 'move_back',
        'look_left', 'look_right', 'look_up', 'look_down'}


def load(path):
    return json.loads(path.read_text())


def lines(path):
    with path.open() as stream:
        for record in stream:
            yield json.loads(record)


def require(value, message):
    if not value:
        raise ValueError(message)


def wall_samples(folder, index, command):
    evidence = folder / f'climb-{index:04d}' / 'climb.jsonl'
    name = command['wall']
    count = 0
    top = []
    slips = []
    minimum = float('inf')
    lowest = 4
    first = None
    last = None
    for row in lines(evidence):
        for event in row['events']:
            if event['signal'] == 'topped':
                require(event['wall']==name,'unexpected crest on another wall')
                top.append(event['gain'])
            if event['signal']=='slipped':
                slips.append(event['reason'])
        player = row['snapshot']
        if player['state']!='climb':
            continue
        require(player['wall']==name,'input attached to wrong wall')
        held = row['verified_count']
        need = 2 if row['step_m']>0.0001 else 4
        require(held>=need, f"{name}, tick {row['tick']}: {held}/{need} contacts")
        lowest = min(lowest,held)
        minimum = min(minimum, player['stamina'])
        count += 1
        if first is None:
            first = player['pos']
        last = player['pos']
    require(count>0, 'no verified climbing on '+name)
    return dict(wall=name,step=index,climb_ticks=count,min_verified_contacts=lowest,
                min_stamina=minimum,first=first,last=last,topped_m=top,slipped=slips)


def arena_space(name, events):
    """Same limits as tests/summer/arenas/report.py: 16 dodges and a round trip through every exit."""
    dodges = [v for k,v in events if k=='evasion']
    exits = [v for k,v in events if k=='exit_roundtrip']
    other = [v['exit'] for k,v in events if k=='exit_not_walked']
    require([v['index'] for v in dodges]==list(range(16)) and exits and len(exits)+len(other)>=2,
            name+': arena space not measured')
    require(all(v['end_state']=='ground' and v['advance']>0 for v in dodges), name+': dodge stalled')
    require(all(v['beyond']>0 for v in exits), name+': exit did not leave the clear radius')
    require(all(v['returned'] and not v['air'] and not v['walls'] for v in dodges+exits),
            name+': left the ground, touched a wall or did not return')
    return dict(id=name,min_advance=round(min(v['advance'] for v in dodges),2),
                exits=[[v['exit'],round(v['beyond'],2)] for v in exits],not_walked=other)


def check_project(project, files):
    """Apply the import allowlist to each actual run, including its project root."""
    # Older standalone runs do not need the checkout's release tools.
    tools = str(play.ROOT.parents[1] / 'vistas15')
    if tools not in sys.path:
        sys.path.insert(0, tools)
    from inventory import check_tree
    roots = {name.partition('/')[0] for name in files} | {'.godot'}
    for path in project.iterdir():
        require(path.name in roots and not path.is_symlink(), 'unexpected project entry: ' + path.name)
    check_tree(project, files)


def check_pad_launch(run, meta, argv, steps):
    """Match the recorded invocation to the frozen controller driver, not just its flag."""
    drivers = {'pad.gd', 'spring.gd', 'tail_sight.gd', 'transit.gd'}
    ops = {step['op'] for step in steps}
    if 'climb' in ops:
        drivers.add('adapter.gd')
    if 'rock_suite' in ops:
        drivers.add('rock_audit.gd')
    for name in drivers:
        digest = hashlib.sha256((play.ROOT / name).read_bytes()).hexdigest()
        require(meta['sha256'].get(name) == digest, 'missing or different driver: ' + name)
    root = run.resolve()
    expected = ['godot', '--fixed-fps', '60', '--path', str(root / 'project')]
    if not meta['render']:
        expected.append('--headless')
    expected += ['--script', str(root / 'pad.gd'), '--',
                 f'--log={root / "000-new"}', f'--stage={meta["stage"]}']
    require(meta['pad'] is True and argv == expected, 'expected controller launch for this run')


def pad_frames(frames, events):
    """pad.gd records each edge before the physics tick that consumes it."""
    pressed = set()
    accepted = False
    changes = iter(events)
    edge = next(changes, None)
    for frame in frames:
        tick, hold = frame['tick'], frame['hold']
        while edge and edge['data']['at_tick'] == tick:
            data = edge['data']
            button, down = data['button'], data['pressed']
            require(edge['tick'] == tick - 1 and type(button) is int and
                    down is (button not in pressed), f'invalid button edge at tick {tick}')
            pressed.symmetric_difference_update({button})
            edge = next(changes, None)
        require(all(type(v) in (int, float) and
                    (v == 1 if k in BUTTONS else k in AXES and 0 < v <= 1)
                    for k, v in hold.items()), f'invalid input at tick {tick}')
        require(pressed == {BUTTONS[k] for k in hold if k in BUTTONS},
                f'button trace differs at tick {tick}')
        if frame['step'] == -1 and 'interact' in hold:
            accepted = True
        yield frame
    require(accepted and not pressed and edge is None, 'incomplete controller trace')


def review(run, *, all_stages=False):
    meta = load(run / 'manifest.json')
    stage = meta['stage']
    fields = play.FIELDS[stage]
    planned = load(run / 'plan.json')['runs']
    results = load(run / 'results.json')
    require(len(planned)==len(results)>0,'incomplete plan')
    if all_stages:
        check_project(run / 'project', {k.removeprefix('project/'): digest
                      for k, digest in meta['sha256'].items() if k.startswith('project/')})
    game = hashlib.sha256()
    for name,digest in sorted(meta['sha256'].items()):
        if not all_stages or not name.startswith('project/'):
            require(hashlib.sha256((run / name).read_bytes()).hexdigest()==digest,'frozen file changed: '+name)
        if name.startswith('project/'):
            game.update((name+' '+digest+'\n').encode())
    observed = []
    for i,phase in enumerate(planned):
        folder = run / f'{i:03d}-{phase["start"]}'
        argv = load(folder / 'argv.json')
        if all_stages:
            check_pad_launch(run, meta, argv, phase['steps'])
        require('--stage='+str(stage) in argv[argv.index('--')+1:],'missing stage argument')
        require(load(folder / 'run.json')==dict(phase,fields=fields,stage=stage,
                    first_map=fields[0],tail=meta['tail']),'frozen phase differs')
        result = load(folder / 'result.json')
        audit = load(folder / 'audit.json')
        require(results[i] == dict(result,engine_exit=0,engine_error=False,audit=audit),'engine result failed')
        require('ERROR:' not in (folder / 'engine.log').read_text(errors='replace'),'engine error')
        require(not result['error'] and result['step']==len(phase['steps'])-1, 'last command missing')
        require(audit['fields']==fields,'stage mismatch')
        starts,ends,arrivals,trips,marks,fox,gate,actions = [],[],[],[],[],[],[],[]
        rock_cases, rock_suites, gate_feedback, quest, space = [], [], [], [], []
        counts = Counter()
        buttons = []
        for event in lines(folder / 'events.jsonl'):
            k,v=event['event'],event['data']
            counts[k]+=1
            if all_stages and k == 'button':
                buttons.append(event)
            if k=='begin':
                starts.append(event['step'])
            if k=='end':
                require(not v['failure'], 'failed step')
                ends.append(event['step'])
            if k=='map_entered':
                arrivals.append([v['map'],v['entry']])
            if k=='crossed':
                trips.append(v)
            if k=='changed' and v[0]!='hinted':
                marks.append(v)
            if k=='fox_audit':
                require(v['unchanged_fog'] and len(set(v['goals']))==2,'fox fog/pins')
                fox.append([v['id'],v['goals'],v['cells']])
            if k=='gate_checked':
                gate.append(v['state'])
            if k=='rock_case':
                rock_cases.append({key:v[key] for key in ('id','target','case','angle_to_rock',
                    'angle_to_dummy_from_rock','stunned','start','end')})
                if 'reset_ticks' in v:
                    rock_cases[-1]['reset_ticks']=v['reset_ticks']
                    rock_cases[-1]['run_m']=v['run_m']
                    by_id = {}
                    for change in v['changes']:
                        by_id.setdefault(change['id'],{})[change['state']]=change['tick']
                    spans = {d:states['idle']-states['stunned'] for d,states in by_id.items()
                             if 'stunned' in states}
                    require(all(abs(span-180)<=1 for span in spans.values()),'wrong stun interval')
                    rock_cases[-1]['stun_ticks']=spans
            if k=='rock_suite':
                require(v['accepted']==5 and len(v['cases'])==8, 'incomplete rock suite')
                sample=rock_cases[-8:]
                require([s['case'] for s in sample]==v['cases'] and
                        all(s['id']==v['id'] and s['target']==v['target'] for s in sample),
                        'missing or mismatched kickrock cases')
                for s in sample:
                    require((s['target'] in s['stunned'])==(s['case'] in ('front','reuse')),
                            'incorrect rock target result')
                    if not s['case'].startswith('outside_'):
                        require(abs(s['reset_ticks']-480)<=1,'incorrect kickrock reset')
                rock_suites.append(v)
                space.append([])
            if k in ('evasion','exit_roundtrip','exit_not_walked'):
                space[-1].append((k,v))
            if k=='gate_feedback':
                require(v['pin_count']==1 and v['boss_after_wait']==v['boss_events'], 'gate feedback mismatch')
                gate_feedback.append({'state':v['state'],'pin_count':v['pin_count'],'hud':v['hud']})
            if k in ('quest_state','quest_pickup'):
                quest.append(v)
            if k=='after_action':
                actions.append([v['id'],v['state'],v['stacked']])
        require(starts==ends==list(range(len(phase['steps']))),'missing command boundaries')
        require(counts['result']==1 and counts['stop']==0, 'interrupted process')
        require(len(arrivals)==len(trips)+1 and trips==result['portals'],'missing portal arrival')
        require(len(fox)==audit['foxes'] and gate.count('open')==audit['open_gate'] and
                gate.count('shut')==audit['closed_gate'],'interaction event count mismatch')
        require(counts['boss_reached']==result['boss_events'],'boss event count mismatch')
        require(len(rock_suites)==sum(s['op']=='rock_suite' for s in phase['steps']),'unverified kickrock suite')
        arenas = [arena_space(v['id'],own) for v,own in zip(rock_suites,space)] if stage>=3 else []
        if stage in (2,4,5):
            require(len(gate)==len(gate_feedback)==sum(s['op']=='gate' for s in phase['steps']),
                    f'missing S{stage} gate checks')
        if stage>=2:
            require(counts['quest_pickup']==sum(s['op']=='use' and s['id'] in QUEST[stage] for s in phase['steps']),
                    'missing quest pickup audit')
        require(counts['saved']==counts['save_check']==len(result['saves']),'save check count mismatch')
        require(counts['resume_check']==int(phase['start']=='resume'),'resume check mismatch')
        if phase.get('quest_only'):
            require(not any(k in ('stones','met','found') or k=='taken' and
                    v not in QUEST[stage] for k,v in marks),'optional interaction on quest-only path')
        ticks=0
        physics=None
        floors=[]
        walls=Counter()
        carry=Counter()
        min_stamina=None
        active=Counter()
        frames = lines(folder / 'frames.jsonl')
        if all_stages:
            frames = pad_frames(frames, buttons)
        for frame in frames:
            ticks+=1
            require(frame['tick']==ticks and (physics is None or frame['physics']==physics+1),
                    'non-consecutive physics samples')
            physics=frame['physics']
            if 'pos' not in frame or frame['paused']:
                continue
            field=frame['map']
            require(field in fields,'frame outside selected stage')
            active[field]+=1
            if frame['on_floor'] and frame['floor'] and (not floors or floors[-1]!=frame['floor']):
                floors.append(frame['floor'])
            if frame['state']=='climb' and frame['wall']:
                walls[frame['wall']]+=1
            if frame['carried']:
                carry[frame['carried']]+=1
            if 'stamina' in frame:
                min_stamina=min(frame['stamina'],min_stamina if min_stamina is not None else float('inf'))
        require(ticks==result['ticks'] and ticks>0, 'truncated frame trace')
        require(set(active)=={m for m,e in arrivals},'missing player frames on an entered map')
        tails={}
        if meta['tail']:
            tails=load(folder / 'tail.json')
            for field,sample in tails.items():
                require(field in active and sample['ticks']>0 and abs(sample['aspect']-16/9)<0.001,
                        'tail camera aspect or sampling failed')
        climbs = [wall_samples(folder, index, c) for index,c in enumerate(phase['steps']) if c['op']=='climb']
        observed.append(dict(mode=phase['start'],commands=len(starts),ticks=ticks,climbs=climbs,
            unpaused_ticks=active,arrivals=arrivals,portals=trips,metres=round(result['distance_m'],2),
            floor_sequence=floors,wall_ticks=walls,min_stamina=min_stamina,held_ticks=carry,
            carry_metres=round(result['carry_m'],2),waist_ticks=audit['waist_ticks'],
            run_carry_ticks=audit['run_carry_ticks'],max_attachment_gap=audit['max_attachment_gap'],
            fox_audit=fox,tail_framed={m:v['framed'] for m,v in tails.items()},actions=actions,marks=marks,
            saves=result['saves'],resume_checks=counts['resume_check'],gate=gate,boss_events=result['boss_events'],
            gate_feedback=gate_feedback,quest=quest,rock_suites=rock_suites,rock_cases=rock_cases,arenas=arenas))
    return dict(run=run.name,stage=stage,engine=meta['godot'],project_sha256=game.hexdigest(),
                plan_sha256=meta['sha256']['plan.json'],pad=meta['pad'],render=meta['render'],partial=meta.get('partial',False),phases=observed)


def check_route(reports):
    """Five fresh title starts. Never join arbitrary single-map checks into a finish."""
    require([r['stage'] for r in reports] == list(play.FIELDS), 'need stages 1–5 in order')
    require(len({r['engine'] for r in reports}) == 1, 'mixed Godot versions')
    for report in reports:
        stage = report['stage']
        require(report['pad'] and not report['partial'] and len(report['phases']) == 1,
                f'S{stage}: expected one full controller run')
        phase = report['phases'][0]
        maps = play.FIELDS[stage]
        require(set(phase['tail_framed']) == set(maps), f'S{stage}: missing map tail observations')
        exits = [(a, (a+b).upper(), b) for a,b in zip(maps, maps[1:])]
        arrivals = [[maps[0], 'start']] + [[b, door] for _,door,b in exits]
        require(phase['mode'] == 'new' and phase['arrivals'] == arrivals and
                phase['portals'] == ['>'.join(edge) for edge in exits], f'S{stage}: broken route')
        require(phase['gate'].count('open') == phase['boss_events'] == 1 and phase['gate'][-1] == 'open',
                f'S{stage}: finish signal missing or repeated')
        needed = {('taken', k) for k in QUEST[stage]}
        if stage == 1:
            needed = {('lesson', 'fire'), ('lesson', 'climb')}
        require(needed.issubset(map(tuple, phase['marks'])), f'S{stage}: missing progress')


def main():
    parser=ArgumentParser(description=__doc__)
    parser.add_argument('runs',type=Path,nargs='+')
    parser.add_argument('--same-source',action='store_true',help='Require all runs to use identical game files.')
    parser.add_argument('--all-stages', type=Path, metavar='INVENTORY',
                        help='Check ordered title-to-gate runs 1–5 against inventory.py output.')
    args=parser.parse_args()
    inventory = load(args.all_stages) if args.all_stages else None
    reports=[]
    for run in args.runs:
        try:
            if args.all_stages:
                manifest = load(run / 'manifest.json')['sha256']
                game = {k.removeprefix('project/'): digest for k,digest in manifest.items()
                        if k.startswith('project/')}
                require(game == inventory, 'game differs from release inventory')
            reports.append(review(run, all_stages=args.all_stages is not None))
        except (KeyError,ValueError,OSError) as exc:
            raise SystemExit(f'{run}: {exc}') from exc
    if args.all_stages:
        try:
            check_route(reports)
        except ValueError as exc:
            raise SystemExit(str(exc)) from exc
    if args.same_source and len({r['project_sha256'] for r in reports})!=1:
        raise SystemExit('Mixed game snapshots.')
    print(json.dumps(reports,indent=2,ensure_ascii=False))


if __name__=='__main__':
    main()
