"""Consolidate active pavilion walks and the geometric sight probe on all 15 maps."""
import argparse
import json
from pathlib import Path
import math
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
FIELDS = 'abcdefghijklmno'


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def summarize(folders):
    sites = read(ROOT / "jeongja/sites.json")
    headings = read(HERE / "headings.json")
    require(set(sites) == set(headings), "Camera headings and active sites differ")
    visited, seen, review = {}, set(), {}
    for folder in folders:
        run = read(folder / 'sites.json')
        log = (folder / 'engine.log').read_text()
        require(not re.search(r'^(?:SCRIPT |SHADER )?ERROR:', log, re.M), f"See {folder}/engine.log")
        for path in sorted(folder.glob('?-sight.json')):
            key = path.name[0]
            sight = read(path)
            require(key in FIELDS and key not in visited and sight['map'] == key, f"Bad or repeated key {key}")
            require(not sight['missing'] and len(sight['rows']) == sight['pairs'] > 0, f"Incomplete {key}")
            require(run.get(key) == sites.get(key), f"Changed site in {key}")
            require(('pavilion' in sight['draws']) == (key in sites), f"Wrong building in {key}")
            for row in sight['rows']:
                pair = row['pair']
                require(pair.startswith(key+'_') and pair not in seen and 'first' in row['hits'], pair)
                seen.add(pair)
                for frame, groups in row['hits'].items():
                    for name, hit in groups.items():
                        if hit['role'] != 'target':
                            review.setdefault(pair, []).append([frame, name, hit['role'], hit['rays']])
            walk = folder / (key+'.json')
            if key not in sites:
                require(f'DECK {key} absent' in log and not walk.exists(), f"Unexpected walk {key}")
                visited[key] = None
                continue
            row = read(walk)
            point = [float(x) for x in row['site'].strip('()').split(',')]
            require(row['key'] == key and row['heading'] == headings[key] and
                    math.dist(point, sites[key]['pose'][:3]) < .01, f"Wrong walk {key}")
            require(row['ok'] and row['ticks'] > 0 and row['air'] == row['wall'] == 0 and
                    row['reached'] == 4, f"Walk failed in {key}")
            visited[key] = row['ticks']
    require(set(visited) == set(FIELDS) and len(seen) == 349, f"Found {sorted(visited)}, {len(seen)} pairs")
    return dict(walk_ticks=visited, pairs=len(seen), inspect=review)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folders', nargs='+', type=Path)
    print(json.dumps(summarize(parser.parse_args().folders), indent=2, ensure_ascii=False))
