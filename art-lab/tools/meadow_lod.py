"""Share near-only root fading with the kit's separate reed wind shader."""

import shutil
from pathlib import Path


def install(art: Path):
    source = Path(__file__).resolve().parents[1] / "runtime/near_fade.gdshaderinc"
    reed = art / "d/reed/reed.gdshader"
    text = reed.read_text(encoding="utf-8")
    clear = '#include "res://art/d/view/clear.gdshaderinc"\n'
    vertex = "void vertex() {"
    end = "\n}\nvec3 lay("
    if any(text.count(mark) != 1 for mark in (clear, vertex, end)):
        raise ValueError("Recheck reed vertex shader before installing distance fade")
    # near_fade includes clear for both vertex and fragment stages.
    shared = '#include "res://art/shared/season/near_fade.gdshaderinc"\n'
    fold = "\n    VERTEX*=near_scale(MODEL_MATRIX[3].xz,INSTANCE_CUSTOM.rg);"
    text = text.replace(clear, "").replace(vertex, shared + vertex).replace(end, fold + end)
    shutil.copyfile(source, art / "shared/season" / source.name)
    reed.write_text(text, encoding="utf-8")
