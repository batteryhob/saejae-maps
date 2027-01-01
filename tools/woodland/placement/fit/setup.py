"""Generate fit headers directly from the copied review build and stock clearance code."""
from pathlib import Path
import json

root = Path(__file__).resolve().parents[1]
src = (root / 'solver/solve.cpp').read_text()
# Use precisely the same scene reader, deformation, and narrow-phase tests.
scene = src[:src.index('#include "meadow.hpp"')] + src[src.index('constexpr float collar'):src.index('int main(int argc,')]
Path('fit/scene.hpp').write_text(scene)
shared = Path('game/art/shared')
aliases = json.loads(Path('runtime/roots.json').read_text())

def vec(seq):
    return '{'+','.join(str(float(v))+'f' for v in seq)+'}'

lines = ['static const std::map<char,std::map<Coord,Coord>> ledger={']
for m in 'abcdef':
    mapping = ['{'+vec(row[3:5])+','+vec(row[1:3])+'}' for row in aliases if row[0]==m]
    lines.append("{'"+m+"',{"+','.join(mapping)+'}},')
lines.extend(['};','static const std::map<char,std::set<Coord>> recruits={'])
for m in 'abcdef':
    young = json.loads((shared/'edge'/f'{m}.json').read_text())['young']
    lines.append("{'"+m+"',{"+','.join(vec(row[1:3]) for row in young)+'}},')
lines.append('};')
Path('fit/tables.hpp').write_text('\n'.join(lines)+'\n')
