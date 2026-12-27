"""Install the optional pigment fragment in a copy of the stone shader."""
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text()
mark='vec3 surface=mix(rock,green,.88*moss);'
ref='#include "res://art/d/stone/minerals.gdshaderinc"'
if ref not in s:
    assert s.count(mark)==1, "Insert minerals.gdshaderinc manually just after the initial moss / stone mix"
    p.write_text(s.replace(mark,mark+'\n    '+ref))
