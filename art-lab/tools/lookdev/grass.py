"""Install a cumulative meadow study in an already relocated art/ copy."""

from pathlib import Path

SOURCE = Path(__file__).resolve().parents[2] / "runtime/lookdev/grass.gdshaderinc"
HOSTS = ("d/snow/herbs.gdshader", "d/looks/light/herbs.gdshader")
MEADOW = "d/looks/light/meadow.gdshaderinc"


def _before(source, marker, payload):
    if source.count(marker) != 1:
        raise ValueError(f"Recheck meadow binding {marker!r}")
    return source.replace(marker, payload + marker)


def apply(art: Path, mode: int):
    if mode not in (0, 1, 2, 3, 4):
        raise ValueError(f"Unknown grass study {mode!r}")
    if not mode:
        return
    # Both climate wrappers read the same include. A shader reload only has
    # to replace this constant, and a production build needs no toggle uniform.
    files = {}
    for rel in HOSTS:
        path = art / rel
        text = path.read_text(encoding="utf-8")
        if "look_grass" in text:
            raise ValueError("Install grass on a fresh art copy")
        files[path] = _before(
            text, f'#include "res://art/{MEADOW}"', f"const int look_grass = {mode};\n"
        )
    path = art / MEADOW
    text = path.read_text(encoding="utf-8")
    text = _before(text, "void vertex(){", SOURCE.read_text(encoding="utf-8") + "\n")
    text = _before(
        text,
        "    float part=floor(UV.y);\n    float stiff=",
        """\
    if(look_grass>=3){
        // A slow front moves a clump together. Local flutter only peaks
        // near the tips. Both coefficients stay in the old [-1,1] range.
        float front=sin(.48*phase+TIME*.96+.52*tint_seed.x);
        broad=mix(broad,front,.57);
        fine*=mix(.21,.91,smoothstep(.08,.51,h))*(.8+.2*front);
    }
""",
    )
    text = _before(
        text,
        "    // Slope exposure",
        """\
    float pool=.52*tint_seed.x+.15*tint_seed.y+.37*wash+.17*stroke-.46*bank_shadow;
    if(look_grass>=1 && part<3.5)grass_wash(part,pool,a,b,c);
""",
    )
    text = _before(
        text,
        "    pigment*=mix(.79",
        """\
    if(look_grass>=2 && part<3.5){
        pigment=grass_tip(pigment,bone,UV,t,tooth,halfpx,key,pool);
    }
    // These are opaque ribbons. Reduce subpixel pigment contrast on
    // foreshortened blades without widening or fading their silhouette.
    if(look_grass>=3 && part<3.5){
        float thin=smoothstep(.18,.42,halfpx);
        vec3 soft=mix(mix(a,b,smoothstep(.12,.52,level)),c,smoothstep(.52,.94,level));
        pigment=mix(pigment,soft,.55*thin);
    }
    // Below a few pixels per ribbon, carry the local clump's hue and value.
    // Keep broad blades and the silhouette at full resolution.
    if(look_grass>=4 && part<.5){
        float fine_leaf=smoothstep(.058,.34,halfpx);
        vec3 body=mix(b,c,.16);
        pigment=mix(pigment,body,.61*fine_leaf);
    }
""",
    )
    files[path] = text
    for target, content in files.items():
        target.write_text(content, encoding="utf-8")
