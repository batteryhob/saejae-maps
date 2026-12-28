"""Brush and faceted granite trials on a fresh seasonal art/ tree."""

from pathlib import Path
import shutil

BRUSH = Path(__file__).resolve().parents[2] / "runtime/lookdev/stone.gdshaderinc"

# The old wet wash and snow must remain above the new rock colour.
# One phase per loose stone preserves the world scale of the impressions.
HOOKS = {
    "d/looks/light/pigment.gdshader": (
        "    col=yeoul_wet(",
        """    if (look_stone>0) {
        float exposed=(1.-lawn)*(1.-max(wet,track))*(1.-.67*rim);
        col=jun_stone(col,p,n,key,dry,exposed,0.);
    }""",
    ),
    "d/looks/light/snow_pigment.gdshader": (
        "    col=yeoul_wet(",
        """    if (look_stone>0) {
        float exposed=(1.-plateau)*(1.-max(wet,track))*(1.-cap);
        col=jun_stone(col,p,n,key,dry,exposed,1.);
    }""",
    ),
    "shared/season/hills.gdshader": (
        "    col=mix(col,snow_light,snow);",
        """    if (look_stone>0) {
        float exposed=(1.-garden)*(1.-path);
        col=jun_stone(col,p,n,sun,nib,exposed,cold);
    }""",
    ),
    "d/stone/stone.gdshader": (
        "    surface*=mix(vec3(.64,.74,.83),vec3(1.),foot);",
        """    if (look_stone>0) {
        float exposed=winter ? 1.-smoothstep(.290,.501,flatness+.245*wide+.169*vertical+.084*brush)
                             : 1.-.81*moss;
        vec3 site_point=wp*3.86+phase*vec3(7.21,2.053,4.87);
        surface=jun_stone(surface,site_point,n,key,brush,exposed*(1.-.39*roundness),winter?1.:0.);
    }""",
    ),
}


def apply(art: Path, mode: int):
    if mode not in (0, 1, 2, 3):
        raise ValueError(f"Unknown stone treatment {mode}")
    if not mode:
        return
    include = art / "shared/season/stone.gdshaderinc"
    heading = f'const int look_stone = {mode};\n#include "res://art/shared/season/stone.gdshaderinc"\n'
    edits = {}
    for rel, (anchor, fragment) in HOOKS.items():
        path = art / rel
        if not path.exists() and rel == "shared/season/hills.gdshader":
            continue  # D-only painted build
        code = path.read_text(encoding="utf-8")
        if code.count(anchor) != 1 or code.count("void fragment()") != 1 or "look_stone" in code:
            raise ValueError(f"Review rock shading order in {rel}")
        code = code.replace("void fragment()", heading + "void fragment()")
        edits[path] = code.replace(anchor, fragment + "\n" + anchor)
    shutil.copyfile(BRUSH, include)
    for path, code in edits.items():
        path.write_text(code, encoding="utf-8")
