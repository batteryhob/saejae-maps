"""16:9 fox-turns camera replay. Needs Godot, X11 and ImageMagick."""
import argparse, fcntl, json, os, re, subprocess as sp
from pathlib import Path

here = Path(__file__).resolve().parent
cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("source", type=Path)
cli.add_argument("output", type=Path)
cli.add_argument("fields", choices=["a","b","c","ac","abc"], nargs="?", default="ac")
args = cli.parse_args()
source = args.source.resolve()
output = args.output.resolve()
assert (source/"project.godot").is_file() and source not in output.parents
output.mkdir(parents=True, exist_ok=False)
plans = json.loads((here/"plans/fox-turns.json").read_text())["runs"]


def run(plan, folder, count=None):
    home = folder/"home"
    home.mkdir(parents=True)
    (folder/"run.json").write_text(json.dumps(plan))
    env = dict(os.environ, HOME=str(home), XDG_CACHE_HOME=str(home/"cache"),
               XDG_CONFIG_HOME=str(home/"config"), XDG_DATA_HOME=str(home/"data"))
    cmd = ["godot", "--fixed-fps","60","--path",str(source)]
    if count is None:
        cmd += ["--headless", "--script", str(here/"tail_sight.gd")]
    else:
        env.update(LAST_FRAMED=str(count), DISPLAY=os.environ["DISPLAY"],
                   LIBGL_ALWAYS_SOFTWARE="1", LP_NUM_THREADS="3")
        cmd += ["--audio-driver","Dummy","--display-driver","x11","--rendering-method","gl_compatibility",
                "--resolution","1280x720","--disable-render-loop","--script",str(here/"glimpse.gd")]
    cmd += ["--", "--log="+str(folder)]
    if "entry" in plan:
        cmd.append("--entry="+plan["entry"])
    log = folder/"engine.log"
    with log.open("w") as stream:
        r = sp.run(cmd, env=env, stdout=stream, stderr=sp.STDOUT, timeout=900)
    if r.returncode or "ERROR:" in log.read_text():
        raise SystemExit("Engine failed. See "+str(log))
    return json.loads((folder/"tail.json").read_text())


def pixels(game, other):
    r = sp.run(["compare","-metric","AE",str(game),str(other),"null:"], capture_output=True,text=True)
    if r.returncode not in (0,1):
        raise SystemExit(r.stderr)
    return int(r.stderr.strip().split()[0])


for n in args.fields:
    plan = plans["abc".index(n)]
    base = output/(n+"-headless")
    folder = output/n
    data = run(plan, base)
    count = data[n]["framed"]
    assert abs(data[n]["aspect"]-16/9) < 1e-5
    print(n, count, "framed", data[n]["focus"], "focus", flush=True)
    if not count:
        continue
    with open(os.getenv("DISPLAY_LOCK",str(output/"display.lock")), "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        rendered = run(plan,folder,count)
    assert rendered==data, "camera samples differ"
    assert (base/"frames.jsonl").read_bytes()==(folder/"frames.jsonl").read_bytes(), "input replay differs"
    report = {}
    boxes = dict(re.findall(r"EXPOSED \d+ tick (\d+) box \[P: \(([^)]+)\)",(folder/"engine.log").read_text()))
    for game in sorted(folder.glob("*-game.png")):
        name = game.name.removesuffix("-game.png")
        tick = int(name.split("-")[-1])
        x,y = map(float,boxes[str(tick)].split(","))
        left = min(1030,max(0, round(x)-115))
        top = min(610,max(0,round(y)-40))
        crop = f"250x110+{left}+{top}"
        sp.run(["convert",str(game),"-crop",crop,"+repage",str(folder/(name+"-crop.png"))],check=True)
        changed = pixels(game, folder/(name+"-without.png"))
        control = pixels(game, folder/(name+"-repeat.png"))
        assert control==0, "control draw was different"
        report[name] = dict(tick=tick,changed=changed,control=control,crop=crop)
        print(name, changed, "changed", control, "control", flush=True)
    assert len(report)==len(set([i for i in [1,9,17,20,count] if i<=count]))
    (folder/"pixels.json").write_text(json.dumps(report,indent=2)+"\n")
