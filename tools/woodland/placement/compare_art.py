"""Audit the submitted six plans and both derived resources for every area."""
import argparse
import hashlib
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('game', type=Path, nargs='+', help='Godot project directories with art/')
    parser.add_argument('--reference', type=Path,
                        default=Path(__file__).resolve().parents[1] / 'audit/assets.json')
    args = parser.parse_args()
    manifest = json.loads(args.reference.read_text(encoding='utf-8'))
    files = set()
    for m in 'abcdef':
        files.update([f'art/shared/groves/{m}.json',f'art/{m}/contact.res',
                      f'art/{m}/' + ('site/' if m=='d' else '') + 'wash.res'])
    if set(manifest) != files:
        parser.error('Expected 18 known asset names in reference file')
    failed = []
    for project in args.game:
        for name in sorted(files):
            path = project / name
            if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != manifest[name]:
                failed.append(str(path))
    if failed:
        raise SystemExit('Missing or changed woodland resources:\n' + '\n'.join(failed))
    print('PASS 6 relocation plans and 12 shade resources, projects:', len(args.game))


if __name__ == '__main__':
    main()
