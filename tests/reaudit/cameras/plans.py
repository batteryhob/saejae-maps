"""QA plans assembled from the game's input fixtures. Never move a player directly."""
from pathlib import Path
import copy
import json

TARGETS = {
 'a': ['a_f1@0.76','a_f5@0.12','a_f5@0.25','a_w2','a_a1','a_a2','a_a3','a_artisan','a_f15@0.68','a_f16@0.15'],
 'b': ['b_f16@0.9','b_p10','b_f4@0.46','b_f4@0.405','b_f4@0.34','b_f4@0.26','b_f4@0.61','b_p5','b_a2','b_f4@0.70','b_f4@0.85','b_f3@0.66'],
 'c': ['c_f24@0.15','c_f24@0.4','c_f2@0.45','c_a1','c_a3','c_w1','c_w2','c_loot2|0.28','c_midboss','c_stone1|0.28'],
 'd': ['d_f1@0.68','d_f1@0.82','d_s2@0.37','d_s2@0.2','d_f5@0.92','d_a1','d_f2@0.38','d_f2@0.58','d_s1@0.82','d_s1@0.6','d_loot6|0.28','d_w1'],
 'e': ['e_f2@0.12','e_f9@0.9','e_a2','e_a3','e_w1','e_w1_p6|0.18','e_w1_p7|0.18','e_w1_p16|0.18','e_loot1|0.28','e_f3@0.44','e_stone1|0.28','e_prayer','EF'],
 'f': ['f_f11@0.62','f_gotgam2|0.28','f_f11@0.98','f_f11@1','point:-58,12.7,8|0.15','point:-61.45,12.35,8.99|0.08','point:-66.35,19.17,10.40|0.08','f_f1@0.43','f_a2']
}


def hold(ticks, action=None, label=None):
    row = dict(op='hold', ticks=ticks)
    if action:
        row['hold']={action:1.0}
    if label:
        row['view']=label
    return row


def glance(label,ticks,action):
    reverse={'look_left':'look_right','look_right':'look_left','look_up':'look_down','look_down':'look_up'}
    return [hold(18,label=label+'-rest'),hold(ticks,action),hold(16,label=label+'-check'),hold(ticks,reverse[action]),hold(18)]


def split(step, left, right, label=None):
    row = copy.deepcopy(step)
    row.update({'from':left, 'to':right})
    row.pop('view',None)
    if label:
        row['view']=label
    return row


def load(tests, source):
    folder = 'spring/qa-travel/plans' if source[1:2]=='/' else 'plans'
    if source.startswith('item/'):
        source=source[5:]
        folder='spring/qa-sightline'
    original = json.loads((tests/folder/(source+'.json')).read_text())['runs'][0]
    for s in original['steps']:
        s.pop('sample',None)
        s.pop('shot',None)
    return original


def mark(rows, by_step):
    for i, label in by_step.items():
        rows[i]['view']=label
    return rows


def assemble(tests, field):
    """Truncate existing commands at the named review site. Keep movement and entry contracts."""
    plans = {}
    if field == 'a':
        for name, climb in [('high-left',6),('gate-left',9)]:
            p = load(tests,name)
            steps = p['steps'][:climb+1]
            p['portals']=[]
            if name=='high-left':
                mark(steps,{1:'a-fork',2:'a-stream',5:'a-high-base',6:'a-high-rim'})
                steps[2:2]=glance('a-west',29,'look_left')+glance('a-east',27,'look_right')
                steps+=glance('a-high',25,'look_left')
                steps+=[hold(16,'look_down'),hold(16,label='a-high-down')]
            else:
                steps[1:2] = [split(steps[1],0,0.49,'a-fork-control'),split(steps[1],0.49,0.74,'a-arena-approach'),split(steps[1],0.74,1,'a-arena')]
                steps += [hold(18,label='a-low-rest')]
            p['steps']=steps
            plans[name]=p
    elif field == 'b':
        p=load(tests,'stones-loop')
        p['portals']=['a>AB>b']
        seq=p['steps'][:120]
        mark(seq,{111:'b-second-stone',116:'b-inner-entry',117:'b-crossing'})
        seq[119:119]=glance('b-exit',65,'look_left')
        seq[-1:]=[split(seq[-1],0.5056,0.42,'b-bend'),split(seq[-1],0.42,0.2,'b-return'),split(seq[-1],0.2,0,'b-rejoin')]
        p['steps']=seq
        plans['stones-loop']=p
        p=load(tests,'stones-waterfall')
        p['portals']=['a>AB>b']
        seq=p['steps'][:59]
        mark(seq,{49:'b-east-stone',54:'b-east-entry',55:'b-east-crossing',58:'b-east-rejoin'})
        seq[57:58]=[split(seq[57],0.5056,0.61,'b-east-bend'),split(seq[57],0.61,0.84,'b-east-return'),split(seq[57],0.84,1)]
        p['steps']=seq
        plans['stones-waterfall']=p
    elif field == 'c':
        for found in (False,True):
            name='found' if found else 'hidden'
            def tag(key):
                return 'c-'+name+'-'+key
            p=load(tests,'stones-loop')
            route=p['steps'][132:142] if found else p['steps'][132:134]
            trunk = p['steps'][142]
            route += [split(trunk,0.175,0.63,tag('approach')),split(trunk,0.63,0.698,tag('fork')),
                      hold(1,'map'),hold(11,label=tag('atlas')),hold(1,'map'),hold(14,label=tag('closed')),
                      hold(13,'look_left'),hold(12,label=tag('left'))]
            plans[name]=dict(start='map',map='c',entry='BC',portals=[],no_prayer=True,steps=route)
    elif field=='d':
        for name, west in [('main',True),('streams',False)]:
            p=load(tests,'d/'+name)
            s=p['steps'][:13 if west else 12]
            prefix='d-west-' if west else 'd-east-'
            mark(s,{2:prefix+'approach',6:prefix+'pad',8:prefix+'rejoin'})
            f=s[7]
            s[7:8]=[split(f,f.get('from',0),0.42 if west else 0.75,prefix+'north'),split(f,0.42 if west else 0.75,f['to'])]
            f=s[4]
            s[4:5]=[split(f,f['from'],0.81 if west else 0.26,prefix+'south'),split(f,0.81 if west else 0.26,f.get('to',1))]
            s[9:9]=glance(prefix+'north',11 if west else 13,'look_right')
            s[5:5]=glance(prefix+'south',31 if west else 14,'look_left' if west else 'look_right')
            p['steps']=s
            plans[name]=p
    elif field=='e':
        p=load(tests,'e/main')
        s=p['steps'][:19]
        mark(s,{3:'e-fork',6:'e-wall-approach',12:'e-base',14:'e-look-up',18:'e-rim'})
        s += [split(p['steps'][19],0,0.41,'e-shoulder'),dict(op='go',at=[-37.8,163.3,-78],r=0.16,run=False),
              hold(18,label='e-overlook'),hold(43,'look_right'),hold(16,label='e-turn'),hold(15,'look_down'),hold(18,label='e-down')]
        p['steps']=s
        plans['main']=p
        p=load(tests,'item/ginseng')
        p['steps']=mark(p['steps'],{14:'e-ginseng-up',18:'e-ginseng-ledge',20:'e-ginseng-taken'})
        climb=p['steps'][17]
        inserted=next(i for i,s in enumerate(climb['steps']) if s.get('name')=='grip-p16')
        climb['steps'][inserted:inserted]=[
            dict(name='inspect-above',ticks=33,hold={'look_up':1}),
            dict(name='read-next',ticks=18),
            dict(name='inspect-right',ticks=44,hold={'look_right':1}),
            dict(name='read-upper-right',ticks=18),
            dict(name='restore-left',ticks=44,hold={'look_left':1}),
            dict(name='left-rest',ticks=18),
            dict(name='resume',ticks=33,hold={'look_down':1}),
            dict(name='ready',ticks=18)]
        climb['views']=[
            dict(name='hang',tick=21,label='e-hang'),
            dict(name='read',tick=29,label='e-hang-up'),
            dict(name='rest-p6',tick=145,label='e-ledge6'),
            dict(name='rest-p7',tick=145,label='e-ledge7'),
            dict(name='read-next',tick=16,label='e-ledge7-up'),
            dict(name='read-upper-right',tick=16,label='e-ledge7-right')]
        plans['ginseng']=p
        p=load(tests,'e/walk')
        s=p['steps'][:6]
        mark(s,{3:'e-walk-fork',5:'e-walk-upper'})
        s[4:5]=[split(s[4],1,0.83,'e-walk-bend'),split(s[4],0.83,0)]
        p['steps']=s
        plans['walk']=p
    elif field=='f':
        p=load(tests,'f/gully')
        s=p['steps']
        mark(s,{19:'f-court',21:'f-lip',22:'f-landed'})
        f=s[20]
        s[20:21]=[split(f,0,0.64,'f-fruit-approach'),split(f,0.64,0.947,'f-lip-approach'),split(f,0.947,0.988)]
        s[24:24]=[hold(18,'look_right'),hold(16,label='f-lip-ahead'),
                  hold(15,'look_down'),hold(18,label='f-lip-down'),hold(15,'look_up'),hold(18),
                  dict(op='go',at=[-67.45,19.4,10.75],r=0.24,run=False),hold(18,label='f-edge'),
                  hold(15,'look_down'),hold(16,label='f-edge-down'),hold(15,'look_down'),hold(16,label='f-edge-deep')]
        s[22:22]=glance('f-lip-approach',18,'look_right')
        plans['drop']=p
        p=load(tests,'item/f-north-gully')
        s=p['steps']
        mark(s,{24:'f-gully',26:'f-fruit',28:'f-fruit-taken'})
        s += [hold(65,'look_left'),hold(18,label='f-face-return'),split(s[25],0.662,0,'f-retreat'),
              dict(op='go',at=[-180,126.8,-288],r=0.32),hold(20,label='f-return')]
        plans['return']=p
    return plans
