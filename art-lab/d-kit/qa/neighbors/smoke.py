"""Small GL Compatibility MultiMesh readback. Supply an active X11 DISPLAY."""
from pathlib import Path
from tempfile import TemporaryDirectory
import os, shutil, subprocess, sys

here = Path(__file__).resolve().parent
kit = here.parents[1]
src = Path(sys.argv[1]).resolve(strict=True)
for path in ('field.gd','site/ledger.json','site/silhouettes.json'):
    if (src/'art/d'/path).read_bytes() != (kit/'patch/art/d'/path).read_bytes():
        raise ValueError(f'Imported project differs from the kit in {path}')
with TemporaryDirectory(prefix='d-multimesh-') as td:
    dest = Path(td)/'copy'
    shutil.copytree(src,dest)
    env = dict(os.environ, TREE_GRID=str(kit/'design/field'), D_ECO='on', D_SEASON='summer',
               D_STYLE='light', LP_NUM_THREADS='1')
    env.update(dict.fromkeys(('HOME','TMPDIR','XDG_DATA_HOME','XDG_CONFIG_HOME',
                              'XDG_CACHE_HOME','MESA_SHADER_CACHE_DIR'),td))
    proc = subprocess.run(['godot','--path',str(dest),'--display-driver','x11','--audio-driver','Dummy',
                           '--rendering-method','gl_compatibility','--resolution','160x90',
                           '--disable-render-loop','--script',str(here/'smoke.gd')],
                          env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=90)
    print(proc.stdout,end='')
    if proc.returncode or 'ERROR:' in proc.stdout or 'READBACK ' not in proc.stdout:
        raise SystemExit(1)
