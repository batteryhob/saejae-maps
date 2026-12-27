from pathlib import Path
import collections,json,math,sys
cuts=collections.defaultdict(list)
for row in Path(sys.argv[1]).read_text().splitlines():
 if not row.startswith("FRAME "):continue
 f=json.loads(row[6:])
 cuts[f["cut"]].append(f)
p=lambda row,k="cam":tuple(map(float,row[k][1:-1].split(", ")))
for key,rows in cuts.items():
 xs=rows[0];ys=rows[-1]
 print(f'{key:10s} {len(rows):3d} floor {sum(1 for r in rows if r["floor"]):3d} move {math.dist(p(xs,"player"),p(ys,"player")):.2f} max_cam_jump {max([math.dist(p(a),p(b)) for a,b in zip(rows,rows[1:])]+[0]):.2f} y/p {p(xs,"rot")[1]:.0f}/{p(xs,"rot")[0]:.0f} → {p(ys,"rot")[1]:.0f}/{p(ys,"rot")[0]:.0f} ·{ys["player"]}')
