"""Aggregate the D layout, without treating instances as a vegetation survey."""
import csv, sys
from pathlib import Path
from statistics import median
from collections import defaultdict
kit=Path(__file__).resolve().parent.parent
src=Path(sys.argv[1]) if len(sys.argv)>1 else kit/'evidence/field/niches.csv'
dest=Path(sys.argv[2]) if len(sys.argv)>2 else kit/'out/distribution.csv'
rows=defaultdict(list)
with src.open(encoding='utf-8-sig') as f:
 for row in csv.DictReader(f):
  rows[row['group']].append(tuple(float(row[k]) for k in ('bank_signed_m','light_proxy','slope_rise_run')))
dest.parent.mkdir(exist_ok=True,parents=True)
with dest.open('w',newline='') as f:
 w=csv.writer(f)
 w.writerow('form count below_light_0.62 inside_edge from_0_to_3 from_3_to_13 from_13_to_27 from_27_on p50_signed_distance_m p50_light p50_grade'.split())
 for label in sorted(rows):
  group=rows[label]
  dist,light,slope=zip(*group)
  regions=[sum(d<0 for d in dist),sum(0<=d<3 for d in dist),sum(3<=d<13 for d in dist),sum(13<=d<27 for d in dist),sum(d>=27 for d in dist)]
  assert sum(regions)==len(group)
  w.writerow([label,len(group),sum(x<.62 for x in light),*regions,round(median(dist),3),round(median(light),4),round(median(slope),4)])
