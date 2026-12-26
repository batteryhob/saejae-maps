"""Additional independent checks for S2's complete pad runs."""
from review import lines, require

OUTWARD = ['d>DE>e','e>EF>f']
INWARD = ['f>EF>e','e>DE>d']
PLANS = ('gate-main','gate-walk','reverse','stack-0','stack-3')


def inspect(path, run, name):
    """Check timed events plus final progress in the recorded game, including after relaunch."""
    require(name in PLANS, 'Unspecified cross-map scenario: '+name)
    stacked = name.startswith('stack-')
    expected_foxes = ['d_fox1','e_fox1','f_fox1'] if name=='stack-3' else []
    expected_stones = dict.fromkeys(('d_stone1','e_stone1','f_stone1','f_stone2'),'plinth') if stacked else {}
    require(len(run['phases']) == 1+int(stacked) and run['pad'] and not run['partial'],
            'Incomplete cross-map process list or inputs')
    evidence = []
    for i,phase in enumerate(run['phases']):
        mode = 'resume' if i else 'map' if name=='reverse' else 'new'
        journal = path / f'{i:03d}-{mode}' / 'events.jsonl'
        checks, events, gates = [], [], []
        for event in lines(journal):
            tag, data, tick = event['event'], event['data'], event['tick']
            if tag=='assert':
                checks.append(data)
            elif tag=='gate_checked':
                gates.append((tick,data['state']))
            elif tag=='quest_pickup':
                events.append((tick,'picked','f_skirt'))
            elif tag=='crossed':
                events.append((tick,'crossed',data))
            elif tag=='after_action':
                events.append((tick,data['id'],data['state']))
        require(checks, 'No recorded progress')
        final = checks[-1]
        marks, facts = final['marks'], final['facts']
        require(sorted(marks['found'])==expected_foxes and not marks['opened'] and not marks['met'],
                'Unexpected fox, lever or NPC progress')
        require(marks['taken']==([] if name=='reverse' else ['f_skirt']), 'Wrong optional or quest loot')
        require({k:v['at'] for k,v in final['stones'].items()}==expected_stones and
                facts['stacked']==len(expected_stones) and not facts['carried'], 'Final stone state differs')
        expected_trips = [] if i else INWARD if name=='reverse' else OUTWARD
        require(phase['mode']==mode and phase['portals']==expected_trips, 'Wrong starting mode or crossing order')
        require(sorted(x[0] for x in phase['fox_audit'])==([] if i else expected_foxes), 'Missing fox audits')
        wanted = ['shut'] if name=='reverse' else (['open'] if i else []) if stacked else ['shut','open']
        require(phase['gate']==wanted and phase['boss_events']==int('open' in wanted), 'Unexpected gate outcome')
        if stacked:
            require(facts['save'] and facts['prayer']=='f_prayer', 'Missing F checkpoint')
            if not i:
                plinths = [x for x in phase['actions'] if x[0].endswith('_plinth')]
                destinations = ['d','f','f','f'] if expected_foxes else ['e','e','f','f']
                require(phase['saves']==['f_prayer'] and
                        [x[0] for x in plinths]==[m+'_plinth' for m in destinations] and
                        [x[2] for x in plinths]==[1,2,3,4], 'Wrong plinth sequence')
                stone, field = ('e_stone1','f') if expected_foxes else ('d_stone1','e')
                require(any(s['facts']['map']==field and s['facts']['carried']==stone for s in checks),
                        'Held stone absent after map transition')
                require(phase['waist_ticks']>=120 and phase['run_carry_ticks']>=120,
                        'Missing climbing or running while carrying')
            else:
                require(phase['resume_checks']==1 and phase['arrivals']==[['f','f_prayer']] and
                        checks[0]['facts']['boss']==0 and 'f_skirt' in checks[0]['marks']['taken'],
                        'Missing quest state immediately after resume')
        else:
            require(not phase['saves'] and not facts['save'], 'Unexpected save on a quest-only path')
            if name=='gate-main':
                require(list(phase['wall_ticks'])==['d_w1','e_w1','f_w1'], 'Not all three main walls used')
            if name=='gate-walk':
                require(not phase['wall_ticks'], 'Unexpected climb on walking route')
            if name.startswith('gate-'):
                pickups = [tick for tick,action,item in events if action=='picked']
                require(len(pickups)==1 and gates[0][0]<pickups[0]<gates[1][0], 'Gate and skirt order differs')
        evidence.append(dict(mode=mode,events=events,gates=gates,final_assertion=final))
    return evidence
