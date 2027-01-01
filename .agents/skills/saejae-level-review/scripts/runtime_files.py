"""One definition of a game file for stage reviews, imports and delivery archives."""
from pathlib import Path
import shutil

BUILDINGS = ("grotto", "gwan", "hongye", "jeongja", "seokdeung", "seonghwang", "waymark")
RUNTIME = ("project.godot", "main.tscn", "maps", "src", "fonts", "pieces", "art", *BUILDINGS)


def has_buildings(root):
    return (root / "art/a/a_cave.tscn").is_file() or any((root / k).is_dir() for k in BUILDINGS)


def extracted_texture(path):
    """Godot writes GLB pigments next to the model on first import."""
    model, _, material = path.stem.rpartition("_")
    return (path.suffix == ".jpg" and bool(model) and material in {"Giwa", "Granite", "Pine", "Maru", "Celadon"}
            and path.with_name(model + ".glb").is_file())


def player_file(path, root=Path(".")):
    """path is relative to the project. Test fixtures can live beside their module."""
    if path.parts[0] not in RUNTIME or path.suffix in {".md", ".uid", ".pyc", ".tmp"} or "__pycache__" in path.parts:
        return False
    if path.suffix == ".import":
        # Keep texture settings, including the painterly stroke. GLB/font imports are generated.
        texture = path.with_suffix("")
        return (path.parts[0] in {"art", "jeongja", "waymark"} and texture.suffix in {".png", ".jpg"}
                and (root / texture).is_file() and player_file(texture, root))
    if path.name.startswith("test_") or path.name == ".gitignore":
        return False
    if path.parts[0] not in BUILDINGS:
        return True
    if path.parts[:2] in {("gwan", "held"), ("gwan", "review"), ("jeongja", "maps")}:
        return False
    if path.as_posix() in {"jeongja/review.gd", "jeongja/review_d.tscn", "jeongja/overlook.gd"}:
        return False
    return not extracted_texture(root / path)


def game_files(source: Path):
    """Yield the same player paths for audits, isolated imports and fresh gameplay copies."""
    buildings = has_buildings(source)
    for section in RUNTIME:
        part = source / section
        if not buildings and section in (*BUILDINGS, "pieces", "art") and not part.exists():
            continue
        if not part.exists():
            raise FileNotFoundError(part)
        paths = part.rglob("*") if part.is_dir() else [part]
        for path in paths:
            relative = path.relative_to(source)
            if not path.is_file() or not player_file(relative, source):
                continue
            yield relative


def copy_game(source: Path, destination: Path):
    if destination.resolve().is_relative_to(source.resolve()):
        raise ValueError("Choose a destination outside the source project")
    destination.mkdir(parents=True)
    for relative in game_files(source):
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / relative, target)
