"""Write the selected families to the staging directory used by pack.gd."""
import argparse
from pathlib import Path

from woodland import Tree

FAMILIES = ("pine", "maple", "hero", "oak", "cherry", "gold")


def variations(name):
    """The ledge has a dedicated close model. All other families use 3×3."""
    return range(1 if name == "hero" else 3)


def scaffold(tree):
    if tree.hero:
        tree.makerim()
    elif tree.kind == "pine":
        tree.makepine()
    else:
        tree.makebroad()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", type=Path)
    parser.add_argument("names", nargs="*", help=", ".join(FAMILIES))
    args = parser.parse_args()
    unknown = set(args.names).difference(FAMILIES)
    if unknown:
        parser.error("Unknown tree family " + ", ".join(sorted(unknown)))
    out = args.target.resolve()
    out.mkdir(exist_ok=True, parents=True)
    for name in dict.fromkeys(args.names or FAMILIES):
        for variant in variations(name):
            for lod in variations(name):
                tree = Tree(name, variant, lod)
                scaffold(tree)
                tree.build_sprays()
                tree.write(out)


if __name__ == "__main__":
    main()
