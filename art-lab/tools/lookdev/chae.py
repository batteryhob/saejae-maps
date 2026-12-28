"""Surface colour studies based on the 242122 canopy and meadow geometry."""

from pathlib import Path
from tempfile import TemporaryDirectory
import shutil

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

    def replace(path, anchor, text):
        source = path.read_text()
        if source.count(anchor) != 1:
            raise ValueError(f"Review colour binding at {anchor!r} in {path}")
        path.write_text(source.replace(anchor, text))

    def inject(path, anchor, text):
        replace(path, anchor, text + anchor)

    if not (shared / "crown.gdshaderinc").is_file():
        raise ValueError("Install the classic materials before applying colour")
    include("crown", "crown")
    meadow = art / "d/looks/light/meadow.gdshaderinc"
    inject(meadow, "void vertex(){", include("grass", "tuft") + "uniform bool chae_exposure_enabled=true;\n")
    inject(meadow, "    bank_shadow=1.-smoothstep", "    if(!chae_exposure_enabled)exposure=1.;\n")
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
    # A single physical include for all six ground materials. The original
    # D shader already contains the shadow formula. Verify it still matches
    # the shared implementation before replacing that block with a call.
    light = include("light", "ground")
    shutil.copyfile(SOURCE / "verge.gdshaderinc", shared / "verge.gdshaderinc")
    light += '#include "res://art/shared/season/verge.gdshaderinc"\n'
    hills = shared / "hills.gdshader"
    if hills.exists():
        inject(hills, "void fragment()", light + """#define CHAE_GROUND
uniform sampler2D wash_field : filter_linear_mipmap,repeat_disable;
""")
        inject(shared / "grove.gd", "\tvar cliff=land.duplicate()", """\tvar roots_image: Image = load("res://art/%s/contact.res" % index)
\tland.set_shader_parameter("root_mask", ImageTexture.create_from_image(roots_image))
\tvar wash_image: Image = load("res://art/%s/wash.res" % index)
\tsite_wash=ImageTexture.create_from_image(wash_image)
\tland.set_shader_parameter("wash_field",site_wash)
""")

    field = art / "d/looks/light/pigment.gdshader"
    inject(field, "void fragment()", light)
    replace(field, "if(!wall)brush+=.13*(meta.b-.52);",
            "if(!wall && chae_exposure_enabled)brush+=.13*(meta.b-.52);")
    ground = (SOURCE / "ground.gdshaderinc").read_text()
    shadow = ground[ground.index("    float under="):ground.index("    return col;")]
    legacy = "    if(!wall){\n" + "".join("    " + line for line in shadow.splitlines(True)) + "    }\n"
    replace(field, legacy, "    if(!wall && chae_exposure_enabled)col=chae_shadow(col,shadow,root,stroke,tooth);\n")
    inject(field, "    col *= .69", """    if(wash_light>0 && !autumn){
        col=chae_bank(col,p,key,lawn*(1.-wet),track*(1.-wet),0.,0.,0.,1.);
        if(!wall && chae_verge_enabled)col=chae_verge(col,p,lawn,track,edge,wet,stroke+.33*wash,0.);
    }
""")
    # D already has a root wash. Add less shadow and protect the stream.
    inject(field, "    if(muk){", """    if(wash_light>0 && !wall && !autumn && chae_exposure_enabled){
        col=chae_contact(col,survey,(1.-wet)*(.78-.39*root));
    }
""")
    inject(art / "d/field.gd", "\tclearances=[]", """\t\tif season=="spring" and eco_layer:
\t\t\tvar roots_image: Image = load("res://art/d/contact.res")
\t\t\tshader_land.set_shader_parameter("root_mask", ImageTexture.create_from_image(roots_image))
""")


def _capture(project, home, name, destination, godot):
    survey = Path(__file__).resolve().parents[1] / "clearance/survey.gd"
    log = godot(project, home, "--audio-driver", "Dummy", "--fixed-fps", "60",
                "--disable-render-loop", "--script", survey, "--", name,
                "--contact", destination)
    rows = [line for line in log.splitlines() if line.startswith(f"CONTACT {name} ")]
    if len(rows) != 1 or not destination.is_file() or not destination.stat().st_size:
        raise ValueError(f"{name}: missing contact data")
    print(rows[0], flush=True)


def _season(project, folder, home, name, godot, *, contact):
    from . import wash

    # No terrain, placement samples or intermediate pixels in the handoff.
    with TemporaryDirectory(dir=home) as tmp:
        raw = Path(tmp) / "contact.res"
        _capture(project, home, name, raw, godot)
        sampled = raw.with_suffix(".res.samples")
        if not sampled.is_file():
            raise ValueError(f"{name}: missing terrain and fitted wash inputs")
        result = Path(tmp) / "wash.res"
        wash.save(name, sampled, result, project, home, godot)
        if contact:
            shutil.copyfile(raw, folder / "contact.res")
        shutil.copyfile(result, folder / "wash.res")


def masks(project, art, home, names, godot):
    """Sample the final fitted transforms, before installing the new consumers."""
    for name in names:
        folder = art / name
        destination = folder / "contact.res"
        if destination.exists() or (folder / "wash.res").exists():
            raise ValueError(f"{name}: expected a fresh contact bake")
        if name == "d":
            _capture(project, home, name, destination, godot)
        else:
            _season(project, folder, home, name, godot, contact=True)


def washes(project, art, home, names, godot):
    """Rebake just the five wash images on an already fitted copy.

    Requires a playable study with its existing contacts. The image alone
    cannot recover tree height, ground normals or the visible A/F banks, so
    reuse the final fitted project and run the same offline survey once.
    Leaves every contact and D resource unchanged.
    """
    for name in names:
        if name == "d":
            continue
        folder = art / name
        if not (folder / "contact.res").is_file():
            raise ValueError(f"{name}: expected existing contact data")
        _season(project, folder, home, name, godot, contact=False)
