"""Reproduce the existing frozen survey only. Never run a play session."""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def load(path):
    spec = importlib.util.spec_from_file_location(path.stem, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def reference(root, survey):
    space = load(root / "tests/reaudit/space/run.py")
    report = read(survey or root / "docs/reaudit/space.json")
    files = space.sources(root)
    require(report["inputs"] == files and report["runtime"] == space.fingerprint(files),
            "다른 실행본의 측정표입니다. 같은 후보의 공간 측정표를 지정하세요.")
    require(report["tools"] == {key: space.sha(space.HERE/key) for key in ("run.py", "grid.gd", "chart.py")},
            "격자 측정 도구 불일치")
    require(report["cell_m"] == space.CELL == 1.5 and report["stages"] == space.stages(report["fields"]),
            "기준 격자 크기 또는 지도 누락")
    return space, report


def create(root, survey, out):
    require(not out.exists() and not out.is_relative_to(root), "저장소 외부의 새 격자 폴더가 필요합니다.")
    space, report = reference(root, survey)
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        clone, grids = Path(tmp)/"project", Path(tmp)/"bins"
        grids.mkdir()
        for key in report["inputs"]:
            (clone/key).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root/key, clone/key)
        require(space.sources(clone) == report["inputs"], "복사 중 실행본 변경")
        env = dict(os.environ, SPACE_DIR=str(grids), HOME=tmp, TMPDIR=tmp, XDG_CACHE_HOME=tmp+"/cache",
                   XDG_DATA_HOME=tmp+"/data", XDG_CONFIG_HOME=tmp+"/config")
        cmd = os.environ.get("GODOT", "godot")
        version = subprocess.check_output([cmd, "--version"], env=env, text=True, timeout=300).strip()
        require(version == report["engine"], "엔진 버전 불일치")
        run = subprocess.run([cmd, "--headless", "--path", str(clone), "--script", str(space.HERE/"grid.gd")],
                             env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=5400)
        markers = [line for line in run.stdout.splitlines() if line.startswith("SPACE ")]
        require(not run.returncode and "ERROR:" not in run.stdout and markers == ["SPACE "+k for k in "abcdef"],
                "격자 생성 실패\n"+run.stdout[-1600:])
        for stage, group in space.GROUPS.items():
            for key in group:
                require(space.field(grids, stage, key) == report["fields"][key], key+" 공간 측정 불일치")
                (grids/(key+".json")).unlink()
        require(space.sources(clone) == report["inputs"] == space.sources(root), "격자 생성 중 실행본 변경")
        grids.rename(out)
    print("동일 격자 6개 확인", report["runtime"], out)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path.cwd())
    parser.add_argument("--survey", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    create(args.source.resolve(), args.survey, args.out.resolve())
