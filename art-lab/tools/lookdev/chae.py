"""Surface colour studies based on the 242122 canopy and meadow geometry."""

from pathlib import Path

SOURCE = Path(__file__).resolve().parents[2] / "runtime/chae"
GROUPS = ("rock", "crown", "grass", "air", "light")
REFERENCE = "00000"
SELECTED = "12111"


def install(art: Path, code=SELECTED, *, trials=False):
    """Install on the previous art pass. All trial switches are capture-only."""
    if len(code) != len(GROUPS) or not set(code) <= set("012"):
        raise ValueError(f"Unknown colour treatment {code!r}")
    shared = art / "shared/season"
    levels = dict(zip(GROUPS, code))
    if (shared / "ridge.gdshaderinc").exists():
        raise ValueError("Already installed the colour study")

    def include(group, name):
        filename = name + ".gdshaderinc"
        text = (SOURCE / filename).read_text()
        switch = f"global uniform int wash_{group};" if trials else f"const int wash_{group} = {levels[group]};"
        (shared / filename).write_text(switch + "\n" + text)
        return f'#include "res://art/shared/season/{filename}"\n'

    def inject(path, anchor, text):
        source = path.read_text()
        if source.count(anchor) != 1:
            raise ValueError(f"Review colour binding at {anchor!r} in {path}")
        path.write_text(source.replace(anchor, text + anchor))

    if not (shared / "crown.gdshaderinc").is_file():
        raise ValueError("Install the classic materials before applying colour")
    include("crown", "crown")
    meadow = art / "d/looks/light/meadow.gdshaderinc"
    inject(meadow, "void vertex(){", include("grass", "tuft"))
    inject(meadow, "    pigment*=mix(.79", """    if(wash_grass>0 && part<3.5 && !autumn){
        pigment=tuft_pigment(pigment,part,UV,t,halfpx,pool,wash,stroke,key,tint.r);
    }
""")
    stone = shared / "stone.gdshaderinc"
    inject(stone, "vec3 jun_stone(", include("rock", "ridge"))
    inject(stone, "    vec2 mark;", """    if(wash_rock>0){
        return chae_ridge(source,point_ws,normal_world,key_light,grain,exposure,cold);
    }
""")
    air = shared / "air.gdshaderinc"
    inject(air, "vec3 air_wash(", include("air", "depth"))
    inject(air, "    if(look_air==0)", "    if(wash_air>0)return chae_depth(rgb,point_ws,metres);\n")
    light = include("light", "ground")
    hills = shared / "hills.gdshader"
    if hills.exists():
        inject(hills, "void fragment()", light)
        inject(hills, "    float air=.105", """    if(wash_light>0){
        col=chae_bank(col,p,sun,garden,path,snow,thaw,aspect,.68+.32*COLOR.r);
    }
    if(wash_light>0 && !wall)col=chae_contact(col,uv,1.);
""")
        inject(shared / "grove.gd", "\tvar cliff=land.duplicate()", """\tvar roots_image: Image = load("res://art/%s/contact.res" % index)
\tland.set_shader_parameter("root_mask", ImageTexture.create_from_image(roots_image))
""")

    field = art / "d/looks/light/pigment.gdshader"
    inject(field, "void fragment()", light + (SOURCE / "verge.gdshaderinc").read_text())
    inject(field, "    col *= .69", """    if(wash_light>0 && !autumn){
        col=chae_bank(col,p,key,lawn*(1.-wet),track*(1.-wet),0.,0.,0.,1.);
        if(!wall)col=chae_verge(col,p,lawn,track,edge,wet,stroke+.33*wash);
    }
""")
    # D already has a root wash. Add less shadow and protect the stream.
    inject(field, "    if(muk){", """    if(wash_light>0 && !wall && !autumn){
        col=chae_contact(col,survey,(1.-wet)*(.78-.39*root));
    }
""")
    inject(art / "d/field.gd", "\tclearances=[]", """\t\tif season=="spring" and eco_layer:
\t\t\tvar roots_image: Image = load("res://art/d/contact.res")
\t\t\tshader_land.set_shader_parameter("root_mask", ImageTexture.create_from_image(roots_image))
""")


def masks(project, art, home, names, godot):
    """Sample the final fitted transforms, before installing the new consumers."""
    survey = Path(__file__).resolve().parents[1] / "clearance/survey.gd"
    for name in names:
        destination = art / name / "contact.res"
        if destination.exists():
            raise ValueError(f"{name}: expected a fresh contact bake")
        log = godot(project, home, "--audio-driver", "Dummy", "--fixed-fps", "60",
                    "--disable-render-loop", "--script", survey, "--", name,
                    "--contact", destination)
        rows = [line for line in log.splitlines() if line.startswith(f"CONTACT {name} ")]
        if len(rows) != 1 or not destination.is_file() or not destination.stat().st_size:
            raise ValueError(f"{name}: missing contact data")
        print(rows[0], flush=True)
