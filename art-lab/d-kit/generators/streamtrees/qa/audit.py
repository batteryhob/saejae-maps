"""Portable integrity check for the append-only family resource pack."""
import hashlib
from pathlib import Path
import sys
import re

base = Path(sys.argv[1]).resolve()
families = ("zelkova", "hornbeam", "willow")
expected = {f"plants/{name}_{lod}_{k}.res"
            for name in families for lod in range(3) for k in range(3)}
expected.update(f"plants/{name}.tres" for name in (*families, "gorge_bark"))
expected.update(f"art/d/mountain/{name}.gdshader" for name in ("grove","weathered"))
seen = {file.relative_to(base).as_posix() for file in base.rglob("*") if file.is_file()}
if "--integrated" in sys.argv[2:]:
    assert expected <= seen, expected - seen
    seen = expected
else:
    assert seen == expected, (seen - expected, expected - seen)
for name in families:
    s=(base / f"plants/{name}.tres").read_text()
    assert "res://art/d/mountain/grove.gdshader" in s
    assert "shader_parameter/family = "+str(families.index(name)) in s
for shader in ("grove","weathered"):
    s=(base / f"art/d/mountain/{shader}.gdshader").read_text()
    for season in ("spring","autumn","winter"):
        assert re.search(r"uniform\s+bool\s+"+season+r"\s*=",s)
for path in sorted(seen):
    digest=hashlib.sha256((base/path).read_bytes()).hexdigest()
    print(f"{digest}  patch/{path}")
