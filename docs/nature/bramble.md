# 축소 성목 관목 제거와 재발 차단

D 폭포에서 성목을 줄이고 밑동을 묻어 관목처럼 쓰던 25그루와 그 코드를 모두 지웠다. 폭포 둘레의 돌, 풀, 나무, 물가는 하나도 움직이지 않았다. 줄인 성목(`edge`의 `young`)을 만들거나 되살리던 식재 도구도 고쳐, 이제 `young`은 늘 빈 배열로 나온다. 새 관목은 심지 않았다. thicket 담당의 `tools/woodland/shrubs/spots.json`에 지운 25곳과 `young` 1,067곳이 빠짐없이 들어 있다.

![D 폭포 전후](checks/bramble-fall.jpg)

왼쪽이 고치기 전, 오른쪽이 고친 뒤다. 위에서부터 벽 발치, 소 곁, 풀밭이다.

## 근거

- 사용자 결정은 관목을 독립 에셋으로 만들고, 성목을 줄이거나 밑동을 묻어 쓰지 않는 것이다(`brief.md` 15행).
- 원화 10(폭포)과 9(초록)를 직접 열어 보았다. 낮은 관목은 땅에서 가는 줄기가 여럿 올라와 잎과 꽃이 성기게 달린다. 작은 나무는 줄기가 드러난다. 밑동을 묻은 둥근 수관은 없다.
- 고치기 전 `foot.gd`의 `SHRUBS` 13개와 `BRUSH` 12개는 느티나무와 서어나무의 먼 거리용 모델을 0.10~0.30배로 줄인 것이었다.

## D 폭포

맵 전체를 열어 실제로 그려진 개체의 모델과 변환을 전후로 모두 적어 견줬다.

|항목|전|후|
|---|---:|---:|
|가짜 관목|25|0|
|그리는 묶음|2,431|2,425|
|발치의 돌, 벽 새김, 풀|18, 26, 2,801|18, 26, 2,801|

남은 2,425묶음은 순서와 값이 모두 같고, 삼각형은 18,912개 줄었다. 가짜 관목은 난수를 쓰지 않았고 다른 배치가 읽는 자리표에도 없었으므로, 지워도 뒤의 배치가 밀리지 않는다. 화면에서도 가짜 관목만 사라졌고, 그 뒤에 가려졌던 돌이 드러난다. 뜬 돌이나 빈 얼룩은 없다.

## 식재 도구

|도구|맵|전|지금|시험|
|---|---|---|---|---|
|`j_o/plan.gd`, `scenes.gd`|J~O|성목 곁에 0.42~0.58배 나무를 세웠다|같은 자리를 빈 곳으로 남긴다|K를 끝까지 만들었다. 배포본에서 `young` 88그루만 빠지고 성목 229, 돌 701, 풀 751이 순서까지 같다|
|`summer/plan.gd`|G~I|성목 곁에 0.35~0.58배 나무를 세웠다|세우지 않는다|G를 끝까지 만들었다. 성목 854, `young` 0, 부딪힘 0|
|`placement/refit/refit.py`|A·B·C·F, G~I|옛 원본의 `young`을 되살렸다|비우고 시작한다|G에서 117그루를 비웠다. 성목 778, 돌 3,061, 풀 1,532는 그대로다|
|`placement/run.py`|A~F|입력의 `young`을 그대로 넘겼다|비우고 시작한다|A만 돌렸다. 마지막 검사에서 멈췄다. 아래 한계에 적었다|

- `summer/fit.py`(G~O 공용)는 `young`에 값이 있으면 멈춘다. 옛 행 하나를 넣어 확인했다.
- `j_o/build.py --check`는 `young`이 남은 배포본 K를 막고, 아래 `drop_young()`으로 비운 K는 통과시켰다.
- `placement/young.py`의 `drop_young()`은 `young`을 비우면서 그 나무를 옮기거나 기울이던 `groves`, `clearance`의 행도 지운다. 기준본 15맵에서 1,067그루를 비웠고 다른 행은 그대로였다.
- reed 담당의 새 `dense.gd`는 `plan.gd`를 물려받는다. 함수의 인자를 그대로 두었고, 새 `plan.gd` 위에서 오류 없이 해석된다.

## 바뀐 파일

|파일|sha256|
|---|---|
|`art/d/fall/foot.gd`|`7879a4698b1e`|
|`tools/woodland/placement/young.py` (새 파일)|`54dcffa29b32`|
|`tools/woodland/placement/run.py`|`04560920b01e`|
|`tools/woodland/placement/fit/summary.py`|`bb0e22edf373`|
|`tools/woodland/placement/refit/refit.py`, `audit.gd`|`10b24d43dd58`, `a862492af0d1`|
|`tools/woodland/summer/plan.gd`, `fit.py`, `bake.py`|`b184c84d122a`, `553c3f779d98`, `d6d3e3ef0648`|
|`tools/woodland/j_o/plan.gd`, `scenes.gd`, `build.py`|`ffa9ab2b4f2a`, `741dac802624`, `cab1f745a60e`|
|`placement`, `placement/refit`, `summer`, `j_o`의 `README.md`|규칙과 달라진 결과를 적었다|

처음 지시에는 `tools/woodland/placement/`만 있었다. `young`을 실제로 만드는 코드는 `summer/`와 `j_o/`에 있어, 나중 지시의 "기존 edge young 생성 도구 재발 차단"에 따라 두 폴더도 고쳤다.

## 재현

`nature/`에서 실행한다.

```sh
# 남은 축소 성목의 자리. d/fall은 나오지 않아야 한다
python3 .agents/skills/saejae-level-review/scripts/vegetation.py abc def ghi jkl mno | grep -A20 old_shrub_sources

# K를 원본 밖에 다시 만든다. 기준본의 맵에서는 마지막 줄이 BUILT k COUNT 229 687 701 28이다
python3 tools/woodland/j_o/build.py --out ../jo k
```

D의 전후 대조는 `/workspace/scratch/season15/bramble/work/`의 `dump.gd`와 `compare_d.py`, 장부의 행 대조는 `reproduce.py`, 촬영은 `shots.sh`로 했다. `dump.gd`는 `xvfb-run`으로 실제 렌더러를 띄워 돌린다. `--headless`에서는 개체의 변환이 모두 기본값으로 나온다.

## 한계와 넘기는 것

- **공유본의 `young`은 13맵에 904행이 남아 있다**(12월 30일 00:20). J와 M은 비었고, 비운 나무를 가리키는 행도 남지 않았다. 나머지는 green(A~I)과 reed(J~O) 담당의 새 도구가 비우고 음영도 다시 굽는다. 통합한 뒤 `bramble/work/stale_rows.py`로 맵마다 남은 수를 볼 수 있다.
- **J~O의 새 숲은 reed의 `dense.py`가 만든다.** `j_o/build.py --publish`를 돌리면 채우기 전의 숲으로 되돌아간다. 이미 든 결과를 검사할 때는 `--check`를 쓴다.
- **`run.py`는 지금의 A에서 끝까지 통과하지 않는다.** `young`이 아닌 소나무 한 그루(93.3, −158.6)가 마지막 검사에서 부딪힌다. 나무를 옮기기 전 자료에서도 같은 줄이 나온다. 고치기 전 도구로 대조하지는 않았다. B~F는 돌리지 않았다.
- **M의 배포본은 고치기 전 도구로도 다시 나오지 않는다.** 고친 도구의 후보는 고치기 전 도구의 후보에서 `young` 47그루만 빠지고 나머지가 같다. 후보 단계까지만 확인했다.
- H·I·J·L·N·O는 고친 도구로 돌리지 않았다.
- 기준본에 키가 4 m에 못 미치는 성목이 143그루 있다(A30 B16 C53 D25 E3 F6 M2 N5 O3, 자작이 102그루). green과 reed의 새 도구가 되돌리는 중이라 손대지 않았다. 자리는 `bramble/out/small_adults.json`에 있다. `j_o/scenes.gd`의 능선 소나무 `dwarf`는 0.42~0.66배 그대로다.
- `art/WOODLAND.md` 18행과 `docs/nature/plant.md`, `replant.md`는 아직 어린나무를 설명한다. 문서를 통합할 때 고쳐야 한다.
