"""One set of art parameters for both paired tests and the pinned game materials."""

from pathlib import Path
import re
from . import crown, grass, layers, stone

GROUPS = ("crown", "grass", "stone", "air", "edge", "bark")
LEVELS = (3, 4, 3, 2, 2, 2)
PREVIOUS = "000000"
FIRST_PASS = "232122"
SELECTED = "242122"


def install(art: Path, code=SELECTED, *, trials=False):
    """Apply once to the relocated art folder. The source kit is immutable."""
    if len(code) != len(GROUPS) or any(c not in "01234" or int(c) > n for c, n in zip(code, LEVELS)):
        raise ValueError(f"Unknown look {code!r}")
    if code == PREVIOUS and not trials:
        return
    c, g, s, a, e, b = LEVELS if trials else map(int, code)
    crown.apply(art, c)
    grass.apply(art, g)
    stone.apply(art, s)
    layers.apply(art, a, e, b)
    if trials:
        # Only the temporary capture project has the global switches registered
        # by render.gd. In a playable build the compiler can fold each branch.
        pattern = re.compile(r"const int (look_\w+) = \d;")
        found = set()
        for shader in art.rglob("*.gdshader"):
            text = shader.read_text()
            names = pattern.findall(text)
            if names:
                found.update(names)
                shader.write_text(pattern.sub(r"global uniform int \1;", text))
        if found != {"look_" + key for key in GROUPS}:
            raise ValueError(f"Missing test switches: {found}")
