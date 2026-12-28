"""Rebuild D's visual layers from the game handoff. No writes to game files."""

import json
import math
from pathlib import Path
import re
import shutil

import numpy as np
from scipy import ndimage as ndi

TOOLS = Path(__file__).resolve().parent
WATER = "art/shared/hydro/d_water.res"
ROCKS = {"slab", "stream", "shard", "gravel", "bedrock", "talus", "tor"}


def masks(folder, data):
    """Match field.gd's 50 cm pixels. Exclusions round outward over a full low-plant cell."""
    size = 1452, 948
    z, x = np.indices(size, dtype="f") * .5 + .25
    x -= 240
    z -= 432

    def pixel(a, b):
        return int((b+432)*2), int((a+240)*2)

    terrain = np.fromfile(folder / "terrain.bin", "<f4").reshape(data["size"][::-1])

    def height(a, b):
        return ndi.map_coordinates(terrain, [(b+432)/data["cell"], (a+240)/data["cell"]],
                                   order=1, mode="nearest")

    # The geometry remains the map's own. This is the diffuse light term from
    # the D kit, re-evaluated on the new valley walls and riverbed.
    y = height(x, z)
    gz, gx = np.gradient(y, .5)
    sun = np.clip((.734+.386*gx-.559*gz)/np.sqrt(1+gx*gx+gz*gz), 0, 1)
    for r in (2, 4, 8, 14, 24, 40, 65):
        sky = (height(x-.386*r, z+.559*r)-y)/r
        sun *= np.clip((.86-sky)*5, .25, 1.)
    sun = ndi.gaussian_filter(sun, 2)

    track = np.zeros(size, bool)
    for line in data["tracks"]:
        for a, b in line:
            track[pixel(a, b)] = True
    path = ndi.distance_transform_edt(~track) * .5
    samples = np.fromfile(folder / "shore.bin", "<f4").reshape(-1, 5)
    if not len(samples) or not np.isfinite(samples).all() or not (samples[:, 2] < 0).any():
        raise ValueError("Invalid D wet-bank samples")
    sel = samples[:, 1].astype(int), samples[:, 0].astype(int)
    distance = np.full(size, 10., "f")
    flow = np.zeros((*size, 2), "f")
    distance[sel] = samples[:, 2]
    flow[sel] = samples[:, 3:5]
    flow = ndi.gaussian_filter(flow, (1., 1., 0))
    direction = np.arctan2(flow[:, :, 0], flow[:, :, 1]) / (np.pi * 2) + .5

    trees, stones = np.zeros(size, bool), np.zeros(size, bool)
    canopy, roots = np.zeros(size, "f"), np.zeros(size, "f")

    def shade(a, b, r, value, target, stretch=1.):
        i, j = pixel(a, b)
        h = math.ceil(r*3.6)
        area = np.s_[max(0, i-h):i+h+1, max(0, j-h):j+h+1]
        u, v = x[area]-a, z[area]-b
        rr = ((.82*u+.57*v)**2+(.57*u-.82*v)**2*stretch)/(r*r)
        np.maximum(target[area], value*np.clip(1.-rr*.58, 0., 1.)**1.5, out=target[area])

    for rows in data["ledger"].values():
        for k, a, b, s, *_ in rows:
            if k in ROCKS:
                stones[pixel(a, b)] = True
                shade(a, b, s*.55+.20, min(.94, s*.88), roots)
            else:
                trees[pixel(a, b)] = True
                shade(a, b, s*.94, .8, roots)
                shade(a+.98*s, b-1.42*s, (1.65 if k == "birch" else 2.25)*s, .82, canopy, .63)
                shade(a, b, 2.8*s, .29, canopy)
    allowed = np.fromfile(folder / "allowed.bin", "u1").reshape(726, 474)
    low = np.repeat(np.repeat(allowed, 2, axis=0), 2, axis=1)
    # A measured shelf and a handcrafted shelter have their own surface tests.
    low[(x > 26) & (x < 46) & (z > -365) & (z < -340)] = 0
    low[(x > -12) & (x < 16) & (z > -163) & (z < -145)] = 0
    low[distance < .36] = 0
    rng = np.random.default_rng(72881)

    def clusters(n):
        seed = rng.standard_normal((size[0]//n+1, size[1]//n+1))
        return ndi.zoom(seed, (size[0]/seed.shape[0], size[1]/seed.shape[1])).astype("f")

    pressure = .49 + .22*(clusters(17)+.37*clusters(6))
    layers = {"site": (1.-path/4.5, .5-distance/20., sun, direction),
              "habitat": (ndi.distance_transform_edt(~trees)/18., low, pressure,
                          ndi.distance_transform_edt(~stones)/6.4),
              "wash": (.5+.5*flow[:, :, 0], .5+.5*flow[:, :, 1], canopy, roots)}
    for name, channels in layers.items():
        (np.clip(np.dstack(channels), 0, 1)*255+.5).astype("u1").tofile(folder / (name+".bin"))


def install_sites(project, delta, folder, godot, data):
    masks(folder, data)
    godot(project, folder, "--script", TOOLS / "d_maps.gd", "--", folder)
    d = delta / "art/d"
    for name in ("site", "habitat", "wash"):
        rel = Path("art/d/site") / (name+".res")
        shutil.copyfile(project / rel, delta / rel)
    for name, rows in (("ledger", data["ledger"]), ("silhouettes", data["forms"])):
        (d / "site" / (name+".json")).write_text(json.dumps(rows, separators=(",", ":"), allow_nan=False))
        shutil.copyfile(d / "site" / (name+".json"), project / "art/d/site" / (name+".json"))


def finish(project, delta, folder, godot):
    data = json.loads((folder / "sites.json").read_text())
    print("D replant", data["siting"], "moved", data["moved"], "new", data["planted"], flush=True)
    install_sites(project, delta, folder, godot, data)
    if not (project / WATER).is_file():
        raise ValueError("Missing new river geometry")
    shutil.copyfile(project / WATER, delta / WATER)
    d = delta / "art/d"
    # Keep only the naturally weathered mouth, boulders and herbs. Decorative
    # extras from the archived standalone kit are not part of this overlay.
    cave = d / "trail/grotto.gd"
    src = cave.read_text()
    body = src[:src.index("\t# Dry stack")]
    flora = src[src.index("\tvar tables={}"):src.index("func rope(")]
    cave.write_text(body+'\tbake(skirt,"JointedStone",113.)\n'+flora.replace(',"+",n,', ',').rstrip()+"\n")
    craft = d / "trail/craft.gd"
    src = craft.read_text()
    craft.write_text(src[:src.index("const PALM=")] +
                     src[src.index("var _brush:"):src.index("# y, lateral radius")] +
                     src[src.index("func boulder("):src.index("func medallion(")])
    (d / "trail/yard.gdshaderinc").write_text("""
vec3 shelter_ground(vec3 c,vec3 p,float grain,float pull,float fibre,bool winter){
    vec2 uv=abs(p.xz-vec2(38.,-360.58));
    float tooth=grain*.24+pull*.33+fibre*.15;
    float lip=max(uv.x-2.23,uv.y-2.19)+tooth;
    float shade=1.-smoothstep(-.17,.54,lip);
    vec3 stone=mix(vec3(.137,.224,.28),vec3(.234,.326,.398),smoothstep(-.114,.07,tooth));
    return mix(c,stone,shade*(1.-smoothstep(141.,144.,p.y)));
}
""")
    for name in ("pigment", "snow_pigment"):
        surface = d / ("looks/light/" + name + ".gdshader")
        content = surface.read_text().splitlines(keepends=True)
        surface.write_text("".join(line for line in content if "col=training_ground(" not in line))
    # These three meshes visually represent the existing game-owned pine solids.
    pines = d / "d_pine1.tscn"
    slots = iter(data["pines"])
    def pine(_):
        a, b, c, _yaw = next(slots)
        return f"position = Vector3({a}, {b}, {c})"
    updated, count = re.subn(r"position = Vector3\([^)]+\)", pine, pines.read_text())
    if count != len(data["pines"]) or [row[3] for row in data["pines"]] != [0, 30, 0]:
        raise ValueError("Review D fixed pine transforms")
    pines.write_text(updated)
    # Pigment on the ground is now strictly substrate. The surface and falls
    # are supplied by the handoff water renderer, not a second painted river.
    brook = d / "site/brook.gdshaderinc"
    header, sep, _ = brook.read_text().partition("// D's survey has three small adverse grades.")
    if not sep:
        raise ValueError("Review D river underpainting")
    brook.write_text(header + """
vec3 stream_paint(vec3 col, vec3 p, vec3 n, float d, float clean, vec4 data, float tooth, float dry){
    float bank=(data.g-.5)*20.+.132*tooth+.113*dry;
    vec3 stone=mix(vec3(.236,.363,.389),vec3(.61,.575,.44),smoothstep(-.19,.25,tooth+.4*dry));
    vec3 earth=mix(col,stone,(.65+.124*tooth)*smoothstep(-.96,-.24,bank));
    if(bank<1.46 && d<29.){
        vec3 chips=gravel(p.xz*vec2(2.94,4.52),tooth,stone,vec3(.917,.899,.719));
        earth=mix(earth,chips,.59*smoothstep(-1.28,-.48,bank)*(1.-smoothstep(14.,29.,d)));
    }
    return mix(earth,earth*vec3(.62,.85,.98),clean*smoothstep(-.55,-.06,bank));
}
""")
    for rel in ("site/brook.gdshaderinc",
                "trail/grotto.gd", "trail/craft.gd", "trail/yard.gdshaderinc",
                "looks/light/pigment.gdshader", "looks/light/snow_pigment.gdshader", "d_pine1.tscn"):
        shutil.copyfile(d / rel, project / "art/d" / rel)


def bake(project, delta, work, godot):
    folder = work / "d-site"
    folder.mkdir()
    host = project / "art/d/ground.tscn"
    saved = folder / "host.tscn"
    host.rename(saved)
    try:
        log = godot(project, folder, "--fixed-fps", "60", "--disable-render-loop", "--script",
                    TOOLS / "d_site.gd", "--", folder, "--stage=2")
        if "D BANK " not in log:
            raise RuntimeError(log[-1000:])
    finally:
        saved.rename(host)
    finish(project, delta, folder, godot)
