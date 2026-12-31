"""Reproduce the geometry and shared pavilion paint data, from the measured Higgsfield profile."""

from common import np, groups, write, Path, random
from roof import roof
from joinery import joinery
from stone import stonework


def build(output):
    groups.clear()
    output.mkdir(parents=True, exist_ok=True)
    for fun, seed in [(stonework, 98), (joinery, 318), (roof, 310)]:
        random.seed(seed)
        fun()
    bounds = []
    for (node, mat), chunk in groups.items():
        vs = np.vstack([q[0] for q in chunk])
        bounds.append(vs)
        print(
            node,
            mat,
            len(chunk),
            sum(len(q[-1]) for q in chunk),
            vs.min(0).round(3),
            vs.max(0).round(3),
        )
    v = np.vstack(bounds)
    print("Bounds", v.min(0), v.max(0))
    write(output / "gwan-clay.glb", False)
    write(output / "gwan.glb", True)


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="directory for the coloured and neutral GLBs")
    build(parser.parse_args().output)
