"""Offline foliage, wind, water and contact effects for the Saejae walk-through.

python3 mix.py sequence.json out.wav
The JSON is an ordered list of code, duration (seconds), steps (contact
times in seconds from clip start), water (0..1) and ground (snow, grass,
earth or stream). Optional wet=[first,last] overrides the ford interval.
No recordings, speech or score. Scene changes only overlap the surrounding
air, never the character's footfall timing. Reproducible at 48 kHz stereo.
"""
import os
for name in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS", "NUMEXPR_NUM_THREADS"):
    os.environ[name] = "1"

import argparse
from functools import lru_cache
import json
from pathlib import Path
import zlib

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 48000
FADE = int(.085 * SR)
TAU = np.pi * 2


def frames(seconds):
    return int(round(seconds * SR))


def unit(x):
    return x / max(float(np.sqrt(np.mean(x*x))), 1.e-10)


def motion(r, n, period, spread):
    """Slowly moving noise floor without a loop or a periodic LFO."""
    count = max(3, 2 + int(n / SR / period))
    knots = r.uniform(1 - spread, 1 + spread, count)
    return np.interp(np.arange(n), np.linspace(0, n, count), knots)


@lru_cache(maxsize=256)
def bandpass(bottom, top):
    return signal.butter(2, (bottom, top), fs=SR, btype="bandpass", output="sos")


def band(r, n, bottom, top):
    return unit(signal.sosfilt(bandpass(bottom, top), r.standard_normal(n)))


def pulse(n, attack, decay):
    t = np.arange(n) / SR
    z = (1 - np.exp(-t/attack)) * np.exp(-t/decay)
    z[-min(n, 100):] *= np.linspace(1., 0., min(n,100))
    return z/max(1e-8, float(z.max()))


def scatter(r, n, density, tau):
    """Irregular grains of snow, leaves, or water exciting a resonator."""
    npts = max(1, int(n / SR * density))
    impulses = np.zeros(n)
    impulses[r.integers(0, n, npts)] = r.uniform(.25, 1., npts)**2
    x = signal.lfilter([1.], [1., -np.exp(-1/(tau*SR))], impulses)
    x = unit(x)
    return .22 + 1.35*x/(1.35 + x)


def spot(bus, when, source, pan):
    """Finite time-of-arrival difference and cosine-like ear gains."""
    n = len(bus)
    for channel, side in ((0,-1), (1,1)):
        origin = frames(when + .00059 * max(0., -side*pan))
        first = max(0, -origin)
        last = min(len(source), n-origin)
        if first < last:
            bus[origin+first:origin+last, channel] += source[first:last] * np.sqrt(1.+.87*side*pan)


def layer(r, bus, low, high, width, contour, gain, pan=0.):
    """A diffuse field with a common core and two decorrelated flanks."""
    n=len(bus)
    common = band(r, n, low, high) * np.sqrt(1.-width)
    for c, side in ((0,-1), (1,1)):
        x = common + np.sqrt(width) * band(r, n, low, high)
        bus[:,c] += x * contour * gain * np.sqrt(1.+side*pan)


def woods(r, bus, season):
    # Lower boughs, needles, then the upper canopy. The loudest gust in a
    # stand is heard through the upper needles later than at the path edge.
    n=len(bus)
    air, foliage = {"a":(1.02,.58), "b":(.71,.34), "c":(.85,.65),
                    "d":(.81,.83), "e":(.89,1.08), "f":(1.,1.16)}[season]
    wind=motion(r,n,1.95,.36)*motion(r,n,.40,.09)
    breeze=motion(r,n,1.1,.42)*motion(r,n,.19,.16)
    layer(r,bus,54,211,.23,wind,.105*air)
    layer(r,bus,155,515,.48,wind**1.25,.069*air)
    layer(r,bus,375,1010,.54,breeze,.038*air)
    layer(r,bus,840,2550,.76,wind*breeze,.016*air)
    layer(r,bus,1450,4810,.82,breeze*motion(r,n,.10,.26),.018*foliage)
    layer(r,bus,3400,9700,.88,wind**1.4*motion(r,n,.07,.29),.010*foliage)
    # One or two isolated, localized rustles among the still trees.
    for _ in range(r.poisson(.56*n/SR)):
        size=frames(r.uniform(.27,.96))
        hush=band(r,size,680,2850)+.62*band(r,size,2100,7000)
        edge=scatter(r,size,117,.017)*motion(r,size,.041,.65)
        hush*=edge*pulse(size,.09,.18)*r.uniform(.021,.060)*foliage
        spot(bus,r.uniform(0,n/SR),hush,r.uniform(-.88,.88))
    # Branch tips snapping or tapping together.
    for _ in range(r.poisson(.35*n/SR)):
        onset=r.uniform(0,n/SR)
        pos=r.uniform(-.94,.94)
        for dt in (0.,r.uniform(.018,.086),r.uniform(.09,.19)):
            size=frames(.062)
            tip=band(r,size,460,1620)+.72*band(r,size,1600,5610)
            tip*=pulse(size,.0008,.011)*r.uniform(.015,.056)
            spot(bus,onset+dt,tip,pos)


def bird_call(r, bus, start, pan, gain):
    """Short, rough forest contact calls with continuously varying pitch."""
    throat=r.uniform(1740.,3030.)
    for _ in range(int(r.integers(1,4))):
        length=r.uniform(.066,.17)
        size=frames(length)
        t=np.arange(size)/SR
        phase=t/length
        # Breath pressure rises and falls. No stationary tones.
        track=np.interp(phase,[0,.15,.46,.60,1.],
                 [r.uniform(.74,.97),r.uniform(1.,1.28),r.uniform(.95,1.16),
                  r.uniform(.83,1.06),r.uniform(.64,.95)])*throat
        track*=motion(r,size,.007,.024)
        track+=r.uniform(55.,152.)*np.sin(TAU*(r.uniform(23,51)*t+15.*t*t))
        angle=np.cumsum(track)*(TAU/SR)
        amp=np.sin(np.pi*phase)**1.4*motion(r,size,.019,.54)
        grain=band(r,size,1800,5500)
        cry=.80*np.sin(angle)+.14*np.sin(angle*2.013)+.16*grain
        spot(bus,start,cry*amp*gain,pan)
        start+=length+r.uniform(.046,.145)
        throat*=r.uniform(.93,1.06)
        gain*=r.uniform(.7,1.12)


def birds(r,bus,season):
    # The frozen timber at midnight is deliberately quiet. Dawn calls
    # are sparse and placed either side of, not on, the trail centre.
    amount={"a":.19,"b":0.,"c":.52,"d":1.5,"e":1.73,"f":.86}[season]*len(bus)/SR/5.5
    k=int(amount+r.random())
    for i in range(k):
        start=(i+r.uniform(.12,.86))*(len(bus)/SR)/k
        pan=r.choice([-1.,1.])*r.uniform(.21,.83)
        bird_call(r,bus,start,pan,r.uniform(.026,.068))


def water(r,bus,level,side):
    if level<=0:return
    n=len(bus)
    change=motion(r,n,.84,.16)*motion(r,n,.13,.09)
    rolling=motion(r,n,.25,.31)
    # A distant waterfall carries energy in the lower bands. A nearby
    # shallows has a more point-like source and sharper interruptions.
    fall=np.clip((level-.62)/.36,0.,1.)
    layer(r,bus,68,263,.35,change,.125*level*fall,side*.4)
    layer(r,bus,162,634,.45,change,.168*level,side*.7)
    layer(r,bus,482,1370,.57,rolling,.111*level,side)
    layer(r,bus,1040,2680,.6,change,.072*level,side)
    layer(r,bus,1670,5770,.73,change*rolling,.044*level,side*.7)
    layer(r,bus,3950,9930,.8,change,.022*level,side*.6)
    for ear in (-.6,.6):
        g=band(r,n,700,2520)+.71*band(r,n,2260,7550)
        g*=scatter(r,n,130.,.007)*motion(r,n,.16,.51)
        spot(bus,0.,g*.036*level,ear)
    # Microbubbles scatter up through the spray. Very short, inharmonic,
    # highly damped resonances, with turbulent noise on each impact.
    for _ in range(r.poisson(52.*level*n/SR)):
        size=frames(r.uniform(.008,.028))
        t=np.arange(size)/SR
        f=r.uniform(520.,2150.)
        x=np.sin(TAU*f*(t+3.1*t*t))+.38*r.standard_normal(size)
        x*=pulse(size,.00035,r.uniform(.0018,.0048))*r.uniform(.012,.082)*level
        spot(bus,r.uniform(0,n/SR),x,r.uniform(-.62,.62)+.48*side)


# (body, sole, grains, scuff, bass floor, sole band low, high, upper edge)
SOIL={
    "earth":(.37,.200,.153,.081, 69,200, 820,4200),
    "snow": (.28,.158,.185,.126, 62,320,1190,6510),
    "grass":(.32,.147,.110,.117, 65,225, 840,5680),
    "stream":(.22,.172,.181,.137, 84,305,1260,7680),
}


def foot(r,bus,at,ground,force,side):
    # A pressure wave below the heel, a sole touching, then the noisy
    # texture moving as the weight rolls onto the ball of the foot.
    thud,sole,grains,drag,lo,m1,m2,hi=SOIL[ground]
    size=frames(.24)
    heel=band(r,size,lo,r.choice([149,173,212,223]))
    heel*=pulse(size,.0081,r.uniform(.025,.051))
    hit=band(r,size,m1,m2)*pulse(size,r.uniform(.003,.010),r.uniform(.019,.034))
    base=(thud*heel + sole*hit)*force*(.40 if side>0 else .74)
    spot(bus,at-.002,base,side*.30)
    granular=band(r,size,870 if ground!="snow" else 1400,hi)
    granular*=scatter(r,size,340. if ground=="snow" else 195.,.0038)
    granular*=pulse(size,.0086,r.uniform(.043,.079))
    slip=band(r,size,470,1870)+.79*band(r,size,1560,hi)
    slip*=pulse(size,.023,r.uniform(.047,.075))*scatter(r,size,253,.0046)
    if ground=="stream":
        slap=band(r,size,550,4280)*pulse(size,.004,.046)
        slap*=scatter(r,size,850,.0019)
        spot(bus,at+.013,slap*.205*force,side*.44)
        droplets=band(r,size,2180,8540)*scatter(r,size,320,.0019)
        spot(bus,at+.076,droplets*pulse(size,.007,.044)*.147*force,side*.58)
    if ground=="grass":
        slip+=.84*band(r,size,2910,7310)*pulse(size,.033,.061)*scatter(r,size,184,.003)
    spot(bus,at+r.uniform(-.004,.009),granular*grains*force,side*.39)
    spot(bus,at+r.uniform(.018,.055),slip*r.uniform(.69,1.28)*drag*force,side*.35)


def walker(r,bus,row):
    steps=np.asarray(row.get('steps',[]),float)
    if not len(steps):return
    if not np.all(np.isfinite(steps)) or np.any(np.diff(steps)<0):
        raise ValueError(f"{row['code']}: contacts must be finite and in ascending order")
    duration=float(row['duration'])
    ground=row['ground']
    wet=row.get('wet',[duration*.30,duration*.70] if ground=='stream' else [-2.,-1.])
    if not wet:wet=[-2.,-1.]
    for i,at in enumerate(steps):
        if not -.1<=at<=duration+.10:raise ValueError(f"contact outside the clip: {at}")
        kind='stream' if wet[0]<=at<=wet[1] else ('earth' if ground=='stream' else ground)
        side=1 if i%2 else -1
        interval=steps[i]-steps[i-1] if i else (steps[1]-steps[0] if len(steps)>1 else .27)
        force=np.clip(np.sqrt(interval/.26),.59,1.18)*r.uniform(.72,1.16)
        force*=.78 if side<0 else .49
        foot(r,bus,at,kind,force,side)
        if i%2==0:
            # Movement of clothing before a longer stride.
            n=frames(.23)
            cloth=band(r,n,590,2810)+.58*band(r,n,2250,6530)
            cloth*=pulse(n,.038,.06)*motion(r,n,.021,.34)
            spot(bus,at-.107,cloth*.035*force,r.uniform(-.34,.34))


def reflections(r,dry,season):
    """A few distant faces of rock and a fast, air-softened diffuse tail."""
    n=frames(.485)
    t=np.arange(n)/SR
    wide=season in 'cd'
    ir=r.standard_normal((n,2))*np.exp(-t[:,None]/(.098 if wide else .069))
    ir[:frames(.032)]=0.
    ir=signal.sosfilt(bandpass(118,3660),ir,axis=0)
    ir*=.094/np.sqrt((ir*ir).sum(axis=0))
    for j in range(7):
        delay=r.uniform(.019,.079)
        for c in range(2):
            ir[frames(delay+r.uniform(-.0010,.0010)),c]+=r.uniform(.011,.043)*r.choice([-1.,1.])
    return signal.oaconvolve(dry,ir,axes=0)[:len(dry)]


def synth(row,n,clip_number):
    code=str(row["code"]).lower()
    season=code[0]
    r=np.random.default_rng(zlib.crc32(f"{code}.{clip_number}".encode())^0x51af45)
    level=float(row.get("water",0.))
    if not 0.<=level<=1.:raise ValueError('water must be in [0,1]')
    room=np.zeros((n+FADE*2,2))
    dry=np.zeros_like(room)
    woods(r,room,season)
    water(r,room,level,{'d1':-.12,'d2':.05,'f1':.26,'a1':-.19}.get(code,.14))
    birds(r,room,season)
    walker(r,dry[FADE:],row)
    # Keep only natural decay through a cut. Wind and water crossfade.
    out=room+dry+reflections(r,dry+room*.76,season)
    taper=np.sin(np.linspace(0.,np.pi*.5,2*FADE))[:,None]
    out[:2*FADE]*=taper
    out[-2*FADE:]*=taper[::-1]
    return out


def render(rows,target):
    if not rows:raise ValueError("empty sequence")
    bounds=np.rint(np.cumsum([0.]+[float(v["duration"]) for v in rows])*SR).astype(int)
    if np.min(np.diff(bounds))<2*FADE:raise ValueError('duration too short')
    out=np.zeros((int(bounds[-1])+2*FADE,2))
    for j,row in enumerate(rows):
        start,end=bounds[j:j+2]
        clip=synth(row,end-start,j)
        out[start:end+2*FADE]+=clip
        print(row["code"],'contacts',len(row.get("steps",[])),'level',round(float(np.std(clip)),3),flush=True)
    out=out[FADE:-FADE]
    out=signal.sosfilt(signal.butter(2,47.,btype="highpass",fs=SR,output='sos'),out,axis=0)
    # Conservative headroom for stereo AAC and the extra gain on small phones.
    out*=.073/max(np.sqrt(np.mean(out*out)),1e-6)
    peaks=np.abs(out)>.56
    out[peaks]=np.sign(out[peaks])*(.56+.21*np.tanh((np.abs(out[peaks])-.56)/.21))
    k=min(frames(.11),len(out)//3)
    out[:k]*=np.linspace(0.,1.,k)[:,None]
    out[-k:]*=np.linspace(1.,0.,k)[:,None]
    if not np.all(np.isfinite(out)):raise ValueError('non-finite sample')
    print('stereo 48 kHz',len(out),'samples',len(out)/SR,'seconds, peak',round(float(np.max(np.abs(out))),4))
    wavfile.write(target,SR,np.rint(out*32767.).astype('<i2'))


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('sequence',type=Path)
    cli.add_argument('output',type=Path)
    args=cli.parse_args()
    render(json.loads(args.sequence.read_text(encoding="utf-8")),args.output)
