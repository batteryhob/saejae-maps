"""Cross-host checks for Godot's decimal Vector3 and Transform3D records.

Within a run, the clean game and the art pass must still match exactly.
"""
import math
import re

# Same absolute metre/degree limits as the archived movement probes. Direction
# cosines are unitless and have a smaller budget (~0.0001 degree in radians).
METRES_OR_DEGREES = 1e-4
DIRECTION = 2e-6
_NUMBER = r"([-+]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)"
_VECTOR = rf"\({_NUMBER}, {_NUMBER}, {_NUMBER}\)"
_TRANSFORM = rf"\[X: {_VECTOR}, Y: {_VECTOR}, Z: {_VECTOR}, O: {_VECTOR}\]"


def _matches(actual, expected, pattern, limits):
    a, b = re.fullmatch(pattern, actual), re.fullmatch(pattern, expected)
    if a is None or b is None or len(a.groups()) != len(limits):
        return False
    return all(abs(float(x) - float(y)) <= limit
               for x, y, limit in zip(a.groups(), b.groups(), limits))


def same_transform(actual, expected):
    return _matches(actual, expected, _TRANSFORM, [DIRECTION] * 9 + [METRES_OR_DEGREES] * 3)


def same_fov(actual, expected):
    return math.isclose(actual, expected, rel_tol=0, abs_tol=METRES_OR_DEGREES)


def check_survey(before, reviewed):
    views, fovs = before
    if not (len(views) == len(fovs) == len(reviewed["views"]) == len(reviewed["fov"]) == 12):
        raise ValueError("Expected 12 D camera sites and fields of view")
    for record, ref, fov, wanted in zip(views, reviewed["views"], fovs, reviewed["fov"]):
        site = ref["row"][0]
        if record.keys() != ref.keys() or not same_fov(fov, wanted):
            raise ValueError(f"{site}: D camera fields or FOV changed ({fov} vs {wanted})")
        for key, value in ref.items():
            actual = record[key]
            if key in ("cam", "player", "rot"):
                match = _matches(actual, value, _VECTOR, [METRES_OR_DEGREES] * 3)
            else:
                match = actual == value
            if not match:
                raise ValueError(f"{site}: D reference {key} changed ({actual} vs {value})")
