# 나무의 줄기와 가지

아홉 수종의 수형 0~2를 세 거리로 짓는 코드와, 모든 수형에 함께 쓰는 조형 검사다. 수형 3과 4를 짓는 법은 [수형 도구](../habits/README.md)에 있다.

적송·참나무·산벚·단풍·황엽은 `woodland.py`, 느티·서어나무·버들은 `mountain.py`, 물박달나무는 `birch.py`가 마디와 굵기를 적는다. 그 마디를 그물로 만드는 일은 `wood.py` 하나가 한다. 이음새나 가지의 결을 고칠 때는 `wood.py`를, 한 나무의 모습을 고칠 때는 수종 파일을 연다.

## 짓고 굽기

저장소 최상위에서 실행한다. Godot 4.7.2, Python 3.10 이상, NumPy를 쓴다. `--out`은 저장소 밖의 새 폴더다.

```sh
python3 -B tools/woodland/trees/build.py --out /tmp/trees                          # 81개를 짓고 검사한다
python3 -B tools/woodland/trees/build.py --out /tmp/trees --into ../사본 pine oak   # 고른 수종을 사본의 art에 굽는다
```

같은 코드에서는 같은 그물이 나온다. 검사에 걸리면 굽지 않는다. `--into`는 `.res`를 저장한 뒤 [`far_roots.gd`](../far_roots.gd)로 원경의 뿌리까지 단다. 사본에서 확인한 다음 바뀐 `.res`를 옮긴다.

고칠 때 지킬 것이 있다.

- **난수의 차례.** 수종 파일의 `rand`, `f`를 부르는 차례와 수를 바꾸면 그 뒤의 가지와 잎이 모두 달라진다.
- **밑동.** 1.4 m 아래의 줄기와 뿌리는 [밑동 셰이더](../../../art/shared/shaders/rooting.gdshaderinc)가 땅에 앉힌다. 그대로 두면 접지 결과도 그대로다. 고쳤으면 [접지 전수 검사](../audit/small_trees.md)를 전체 맵에서 다시 한다.
- **K·L의 고사목.** [`burn.gd`](../../../art/shared/season/dusk/burn.gd)는 근경 줄기의 점을 셋마다 하나씩 읽어 새로 세우는 고사목의 자리와 방향을 고른다. 점의 수나 차례만 달라져도 고사목 몇 그루가 옮겨 서므로, 그물을 바꾸면 K·L에서 접지 검사와 [잔해 검사](../../../docs/nature/charcheck.md)를 다시 한다.

## 이음새

- 가지는 부모보다 가늘다. 가는 끝이 굵은 다발을 들고 있으면 가지의 끝을 굵힌다.
- 끝에서 갈라지면 가장 곧은 가지가 줄기를 이어받아 같은 고리에서 시작한다. 이어받을 것이 없는 굵은 끝은 막는다.
- 옆 가지의 밑은 부모의 겉을 뚫고 나오는 자리를 둘레마다 찾아, 거기서 부모의 겉을 따라 벌어지는 치마를 단다. 치마의 끝은 살 속에 묻힌다. 근경은 4 cm, 중경은 8.5 cm보다 굵은 가지에 단다.
- 가는 가지와 먼 가지는 마디가 이어진 띠다. 세워 두어 옆에서 보아도 폭이 남고, 이어지는 띠는 모서리까지 맞춘다.
- 원경은 7 cm 안에서 굽이를 펴되 가지가 난 마디와 밑동은 남긴다.

## 검사

[`check.py`](check.py)는 `.bin`을 읽는다. 저장된 `.res`는 `mesh.gd`로 뽑아 잰다. 수형 3과 4도 같은 기준이다. 여기서는 구운 그물의 이음과 겉모습만 보고, 수형 3과 4의 골격·크기·뿌리의 고리는 굽기 전에 [수형 도구](../habits/README.md)의 검사가 본다.

```sh
godot --headless --path . --script "$PWD/tools/woodland/trees/mesh.gd" -- dump /tmp/now                  # 모든 수형. 뒤에 pine, pine_3처럼 고를 수 있다
python3 -B tools/woodland/trees/check.py /tmp/now --full --against /tmp/before --out /tmp/report         # 배포 전. 일부만 뽑거나 지었으면 --full을 뺀다
python3 -B tools/woodland/trees/check.py /tmp/trees --self-test                                          # 결함을 넣어 검사가 찾는지 본다
```

종료값은 걸린 곳 없음 0, 있음 1, 잴 수 없음 2다.

- `--full`은 아홉 수종의 수형 0~4가 세 거리로 모두 있을 때, 곧 135개일 때만 잰다. 빠지거나 남는 그물이 있으면 이름을 적고 2로 끝난다. 주지 않으면 폴더에 든 수형만 잰다.
- `--out`에는 이번에 잰 표만 남는다. 걸린 곳이 없으면 `faults.csv`는 머리줄뿐이고, 재지 못하면 표가 없다. `x, y, z`는 그물 안의 자리, `limit`은 보정을 더하기 전의 값이다.
- `--against`는 잎과 밑동이 옮겨졌는지, 삼각형이 얼마나 늘었는지를 `changes.csv`에 적는다. 비교본에 없는 그물은 견주지 않고 이름을 적는다.
- `--self-test`는 폴더에 든 수형에 맞는 시험을 모두 치른다. 시험할 그물이 하나라도 없으면 2로 끝난다.

| 걸림 | 뜻 |
| --- | --- |
| `loose` | 가지 밑이 부모의 겉에서 12 mm 넘게 떨어졌다. 관은 제 가장 굵은 반지름의 절반을 더한 거리를 넘을 때다. 줄기까지 이어지지 않은 가지 무리도 맨 앞 가지를 적는다 |
| `girth` | 가지 밑이 부모의 그 자리보다 1.25배 넘게 굵다 |
| `bend` | 한 마디에서 75°, 3 cm 넘는 가지는 근경 50°·중경과 원경 60° 넘게 꺾였다 |
| `open` | 관의 잘린 끝이 둘레의 5분의 1 넘게 드러났다 |
| `edge` | 누운 띠를 옆에서 보면 폭이 45%도 남지 않는다 |
| `crack` | 이어진 띠의 모서리가 4 mm에 그 자리 반지름의 절반을 더한 거리를 넘게 어긋났다 |
| `drift` | 굵은 가지가 근경과 다른 데를 지난다. 중경 10 cm, 원경 14 cm |
| `leaf` | 잎자루가 가지에서 30 cm 넘게 떨어졌다 |
| `shape` | 관도 띠도 아닌 조각이 있다. 삼각형이 빠지거나 겹쳐 칸이 빈 관과 띠도 든다 |

나무가 아름다운지, 수형이 겹쳐 보이는지, 거리가 바뀔 때 튀는지는 재지 못한다. 밑동이 땅에 닿는지는 접지 검사가 본다.

## 눈으로 보기

[`look.gd`](look.gd)는 걸린 자리나 나무 전체를 빈 화면에서 제 물감으로 찍는다. 고치기 전과 후의 프로젝트에서 같은 표로 찍어 붙인다. 화면이 없는 곳에서는 `xvfb-run -a`를 앞에 둔다.

```sh
look() { godot -w --resolution 480x480 --path "$1" --rendering-method gl_compatibility --script "$PWD/tools/woodland/trees/look.gd" -- "${@:2}"; }
look ../전 spots /tmp/report/faults.csv /tmp/look/before
look ../후 spots /tmp/report/faults.csv /tmp/look/after
python3 -B tools/woodland/trees/pairs.py /tmp/look/before /tmp/look/after /tmp/spots.jpg
look ../후 whole /tmp/whole zelkova          # 잎을 달고, 또 벗기고 세 거리로
```

게임의 빛과 먹선, 바람, 거리 전환은 실제 맵에서 따로 본다. 잎이 없는 겨울 M~O의 느티·서어나무·자작과 K·L의 탄 나무에서 가지가 가장 잘 드러난다.
