"""Pad tests using only the public arrivals and the project's existing authored replay commands."""
from copy import deepcopy
import json

FIELDS = 'abcdef'
ENTRIES = dict(zip(FIELDS, ('start', 'AB', 'BC', 'start', 'DE', 'EF')))


def case(key, steps, optional=False, **extras):
    return {'runs':[dict(start='map', map=key, entry=ENTRIES[key], portals=[], no_prayer=True,
                         no_collection=not optional, steps=steps, **extras)]}


def stop(name, **want):
    return dict(op="hold", ticks=20, sample=name, want=dict(state="ground", **want))


def suite(qa):
    def steps(key):
        if '/' in key:
            name = 'spring/qa-travel/plans/' + key
        elif key in ('ginseng','f-north-gully'):
            name = 'spring/qa-sightline/' + key
        else:
            name = 'plans/' + key
        return json.loads((qa/'tests'/(name+'.json')).read_text())['runs'][0]['steps']

    paths = {}
    low, high, stones = [steps(k) for k in ('gate-left','high-left','stones-loop')]
    # Identical comparison ends before AB. The three routes have merged at a_f16.
    a_end = [stop('exit_a', map='a')]
    paths['a-low'] = case('a', low[:14] + a_end)
    a_hi = high[:9]
    a_hi[-1]['to'] = .957
    paths['a-high'] = case('a', a_hi + a_end)
    paths['a-artisan'] = case('a', steps('sight-a') + [
        {'op':'floor','id':'a_f16','from':.099,'to':.957}] + a_end, True)

    paths['a-stone'] = case('a',stones[:76],True)

    # The uncollected paths share b_f8. The stone tests share a verified pickup and stack.
    b_end = [stop('exit_b', map='b')]
    paths['b-valley'] = case('b', low[15:19]+b_end)
    east = deepcopy(low[15:19])
    east[2]['id'] = 'b_f3'
    paths['b-east'] = case('b', east+b_end)
    b_hi = high[11:24]
    b_hi[-1]['to'] = .71
    paths['b-wall'] = case('b', b_hi+b_end)
    held = steps('b-return')[:18]
    paths['b-stone-valley'] = case('b', held, True)
    paths['b-stone-pad'] = case('b', held[:14]+stones[112:122]+held[17:], True)

    # Isolated C starts have neither stones nor a save from previous maps.
    # West lacks the fire lesson and east lacks the climb lesson. Verify the closed gate feedback.
    paths['c-center'] = case('c',steps('summit-left'))
    west = steps('reward-recovery-c')
    west += [dict(op='floor',id='c_f13',**{'from':.108,'to':.895}),dict(op='gate',expect='shut')]
    paths['c-west'] = case('c',west,True)
    with_pin = deepcopy(stones[132:142]+west[1:])
    with_pin[10]['from'] = .175
    with_pin[-3]['want']['pieces'].pop('c_fox1')
    with_pin[-3]['want']['pins'] = ['c_stone1','c_midboss']
    paths['c-west-fox'] = case('c',with_pin,True)
    c_east = deepcopy(stones[132:157])
    for step in c_east:
        want = step.get('want',{})
        if 'stacked' in want:
            want['stacked'] -= 3
    c_east += [dict(op='gate',expect='shut')]
    paths['c-east-fox'] = case('c',c_east,True)
    # No fox in this control. Approaching the NPC reveals them but does not reveal the stone.
    plain=deepcopy(steps('summit-left')[:2]+c_east[11:])
    meet=next(cmd for cmd in plain if cmd.get('id')=='c_midboss')
    meet['want'].update(pins=['c_midboss'],hidden=['c_stone1'])
    paths['c-east'] = case('c',plain,True)

    # Compare both sides of each ford without changing the route north of d_pool.
    for original in ('main','streams','walk'):
        paths['d-'+original] = case('d',steps('d/'+original))
    for south,north in [('main','streams'),('streams','main')]:
        option='north' if south=='main' else 'south'
        paths['d-'+option+'-stream'] = case('d',steps('d/'+south)[:7]+steps('d/'+north)[7:])
    paths['d-loot'] = case('d',steps('d/field-loot')+steps('d/streams')[10:],True)
    for original in ('main','walk'):
        paths['e-'+original] = case('e',steps('e/'+original))
    # Probe the optional summit route after physically taking e_loot1 from p16.
    # Diagonal stick calibration is copied from QA commands on the same wall.
    ginseng = steps('ginseng')
    main = steps('e/main')
    route = deepcopy(main[17])
    route['steps'] = route['steps'][-11:]
    for original, new, aim_ticks in [('p14','p9',420),('p15','p10',326)]:
        for cmd in route['steps']:
            if original in cmd['name']:
                cmd['name'] = cmd['name'].replace(original,new)
                if cmd['name'].startswith("aim"):
                    cmd['ticks'] = aim_ticks
                    cmd['hold'] = {'move_left' if new=='p9' else 'move_right': .92, 'move_forward': .392}
    paths['e-ginseng'] = case('e',ginseng+[route]+main[18:],True)


    for original in ('main','walk'):
        seq = steps('f/'+original)
        here, = [i for i,s in enumerate(seq) if s.get('sample') == 'f_skirt_here']
        use, = [i for i,s in enumerate(seq) if s.get('id') == 'f_skirt' and s['op'] == 'use']
        seq[use]['approach'] = False
        paths['f-'+original] = case('f',seq[:here+1]+seq[use:],True,quest_only=True,
                                   minimum={'open_gate':1})
    # Return from fruit to the same arena, or commit to the one-way drop after the same approach.
    fruit = steps('f-north-gully')
    paths['f-turn'] = case('f',fruit+[
        {'op':'floor','id':'f_f11','from':.662,'to':0},
        dict(op='go',at=[-180,126.8,-288],r=.32),stop('back_p2',pieces={'BOSS':'shut'})], True)
    paths['f-drop'] = case('f',fruit+[
        {'op':'floor','id':'f_f11','from':.662,'to':.988}]+steps('f/gully')[21:],True)
    # A fall need not imply returning all the way to EF. Reascend from the landing via f_f5/f_f6.
    regain = deepcopy(fruit[1:11]+fruit[13:21])
    regain[0]['from'] = .423
    paths['f-regain'] = case('f',fruit+[
        {'op':'floor','id':'f_f11','from':.662,'to':.988}]+steps('f/gully')[21:23]+regain+[
        stop('back_p2',pieces={'BOSS':'shut'})], True)
    return paths
