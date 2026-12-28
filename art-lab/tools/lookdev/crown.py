"""Bake the canopy trials into the active study materials, in an art-only copy."""

from pathlib import Path

HELPER = Path(__file__).resolve().parents[2] / "runtime/lookdev/crown.gdshaderinc"
LEAVES = ("d/looks/light/leaves.gdshader", "d/snow/leaves.gdshader")
GROVE = "d/mountain/grove.gdshader"
BIRCH = "d/birch/birch.gdshader"
PAINT = "d/forest/crown.gdshaderinc"
HOSTS = (*LEAVES, GROVE, BIRCH)


def once(text, key, value):
    if text.count(key) != 1:
        raise ValueError(f"Recheck canopy shader near {key!r}")
    return text.replace(key, value)


def canopy(text):
    text = once(text, "bool snow,", "bool snow, vec3 eye,")
    mark = "    vec3 chroma="
    text = once(
        text,
        mark,
        """    if(look_crown>=1){
        float grouped=sc_group(light,codes,soot,sun);
        light=grouped+(species==0?.062:species==1?.04:.0);
    }
"""
        + mark,
    )
    mark = "    // Bare slivers"
    text = once(
        text,
        mark,
        """    if(look_crown>=2 && !snow && species!=2 && species!=4){
        tone=sc_ramp(tone,light,sweep,species==0,species==1,false);
        if(look_crown>=3)tone=sc_glaze(tone,eye,sun,light,codes.b,dist,species==1);
    }
"""
        + mark,
    )
    mark = "        tone=mix(evergreen,rim,snowcap)"
    text = once(
        text,
        mark,
        """        if(look_crown>=2){
            evergreen=sc_ramp(evergreen,light,sweep,true,false,true);
            if(look_crown>=3)rim=mix(rim,sc_glaze(rim,eye,sun,sky,codes.b,dist,true),.67);
        }
"""
        + mark,
    )
    return text


def apply(art: Path, mode: int):
    if mode == 0:
        return
    if mode not in (1, 2, 3):
        raise ValueError("Invalid crown trial")
    patch = {}
    include = f'const int look_crown = {mode};\n#include "res://art/shared/season/crown.gdshaderinc"\n'
    for name in HOSTS:
        text = (art / name).read_text(encoding="utf-8")
        if "look_crown" in text:
            raise ValueError("Apply crown trials to a fresh copy")
        first = PAINT if name in LEAVES else "d/forest/silhouette.gdshaderinc"
        mark = f'#include "res://art/{first}"'
        text = once(text, mark, include + mark)
        mark = "    float phase=TIME"
        pine = "species==0" if name in LEAVES else "false"
        text = once(
            text,
            mark,
            f"""    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,{pine});
"""
            + mark,
        )
        if name in LEAVES:
            text = once(text, ",dusk,solar);", ",normalize(CAMERA_POSITION_WORLD-world_p),dusk,solar);")
        elif name == GROVE:
            mark = "    vec3 paint=mix("
            text = once(
                text,
                mark,
                """    if(look_crown>=1 && !winter)light=sc_group(light,COLOR,wash,sun);
"""
                + mark,
            )
            mark = "    if(twig>blade)"
            text = once(
                text,
                mark,
                """    if(look_crown>=2 && !winter && !autumn){
        paint=sc_ramp(paint,light,sweep,false,false,false);
        if(look_crown>=3)paint=sc_glaze(paint,normalize(CAMERA_POSITION_WORLD-world_p),sun,light,COLOR.b,dist,false);
    }
"""
                + mark,
            )
        else:
            mark = "    vec3 pigment=mix("
            text = once(
                text,
                mark,
                """    if(look_crown>=1)key=sc_group(key,COLOR,fibre,sun);
"""
                + mark,
            )
            mark = "    if(stem>max("
            text = once(
                text,
                mark,
                """    if(look_crown>=2 && !autumn){
        pigment=sc_ramp(pigment,key,fibre,false,false,false);
        if(look_crown>=3)pigment=sc_glaze(pigment,normalize(CAMERA_POSITION_WORLD-p),sun,key,height,d,false);
    }
"""
                + mark,
            )
        patch[art / name] = text
    patch[art / PAINT] = canopy((art / PAINT).read_text(encoding="utf-8"))
    patch[art / "shared/season/crown.gdshaderinc"] = HELPER.read_text(encoding="utf-8")
    for path, text in patch.items():
        path.write_text(text, encoding="utf-8")
