"""Summarize measurable silhouette areas using the bake and independent depth test."""
import argparse, csv
from collections import defaultdict
from pathlib import Path

def readrows(path):
    with path.open(newline="") as f:return list(csv.DictReader(f))

def main():
    arg=argparse.ArgumentParser()
    arg.add_argument("audit",type=Path)
    folder=arg.parse_args().audit
    records=readrows(folder/"inventory.csv")
    sample=defaultdict(list)
    for row in readrows(folder/"exposure.csv"):
        sample[row["id"]].append(row)
    roofs=defaultdict(list)
    for row in readrows(folder/"parts.csv"):
        roofs[row["id"]].append(float(row["exposed_at_recommended_inset"]))
    with (folder/"footprint.csv").open("w",newline="") as target:
        w=csv.writer(target)
        w.writerow("id count exposed_plan_area_m2_at_w1 footprint_bbox_m2_at_w1 exposed_to_bbox min_crest_by_width max_crest_by_width visible_if_extra_inset_0p03 visible_if_extra_inset_0p05".split())
        for row in records:
            key=row["id"]
            parts=sample[key]
            peaks=roofs[key]
            n=int(row["pieces"])
            if len(parts)!=n or len(peaks)!=n:raise ValueError(key)
            area=sum(float(v['visible_overhead'])/(float(v['pixels_per_width'])**2) for v in parts)
            bbox=float(row["width"])*float(row["depth"])
            fraction=area/bbox
            if not 0<fraction<=1:raise ValueError(key)
            counts=[sum(h>extra for h in peaks) for extra in (.03,.05)]
            w.writerow([key,n,round(area,5),round(bbox,5),round(fraction,5),min(peaks),max(peaks)]+counts)
            print(f"{key}  {n} parts  {fraction:.1%} plan area  {min(peaks):.3f} smallest crest, {counts[0]}/{n} peaks above +3% ground")
if __name__=="__main__":main()
