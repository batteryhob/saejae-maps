"""Build a separate D review project. Never writes to, imports or launches the original."""
from pathlib import Path
import argparse, hashlib, shutil, sys

KIT=Path(__file__).resolve().parent
def check_files(src,manifest):
    problems=[]
    for line in manifest.read_text(encoding="utf-8").splitlines():
        if not line.strip():continue
        sha,key=line.split("  ",1)
        file=src/key
        if not file.is_file() or hashlib.sha256(file.read_bytes()).hexdigest()!=sha:
            problems.append(key)
    return problems

def copy_into(src,dest):
    for entry in sorted(src.rglob("*")):
        if entry.is_symlink():raise ValueError("Symlink in patch: "+str(entry))
        if not entry.is_file():continue
        target=dest/entry.relative_to(src)
        if target.exists():
            raise ValueError("Existing art in the copied game: "+str(target))
        target.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(entry,target)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game",type=Path,help="saejae-maps root containing project.godot")
    parser.add_argument("output",type=Path,help="new path outside the game and this kit")
    parser.add_argument("--raw",action="store_true",help="build a plain test copy")
    args=parser.parse_args()
    src=args.game.resolve(strict=True)
    dest=args.output.resolve()
    if dest.exists() or dest==src or dest==KIT or KIT in dest.parents or src in dest.parents:
        parser.error("Choose a NEW directory outside both the source project and the kit.")
    if not (src/"maps/d.tscn").is_file() or not (src/"project.godot").is_file():
        parser.error("Could not find the original D map.")
    drift=check_files(src,KIT/"qa/movement/results/raw.game.sha256")
    if drift:
        print("WARNING: differs from the tested baseline: "+", ".join(drift),file=sys.stderr)
        print("Recheck D's terrain, coordinates, prop slots and art interface.",file=sys.stderr)
    if not args.raw:
        bad=check_files(KIT/"patch",KIT/"patch.sha256")
        if bad:parser.error("Patch integrity failed: "+", ".join(bad))
        overlap=[str(p.relative_to(KIT/"patch")) for p in (KIT/"patch").rglob("*")
                 if p.is_file() and (src/p.relative_to(KIT/"patch")).exists()]
        if overlap:parser.error("Existing art at "+overlap[0]+". Start from a clean project.")
    dest.mkdir(parents=True)
    for item in ["project.godot","main.tscn","src","maps","fonts"]:
        p=src/item
        if p.is_dir():
            for child in p.rglob("*"):
                if child.is_symlink():parser.error("Unexpected symlink in "+str(p))
            shutil.copytree(p,dest/item,ignore=shutil.ignore_patterns(".git",".godot","__pycache__"))
        else:shutil.copyfile(p,dest/item)
    if not args.raw:
        copy_into(KIT/"patch",dest)
    print("Original untouched. Built",dest)
    print('godot --headless --path "'+str(dest)+'" --import')
    print('godot --path "'+str(dest)+'" res://maps/d.tscn')
if __name__=="__main__":main()
