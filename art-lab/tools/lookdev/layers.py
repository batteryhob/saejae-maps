"""Distance glazes, mip coverage and UV-oriented bark marks for an art copy."""

from pathlib import Path
import re
import shutil

SOURCE = Path(__file__).resolve().parents[2] / "runtime/lookdev"
BARK = {
    "d/looks/light/wood.gdshader": "wood",
    "d/snow/wood.gdshader": "wood",
    "d/mountain/weathered.gdshader": "paint",
    "d/birch/birch_bark.gdshader": "bark",
}
SPRAYS = ("d/looks/light/leaves.gdshader", "d/snow/leaves.gdshader")
GROVE = "d/mountain/grove.gdshader"
AIR = (
    *BARK,
    *SPRAYS,
    GROVE,
    "d/birch/birch.gdshader",
    "d/stone/stone.gdshader",
    "d/looks/light/pigment.gdshader",
    "d/looks/light/snow_pigment.gdshader",
    "shared/season/hills.gdshader",
    "d/view/ranges.gdshader",
)


def once(t, mark, code):
    if t.count(mark) != 1:
        raise ValueError(f"Revisit shader binding {mark!r}")
    return t.replace(mark, code)


def add(t, name, mode, helper=False):
    if "look_" + name + " =" in t:
        raise ValueError("Install only on fresh seasonal materials")
    head = f"const int look_{name} = {mode};\n"
    if helper:
        head += f'#include "res://art/shared/season/{name}.gdshaderinc"\n'
    return once(t, "void fragment()", head + "void fragment()")


def edges(t, filename):
    if filename == GROVE:
        # Keep the actual projected tip lengths and rejoin subpixel serrations
        # on the interior of drooping sprays. Winter forks have a separate mask.
        mark = "    float mask=max(blade,twig);"
        return once(
            t,
            mark,
            """    if(look_edge==2 && !winter){
        float tiny=smoothstep(.22,.74,fwidth(t)/spacing);
        float bundle=spacing*(.72-abs(fold))*smoothstep(.029,.36,broad);
        float taper=min(min(t-.089,.75-t),(.79-.21*t-x)*.12);
        blade=mix(blade,max(blade,min(bundle,taper)),tiny*(tassel?.87:.65));
    }
"""
            + mark,
        )
    # The source atlas gets denser when reduced. Mip coverage measurements
    # are in review/lookdev. Estimate the footprint in texture, not world, units.
    mark = "    vec4 leaf=texture(sprays,UV,.04);"
    t = once(
        t,
        mark,
        mark
        + """
    vec2 footprint=fwidth(UV)*vec2(textureSize(sprays,0));
    float mip=clamp(log2(max(1.,max(footprint.x,footprint.y))),0.,5.);
""",
    )
    mark = "        ALPHA_SCISSOR_THRESHOLD=mix(edge,.19,smoothstep(10.,40.,length(VERTEX)));"
    return once(
        t,
        mark,
        mark
        + """
        if(look_edge>0){
            float target=species==0?.29+.022*mip:.44+.01*min(mip,4.);
            float strength=look_edge==1?1.:.48;
            ALPHA_SCISSOR_THRESHOLD=mix(ALPHA_SCISSOR_THRESHOLD,target,strength);
        }""",
    )


def apply(art: Path, air: int, edge: int, bark: int):
    if any(v not in (0, 1, 2) for v in (air, edge, bark)):
        raise ValueError("Invalid atmospheric, silhouette or wood trial")
    for mode, name in ((air, "air"), (bark, "bark")):
        if mode:
            rel = Path(name + ".gdshaderinc")
            shutil.copyfile(SOURCE / rel, art / "shared/season" / rel)
    for filename in AIR:
        path = art / filename
        if not path.exists() and filename == "shared/season/hills.gdshader":
            continue
        t = path.read_text()
        if edge and (filename == GROVE or filename in SPRAYS):
            t = edges(add(t, "edge", edge), filename)
        if bark and filename in BARK:
            t = add(t, "bark", bark, True)
            mark = "    vec3 shade="
            var = BARK[filename]
            if var == "bark":
                pigment = "key,scuff"
            else:
                pigment = "dot(n,sun),grain"
            t = once(
                t,
                mark,
                f"    if(look_bark>0){var}=bark_marks({var},UV,MODEL_MATRIX[3].xyz,{pigment},length(VERTEX));\n"
                + mark,
            )
        if air:
            t = add(t, "air", air, True)
            # Apply in material space, before the lighting pass. No screen read.
            target = "ALBEDO" if filename == "d/view/ranges.gdshader" else "EMISSION"
            pattern = r"\n\}(?=\s*void light\(\))"
            code = f"\n    {target}=air_wash({target},(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));\n}}"
            if target == "ALBEDO":
                pattern = r"\n\}(?=\s*\Z)"
            t, n = re.subn(pattern, code, t)
            if n != 1:
                raise ValueError("Fragment boundary changed in " + filename)
        path.write_text(t)
