"""Reproject the measured F landing onto each captured camera without editing images."""
from pathlib import Path
import argparse
import json
import math
import subprocess
from run import read,dump,require


def project(row,point):
    rel=[a-b for a,b in zip(point,row['origin'])]
    x,y,z=(sum(a*b for a,b in zip(axis,rel)) for axis in row['basis'])
    if z>=-row['near']:
        return None
    scale=360/math.tan(math.radians(row['fov']/2))
    pixel=(round(640-x/z*scale),round(360+y/z*scale))
    return list(pixel) if 0<=pixel[0]<1280 and 0<=pixel[1]<720 else None


def pixel(path,coords):
    if coords:
        expression='%[pixel:p{'+str(coords[0])+','+str(coords[1])+'}]'
        return subprocess.check_output(['identify','-format',expression,str(path)],text=True).strip()


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',required=True,type=Path)
    folder=parser.parse_args().out.resolve()
    section=read(folder/'report.json')['fields']['f']
    checks=read(folder/'verified.json')['fields']['f']
    falls=next(row['falls'] for row in checks['runs'] if row['name']=='drop')
    require(falls,'No landing interval found')
    fall=max(falls,key=lambda x:x['drop_m'])
    fixed={v['label']:v for v in section['fixed']}
    views={}
    for v in section['runs']['drop']['views']:
        name=v['label']
        if not name.startswith(('f-lip','f-edge')):
            continue
        coords=project(v,fall['end'])
        horizontal=math.hypot(v['actor'][0]-fall['start'][0],v['actor'][2]-fall['start'][2])
        fixed_color=None
        if name in fixed:
            ref=fixed[name]
            same=math.dist(v['origin'],ref['origin'])<1e-4 and all(math.dist(a,b)<1e-4 for a,b in zip(v['basis'],ref['basis']))
            if same:
                fixed_color=pixel(folder/'fixed'/(name+'.png'),coords)
        calibration=v['targets']['point:-61.45,12.35,8.99']
        views[name]=dict(distance_to_takeoff=round(horizontal,3),pixel=coords,pitch=v['pitch_deg'],yaw=v['yaw_deg'],
                         live=pixel(folder/(name+'.png'),coords),static=fixed_color,control_ray_clear=calibration['framed_clear'],
                         control_ray_gap_m=math.dist(fall['end'],calibration['point']))
    dump(folder/'impact.json',dict(fall=fall,views=views))


if __name__=='__main__':
    main()
