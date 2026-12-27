"""Measure geometry and palette continuity in the captured LOD contact sheets.

Inputs are the untouched Godot RGB frames. Measurements use the whole tree
including its trunk. The two angle samples are equally weighted per variant.
"""
import csv
import json
from pathlib import Path
from statistics import median
import sys

import numpy as np
from PIL import Image

BG = np.array([255,0,255], dtype=np.uint8)
D65 = np.array([.95047,1.,1.08883], dtype=np.float64)
XYZ = np.array([[.4124564,.3575761,.1804375],
                [.2126729,.7151522,.0721750],
                [.0193339,.1191920,.9503041]], dtype=np.float64)


def lab(rgb):
    """IEC sRGB to CIE 1976 Lab, using the D65 white point."""
    s = np.asarray(rgb, dtype=np.float64)/255.
    linear = np.where(s <= .04045, s/12.92, ((s+.055)/1.055)**2.4)
    ratio = (linear @ XYZ.T)/D65
    d = 6./29.
    f = np.where(ratio > d**3, np.cbrt(ratio), ratio/(3*d*d)+4./29.)
    x, y, z = np.moveaxis(f,-1,0)
    return np.stack((116.*y-16.,500.*(x-y),200.*(y-z)),axis=-1)


def inspect(tile):
    visible = np.any(tile != BG,axis=2)
    assert visible.any(), "empty tree panel"
    assert not (visible[[0,-1]].any() or visible[:,[0,-1]].any()), "tree touches an edge"
    colors = lab(tile[visible])
    light = colors[:,0]
    chroma = np.linalg.norm(colors[:,1:], axis=1)
    result = dict(area_px=int(visible.sum()), mean_L=float(light.mean()),mean_C=float(chroma.mean()))
    result.update({
        "strong_px":int((chroma>=30).sum()), "bright_px":int((light>=75).sum()),
        "dark_px":int((light<40).sum())})
    for key in ("strong","bright","dark"):
        result[key+"_pct"] = 100.*result[key+"_px"]/result["area_px"]
    n = visible.shape[0]
    low = visible.reshape(n//4,4,n//4,4).mean(axis=(1,3))
    return visible, low, colors.mean(axis=0), result


def compare(src, dst):
    one, p, left, a = src
    two, q, right, b = dst
    result = {
        "iou": float((one & two).sum())/(one | two).sum(),
        "iou_soft56":np.minimum(p,q).sum()/np.maximum(p,q).sum(),
        "area_delta_pct":100.*(b["area_px"]/a["area_px"]-1.),
        "abs_area_delta_pct":100.*abs(b["area_px"]/a["area_px"]-1.),
        "mean_shift_L":b["mean_L"]-a["mean_L"],
        "mean_shift_C":b["mean_C"]-a["mean_C"],
        "deltaE76_means":float(np.linalg.norm(left-right)),
    }
    for key in ("strong","bright","dark"):
        result[key+"_delta_pp"]=b[key+"_pct"]-a[key+"_pct"]
    return result


def aggregate(rows, groups):
    keys = [k for k in rows[0] if k not in ("profile","angle","variant","lod","pair")]
    buckets = {}
    for r in rows:
        buckets.setdefault(tuple(r[k] for k in groups),[]).append(r)
    result = []
    for key, values in sorted(buckets.items()):
        row = dict(zip(groups,key))
        row["n"]=len(values)
        for k in keys:
            row[k]=median(v[k] for v in values)
        if "iou" in keys:
            row["worst_iou"]=min(v["iou"] for v in values)
            row["max_abs_area_change"]=max(v["abs_area_delta_pct"] for v in values)
        result.append(row)
    return result


def save(path, rows):
    with path.open("w",encoding="utf-8-sig",newline="") as file:
        out=csv.DictWriter(file,list(rows[0]))
        out.writeheader()
        for row in rows:
            out.writerow({k:round(float(v),5) if isinstance(v,(float,np.floating)) else v
                         for k,v in row.items()})


def main(out):
    index = json.loads((out/"frames/frames.json").read_text())
    n = index["slot_px"]
    assert n == 224
    measurements, pairs = [], []
    for shot in index["shots"]:
        with Image.open(out/"frames"/shot["image"]) as image:
            tiles = np.asarray(image)[:,:,:3]
        assert tiles.shape == (3*n,3*n,3)
        profile = shot["family"]+"-"+shot["season"]
        for variant in range(3):
            info = {"profile":profile,"angle":shot["angle"],"variant":variant}
            specimens = []
            for lod in range(3):
                x,y = lod*n,variant*n
                item = inspect(tiles[y:y+n,x:x+n])
                measurements.append(dict(**info,lod=lod,**item[-1]))
                specimens.append(item)
            for a,b in [(0,1),(1,2),(0,2)]:
                pairs.append(dict(**info,pair=f"{a}-{b}",**compare(specimens[a],specimens[b])))
    assert len(measurements)==162 and len(pairs)==162
    for name,rows in [("panels",measurements),("pairs",pairs),
                      ("by_lod",aggregate(measurements,["profile","lod"])),
                      ("by_pair",aggregate(pairs,["profile","pair"])),
                      ("whole_sample",aggregate(pairs,["pair"]))]:
        save(out/(name+".csv"),rows)
    for r in aggregate(pairs,["profile","pair"]):
        print(r["profile"],r["pair"],"iou %.3f soft %.3f area %+.1f%% dE %.1f C %+.1fpp L %+.1fpp"%
              (r["iou"],r["iou_soft56"],r["area_delta_pct"],r["deltaE76_means"],
               r["strong_delta_pp"],r["bright_delta_pp"]))


if __name__=="__main__":
    main(Path(sys.argv[1]))
