"""Read-only, one-CPU water-bank review. Run on a trusted Godot source snapshot."""
from pathlib import Path
import argparse, os, shutil, subprocess, sys, tempfile

kit=Path(__file__).resolve().parent
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--source",type=Path,required=True,help="Godot project root")
parser.add_argument("--out",type=Path,required=True,help="new output directory outside source")
parser.add_argument("--crossings",type=Path,help="matching ford-crossings.json if available")
args=parser.parse_args()
source=args.source.resolve(strict=True)
out=args.out.resolve()
if source==out or source in out.parents:
    parser.error("Choose an output outside the project")
if hasattr(os,"sched_getaffinity"):
    os.sched_setaffinity(0,{min(os.sched_getaffinity(0))})
godot=shutil.which("godot")
if not godot:
    parser.error("Godot 4.7.2 required on PATH")
extra=[args.crossings.resolve(strict=True)] if args.crossings else []
out.mkdir(parents=True,exist_ok=False)
with tempfile.TemporaryDirectory(dir=out) as d:
    game=Path(d)
    for folder in ["maps","src","fonts"]:
        shutil.copytree(source/folder,game/folder)
    for f in ["project.godot","main.tscn"]:
        shutil.copyfile(source/f,game/f)
    for f in ["coast.gd","profiles.gd"]:
        shutil.copyfile(kit/f,game/f)
    env=dict(os.environ,LP_NUM_THREADS="1",OPENBLAS_NUM_THREADS="1",TMPDIR=d)
    for key in ["HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME","XDG_DATA_HOME","XDG_STATE_HOME"]:
        (game/key).mkdir()
        env[key]=str(game/key)
    def step(name,*cmd):
        log=out/name
        print("Running",name,flush=True)
        with log.open("w") as stream:
            res=subprocess.run(cmd,cwd=game,env=env,stdout=stream,stderr=subprocess.STDOUT,timeout=600)
        if res.returncode or "ERROR:" in log.read_text():
            raise SystemExit(f"Review {log}")
    engine=[godot,"--headless","--single-threaded-scene","--path",game,"--script"]
    py=[sys.executable,"-B"]
    step("run.log",*engine,game/"coast.gd","--",out,"ghi")
    step("report.log",*py,kit/"report.py",out)
    step("samples.log",*py,kit/"select_samples.py",out)
    step("detail.log",*engine,game/"profiles.gd","--",out)
    step("findings.log",*py,kit/"findings.py",out,*extra)
    step("table.log",*py,kit/"short.py",out)
    print((out/"table.log").read_text().strip())
    print(out/"coast.csv")
