# 조령의 숲과 물가 · 나무 3종

[여름 9수형](check/shapes.png)에서 왼쪽부터 느티나무, 서어나무, 버들형이다. 세로로 서로 다른 수형 0·1·2를 비교한다. [사계절 12컷](check/seasons.png)은 각 수종의 0번 수형을 봄부터 겨울까지 가로로 배열했다. 도판은 실제 게임용 Godot 메시를 별도 검수 장면에서 그린 것이다. 맵의 배치와 플레이 화면은 통합판에서 확인한다.

## 왜 이 나무인가

[한국학중앙연구원 〈조령〉](https://encykorea.aks.ac.kr/Article/E0051706)의 자연환경 항목은 느티나무와 서어나무 파편군락을 소개한다. 아래의 줄기 굵기, 가지 각도, 개체 수, 색채, 위치 제안은 화면에서 수종이 구별되도록 정한 미술 설정이다. 현장 조사로 특정 군락의 좌표나 밀도를 확정하지 않았다.

| 수종과 대조 자료 | 자료에서 확인한 형태 | 게임용 조형과 배치 제안 |
|---|---|---|
| [느티나무 · Zelkova serrata](https://plants.ces.ncsu.edu/plants/zelkova-serrata/) | 성숙하며 벌어지는 수관, 회백색 나무껍질, 어긋난 톱니잎 | 굵은 밑동에서 8개 큰 가지를 부챗살처럼 폈다. 회색 판 모양 수피, 볕을 받은 연녹색과 주홍 단풍을 썼다. 길이 트이는 자리에 한 그루씩 두고 수관 아래로 시야를 남긴다. |
| [서어나무 · Carpinus laxiflora](https://www.treesandshrubsonline.org/articles/carpinus/carpinus-laxiflora/) | 회색 수피, 겹톱니가 있는 달걀형 잎, 나란한 측맥 | 기둥의 능선을 완만히 비틀고 아래 가지가 처졌다 올라오게 했다. 2번은 낮은 곳에서 두 번째 줄기가 갈라진다. 그늘의 청록, 볕의 녹색, 가을 황갈색으로 세로로 긴 숲을 만든다. |
| [수양버들형 · Salix babylonica 형태 참고](https://plants.ces.ncsu.edu/plants/salix-babylonica/) | 긴 가지가 처지는 수형, 가늘고 긴 잎, 습한 자리 선호 | 주가지 7~9개에 늘어진 가지 다발 21~27개를 매단다. 바람에 더 크게 흔들리는 잎끝과 금빛 단풍으로 수면을 강조한다. 물가 연출용이며 조령 자생종으로 확인하지 않았다. |

## 관리 단위

- `patch/plants/{zelkova,hornbeam,willow}_{LOD}_{수형}.res` 27개. 3수종 × 3수형 × 거리 3단계다. LOD 0은 근경, 1은 중경, 2는 원경이다. 수형 번호는 모든 거리에서 고정한다.
- 수종마다 밑동과 굵은 가지를 직접 설계하고 작은 갈림은 고정 시드로 생성했다. 생성 시 큰 가지의 모든 기준점과 잎 다발·늘어진 가지의 부착점이 세 단계에서 일치하는지 검사한다. 근경의 잔가지와 뿌리는 멀어지며 간소화한다.
- 메시마다 표면 0은 `plants/gorge_bark.tres`, 표면 1은 `plants/{수종}.tres`에 연결된다. 기존 참나무 재질은 쓰지 않는다. `art/d/mountain/weathered.gdshader`가 수피를, `grove.gdshader`가 잎을 담당한다. 기존 `src/paint.gdshaderinc`와 `art/hanji.png`가 필요하다.
- 재질 4개 모두 `spring`, `autumn`, `winter` 중 한 값만 켠다. 여름은 모두 끈다. 잎의 `family`는 느티 0, 서어 1, 버들 2다. 잎의 `wind`는 기본 1이며 도판에서는 0으로 둔다. 한 화면에서 나무마다 계절을 따로 설정할 때는 재질 복제본을 쓴다.
- 잎은 3차원 가지에 여러 방향의 면을 달고 셰이더로 잎몸·맥·톱니 윤곽을 그린다. 빛을 받는 면과 그늘은 크게 분리하고 한지결을 따라 경계를 깨뜨린다. 겨울에는 대부분의 잎을 덜어 내고 잔가지와 눈이 걸리는 윗면을 남긴다. 근접 확대하면 잎 일부의 반복 형태가 보인다.

## 비용과 전환 확인

| 종류 | 근경 삼각형 | 중경 | 원경 | 여름 외곽 겹침 근→중 / 중→원 | 겨울 근→중 / 중→원 |
|---|---:|---:|---:|---:|---:|
| 느티 | 9,302~9,408 | 1,760 | 824 | 0.932 / 0.927 | 0.922 / 0.896 |
| 서어 | 6,197~7,021 | 1,406~1,660 | 680~726 | 0.949 / 0.952 | 0.915 / 0.917 |
| 버들 | 6,482~8,274 | 1,734~2,080 | 644~808 | 0.937 / 0.884 | 0.924 / 0.907 |

Godot 4.7.2 Compatibility에서 정사영 카메라를 가로 17°, 세로 −7°로 고정했다. 수종별로 같은 크기의 270×270칸에 3수형과 3단계를 그려 비배경 픽셀의 교집합 면적을 합집합 면적으로 나눈 값(IoU)의 수형별 중앙값이다. 1에 가까울수록 잘 겹친다. 12장 108칸에 잘린 나무는 없었다. 각 칸의 월드 좌표가 달라 안개, 수피의 종이결, 잎 경계의 알파 처리에도 약간 차이가 난다.

여름 버들의 중→원경 면적 변화 중앙값은 −10.47%다. 특히 1번 수형에서 근경과 원경을 직접 비교하면 −19.23%로, 물가의 밝은 배경 위에서 얇은 가지가 줄어드는지 주행 중 확인할 필요가 있다. 겨울의 잔가지도 가늘어 점멸할 수 있다. 삼각형 수는 화면 중첩, 픽셀 비용이나 실제 FPS를 나타내지 않는다.

[메시별 수치](check/frames/models.csv) · [계절별 전환](check/frames/changes.csv) · [원본 도판](check/frames/) · [중앙값](check/metrics.txt) · [재생성 후 27개 메시 대조 결과](check/rebuild.txt)

전환 CSV의 `area_delta_pct`는 앞 단계 대비 면적 증감률이다. `mean_rgb_delta`는 두 실루엣 내부 평균 sRGB 3성분(0~255) 간 유클리드 거리이며 지각 색차와 다르다. 중앙값 파일은 근→중, 중→원, 근→원 순서로 각 세 수치(IoU·면적 증감률·평균 sRGB 거리)를 표시한다.

## 모델 재생성과 검증

[키트 설치 방법](../../README.md)에 따라 패치를 포함한 **게임 사본**을 만들고 Godot의 가져오기를 끝낸다. 이 폴더 안의 `patch`는 수종 3종만 담은 독립 확인용 사본이다. 통합판의 배치표와 계절 연결에는 키트 루트의 `patch`를 사용한다.

아래 명령은 키트 루트에서 실행한다. Linux Bash, Python 3, NumPy, Godot 4.7.2, GNU coreutils와 `cmp`가 필요하다. 게임 맵과 X11 화면을 띄우지 않고 검사한다. `game`은 가져오기를 마친 사본으로 바꾼다.

```bash
game=/path/to/saejae-review
out=$(mktemp -d)
bash generators/streamtrees/tools/rebuild.sh "$game" "$out/streamtrees"
```

[기준 파일 목록](check/files.sha256)은 모델 27개, 재질 4개와 셰이더 2개를 키트 루트의 `patch/`에서 찾는다. 검사는 키트와 게임 사본의 33개 경로, 재질과 계절 매개변수를 확인한다. `$out/streamtrees/baked`에 메시를 새로 만든 다음 Godot에서 배포 파일과 재생성 파일을 열어 표면, 재질 경로, 정점·법선·UV·색·인덱스 배열을 대조한다. `decoded.log`에 `27 models, 0 differences`가 나오면 통과다. 결과 폴더가 이미 있으면 다른 이름을 지정한다.

`ResourceSaver`가 생성하는 메타데이터로 인해 새 압축 파일의 SHA-256은 배포 파일과 다를 수 있다. 같은 모델인지 판단할 때는 디코딩한 배열을 비교한다. 해시만 점검하려면 키트 루트에서 `sha256sum --quiet -c generators/streamtrees/check/files.sha256`을 실행한다.

모델을 고쳐 일부 수종만 만들 때는 위의 `game`과 `out`을 그대로 두고 아래처럼 실행한다.

```bash
bash generators/streamtrees/tools/bake.sh "$game" "$out/edited-grove" willow
```

`zelkova`, `hornbeam`, `willow` 중 원하는 키를 적는다. 생략하면 모두 생성한다. `bake.sh`는 출력 경로의 같은 이름 파일을 덮어쓸 수 있으니 새 폴더를 권장한다.

### 선택 검사 · 사계절 모형 도판

X11, Pillow, ImageMagick 7이 필요하다. `qa/render.sh`는 게임 사본에 설치된 메시를 촬영한다. `qa/measure.py`의 마지막 경로는 촬영한 파일의 SHA-256을 확인할 기준 디렉터리다.

```bash
tools="$PWD/generators/streamtrees/qa"
bash "$tools/render.sh" "$game" "$out/frames"
python3 -B "$tools/measure.py" "$out/frames" "$game"
bash "$tools/plates.sh" "$out/frames" "$out"
```

새 수형을 보려면 별도 사본에 `edited-grove`의 내용을 같은 경로로 병합한 뒤 그 경로를 `game`에 지정한다. 전체 27개 모델이 있어야 도판 12장을 만들 수 있다.
