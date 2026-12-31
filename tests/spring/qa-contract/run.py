"""Probe the current game in a copy and an isolated Godot profile."""
from pathlib import Path
import tempfile, subprocess, os, shutil, argparse, re
here=Path(__file__).resolve().parent
ap=argparse.ArgumentParser()
ap.add_argument("--source", type=Path, default=here.parents[2])
ap.add_argument("--check-only", action="store_true")
a=ap.parse_args()
with tempfile.TemporaryDirectory(prefix="stage-test-") as temp:
    root=Path(temp)
    game=root/"game"
    game.mkdir()
    for part in ["src","maps","fonts","project.godot","main.tscn","pieces","art"]:
        p=a.source/part
        if p.is_file():shutil.copyfile(p,game/part)
        elif p.is_dir():shutil.copytree(p,game/part,ignore=shutil.ignore_patterns("*.uid","*.import"))
    opt=dict(os.environ, HOME=temp, XDG_DATA_HOME=temp+"/data", XDG_CONFIG_HOME=temp+"/config", XDG_CACHE_HOME=temp+"/cache",
             SAEJAE_SCRATCH=temp+"/data/godot/app_userdata/문경새재", GODOT_SILENCE_ROOT_WARNING="1")
    for test,marker in (("title.gd","TITLE"),("quest.gd","STAGE_QUEST"),("stages.gd","STAGE_INTEGRITY"),("slots.gd","STAGE_SLOTS")):
        cmd=['godot','--headless','--path',str(game),'--script',str(here/test)]
        if a.check_only:cmd+=['--check-only']
        if marker=='TITLE':cmd+=['--fixed-fps','60']
        res=subprocess.run(cmd+([] if marker=='TITLE' else ['--','--stage=2']),env=opt,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=140)
        print(res.stdout)
        valid = ('TITLE [1, 1, 2, 3, 4, 5, 5, 4, 3, 2, 1, 1]' in res.stdout if marker == 'TITLE' else re.search(marker+r' [1-9]\d* failures=0',res.stdout))
        if res.returncode or 'ERROR:' in res.stdout or not a.check_only and not valid:
            raise SystemExit(1)
