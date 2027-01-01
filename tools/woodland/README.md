# 성목 배치와 보행 검수

> [계절별 15맵과 현재 검수](../../docs/seasons/README.md)에서 시작한다. 이 문서의 6맵 이식표·음영·채색 18개는 계절 연출이 들어간 판 기준이다. [최초 통합본](../../docs/nature/README.md)을 대조할 때는 `--reference tools/woodland/audit/assets-d6de672.json`을 쓴다. 옛 촬영본을 비교할 때는 `--reference tools/woodland/audit/assets-324fe9e.json`을 지정한다.

저장소 최상위에서 실행한다. 아래 검사는 Godot 4.7.2, Python 3.10 이상을 사용한다. 결과물을 다시 만들 때는 프로젝트 밖의 새 폴더를 지정한다.

## 실행본과 검수본 확인

```sh
python3 tools/woodland/placement/compare_art.py .
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script "$PWD/tools/woodland/audit/forest_test.gd"
godot --headless --path . --fixed-fps 60 --script "$PWD/tools/woodland/audit/updated.gd"
```

첫 명령은 맵별 이식표, 접지 음영, 수관 아래 채색 파일 18개를 [촬영 기준](audit/assets.json)과 대조한다. 다음 두 스크립트는 타일을 오갈 때의 거리별 모델 전환과 실제 14개 촬영 구간에서의 나무별 전환을 검사한다.

[검수본 생성](review/README.md)을 마친 뒤 다음 명령으로 A~F 14곳의 보행과 시점, 게임의 밤빛·새벽빛과 봄꽃, 나무 표시를 확인한다. 마지막 행은 `PASSED 14`다.

```sh
godot --headless --path ../saejae-review --fixed-fps 60 --script "$PWD/tools/woodland/audit/validate.gd"
```

[성목 배치 재생성과 간섭 검사](placement/README.md) · [나무의 줄기와 가지](trees/README.md) · [3번과 4번 수형](habits/README.md) · [보행 영상 재촬영](capture/README.md) · [촬영 위치와 조작](review/사용법.md)

## 먼 나무의 뿌리

먼 나무(거리 2)의 뿌리는 [`far_roots.gd`](far_roots.gd)가 중간 나무(거리 1)에서 옮긴 것이다. 줄기나 뿌리를 고쳤으면 그 수형을 짓는 도구로 프로젝트의 사본에 세 거리를 다시 굽는다. 수형 0~2는 [`trees/build.py`](trees/build.py), 3과 4는 [`habits/build.py`](habits/README.md)가 맡는다. 둘 다 먼 나무를 뿌리 없이 새로 구운 다음 `far_roots.gd`까지 돌린다. 확인한 뒤 고친 수형의 `.res`를 세 거리 함께 `art/shared/plants`와 `art/d/birch`로 옮긴다. 비탈에 앉히는 일은 [밑동 셰이더](../../art/shared/shaders/rooting.gdshaderinc)가 하므로 [접지 전수 검사](audit/small_trees.md)로 확인한다.

```sh
python3 -B tools/woodland/trees/build.py --out /tmp/trees --into ../saejae-review pine oak         # 수형 0~2. 수종으로 고른다
python3 -B tools/woodland/habits/build.py --out /tmp/habits --into ../saejae-review pine_3 oak_4   # 수형 3과 4. 이름으로 고른다
```

먼 나무를 옛 커밋(e60614b)의 파일로 되돌리지 않는다. 거기에는 옛 수형 0~2만 있다. 새로 지은 가까운 나무, 중간 나무와 가지가 어긋나는데 `far_roots.gd`는 이를 잡지 못하고 그대로 저장한다.

`far_roots.gd`만 고쳤을 때는 아래처럼 따로 돌린다. 달려 있던 뿌리를 걷고 새로 단다. 저장할 때마다 법선이 조금씩 어긋나므로 거듭 돌려야 하면 위 도구로 먼 나무부터 새로 굽는다.

```sh
godot --headless --path ../saejae-review --script "$PWD/tools/woodland/far_roots.gd"                   # 모든 수형
godot --headless --path ../saejae-review --script "$PWD/tools/woodland/far_roots.gd" -- pine_3 oak_4   # 적은 수형만
```

수형의 수는 있는 파일에서 센다. 수종마다 0번부터 가장 큰 번호까지 세 거리 가운데 하나라도 없으면 빠진 파일을 적고 아무것도 저장하지 않은 채 1로 끝난다. 크기를 재는 [`dimensions.gd`](placement/dimensions.gd)도 먼저 같은 검사를 한다.

## 최초 여섯 맵 배치의 기록

아래 수치와 화면은 계절별 재식재 전 기록이다. [현재 식재 결과](../../docs/seasons/README.md)에서는 산불이 지나간 뒤의 생목과 별도 관목까지 구별한다.

큰 나무부터 군락의 중심을 정하고, 각 중심 주변에 방향과 폭이 다른 타원형 범위를 설정했다. 기존 수종과 수형을 유지하면서 등간격인 줄기의 일부를 옮기고 그 사이를 비웠다. 옮긴 나무의 지형·수변·시야·돌 간섭과 이웃 간격을 확인했다. 4번 맵은 첫 배치에서 군락에 속하는 나무가 줄어 좁은 계곡에서 후보를 한 번 더 골랐다.

|맵|성목|이동|거의 일렬인 가운데 나무|5m 안에 이웃이 둘 이상인 나무|성목에서 6m 넘게 떨어진 표본|
|---|---:|---:|---:|---:|---:|
|감돌벼루|737|196|147 → 61|195 → 237|2,859 → 3,040|
|도래골|739|159|100 → 43|107 → 136|4,310 → 4,418|
|송곳니재|1,713|500|605 → 325|538 → 608|1,823 → 1,986|
|너럭여울|2,895|563|1,696 → 1,434|2,194 → 2,215|403 → 411|
|겹굽이벼랑|1,211|358|527 → 314|459 → 514|841 → 995|
|감투바위재|1,423|414|574 → 392|626 → 656|4,142 → 4,170|
|합계|8,718|2,190|3,649 → 2,569|4,119 → 4,366|14,378 → 15,020|

[배치 기준값](audit/layout.json)과 [모델 대조 결과](audit/summary.json)는 이번 지형에 한정된다. 마지막 열은 식재 가능 격자 지점 96,111개에서 센 수치다. 길이 달라지면 과거 검수본의 좌표, 조명, 이동 경로와 합격 수치를 그대로 적용하지 않는다.

## 화면에서 남은 검수 지점

- 00:56 너럭여울에서 물 건너 곧은 길을 따라 나무가 가로수처럼 보이는지 확인한다.
- 01:36 감투바위재 벚나무 오른쪽은 절벽 쪽 시야가 트여 있지만 풀 경계가 드러난다. [지형 표본 검사](audit/ledge.gd)는 후보만 판정한다. 실제 나무 간격과 돌 간섭은 별도 확인이 필요하다.
- 상세도 전환 검사는 카메라 밖 나무도 포함한다. 한 프레임 최대 전환은 37그루에서 4그루로 줄었다. 가까운 모델의 수가 늘었으므로 대상 GPU에서 프레임 시간과 메모리 예산을 따로 확인한다.
