# 공통 검수 도구의 거짓 통과 보완

**두 문제 모두 고치고 Godot에서 확인했다.** 바꾼 파일은 `tests/reaudit/first/check.py`와 `tests/winter/winter.gd`뿐이다. 판정은 더 엄격해졌고 완화한 조건은 없다.

|도구|수정 전|수정 후|
|---|---|---|
|`first/check.py`|단독 실행하면 `No module named 'play'`, 종료 1. 경로를 하나도 돌리지 못했다|다섯 경로를 끝까지 돌고 종료 0|
|`winter.gd`의 `way`|바람벽 구 입력이 23.61 m 추락하고도 종료 0|추락한 순간 실패, 종료 1. 보정 입력은 종료 0|

Godot 4.7.2 헤드리스, 60 Hz, 패드 입력이다. 다른 담당이 맵을 고치는 중이라 `docs/highpass/space.json`의 75개 해시와 같은 사본을 따로 두고 시험했다. 바람벽 두 입력은 최종 도구로 공유본에서도 돌렸고 결과가 같다. 나머지 `way` 시험은 최종본과 주석 한 줄만 다른 판으로 돌렸다.

## 1. first/check.py

`runpy.run_path`는 불러온 파일의 폴더를 모듈 경로에 넣지 않는다. 그래서 `review.py`의 `import play`가 실패했다. 재생기 폴더를 경로에 넣는 한 줄을 더했다. `second/check.py`가 이미 쓰는 방법이다.

|경로|틱|거리|
|---|---:|---:|
|gate-left|34,205|2,828.01 m|
|gate-right|34,615|2,878.71 m|
|high-left|40,124|2,702.72 m|
|round-trip|39,827|3,817.53 m|
|stones-loop|62,556|5,107.40 m|

다섯 경로의 프레임 SHA-256이 [최종 기록](../final/gate1.json)과 모두 같다. 같은 기록을 `--runs`로 다시 검사한 출력도 바이트까지 같다. `test_overlap.py` 2건도 통과한다.

## 2. winter.gd의 way

p14(136 m)에서 p9(141 m)로 옆걸음하다 턱 위를 지나쳤다. 계속 오르다 5,102틱, 높이 165.17 m에서 기력이 다해 떨어졌는데 하필 목표인 p9에 내려섰다. `way`는 땅에 섰는지와 높이(±1.6 m)만 봤으므로 오른 것으로 적었다.

이제 `way`가 도는 동안 다음을 실패로 본다. 다른 명령에는 적용하지 않는다.

- 벽에 붙어 있다가 공중으로 나온 경우. 떨어진 높이는 따지지 않는다.
- 디딘 곳에서 0.5 m 넘게 떨어진 경우. `tests/reaudit/detours/metrics.py`가 낙차로 세는 값이다.

공중 틱을 모두 금지하는 방법은 쓰지 않았다. 턱에서 벽으로 옮겨 붙으며 1틱, 3 cm 뜨는 정상 동작까지 막는다. 높이 허용치를 줄여도 목표 턱에 떨어진 경우는 거르지 못한다.

|입력|수정 전|수정 후|
|---|---|---|
|[바람벽 구 입력](../highpass/qa/o_w4-2-before.json)|통과|**실패.** 5,102틱, `lost the wall during way`, 기력 0|
|[바람벽 보정 입력](../highpass/qa/o_w4-2.json)|통과|**통과.** 보관 지문과 같음|
|바위에서 걸어 나가 4.42 m 떨어진 뒤 오르기(반례 A)|통과|**실패.** 0.57 m에서 중단|
|`way` → 의도적 `plunge` → `way`(보존 B)|통과|통과. 18.8 m 추락과 복귀, 기록이 바이트까지 같음|
|[O 12개 갈래](../highpass/qa/o-stand-12.json)|통과|통과. 12건 모두 보관 지문과 같음|
|[감는 벽](../highpass/qa/o_w2-1-before.json) · [문봉 남벽](../highpass/qa/o_w10-2-before.json) 구 입력|실패|실패. 감는 벽은 첫 추락(4,225틱)에서 바로 멈춘다|

M의 18개 갈래는 수정 전 도구로만 돌렸다. 그 프레임에 같은 규칙을 적용하면 걸리는 갈래가 없고 `way` 도중 공중 틱도 0이다.

## 재현

저장소 루트에서 차례로 실행한다.

```sh
out="$(mktemp -d)"
python3 -B tests/reaudit/first/check.py --out "$out/first" > "$out/first.json"   # 종료 0
way() { python3 -B tests/winter/run.py "$1" --stage 5 --pad --partial --out "$out"; echo "종료 $?"; }
way docs/highpass/qa/o_w4-2-before.json   # 종료 1
way docs/highpass/qa/o_w4-2.json          # 종료 0
way docs/highpass/qa/o-stand-12.json      # 종료 0
```

반례 A(종료 1)와 보존 B(종료 0)는 아래 `steps`를 `{"runs": [{"name": "t", "start": "map", "map": "o", "entry": "NO", "steps": …}]}`에 넣는다.

```json
[{"op": "stand", "at": [202, 250.6, 30]}, {"op": "way", "wall": "o_w6", "way": 0}]
[{"op": "stand", "wall": "o_w6", "way": 0}, {"op": "way", "wall": "o_w6", "way": 0}, {"op": "stand", "at": [251.3, 11, 240.5]}, {"op": "plunge", "way": [1, 0]}, {"op": "stand", "wall": "o_w6", "way": 1}, {"op": "way", "wall": "o_w6", "way": 1}]
```

수정 전 두 파일, 실행 로그, 원시 기록은 저장소 밖 `scratch/preart15/audit`의 `orig`, `evidence`, `runs.tar.xz`에 있다.

## 담당 밖이라 남긴 것

1. **공통 `climb` 재생은 같은 추락을 아직 통과시킨다.** 바람벽 구 입력을 `climb`으로 바꿔 돌리면 23.61 m 떨어지고도 재생과 `review.py`가 모두 종료 0이다. `review.py`는 `slipped: ["stamina"]`를 적기만 한다. 이를 거르는 것은 `first/check.py`와 `second/check.py`뿐이다. `docs`에 보관된 등반 요약 175건은 `slipped`가 모두 비어 있어 숨은 사례는 찾지 못했다. 고친다면 `tests/spring/qa-travel/review.py`의 `wall_samples`에서 기력 소진을 실패로 두는 방법이 가장 작다.
2. **`tests/reaudit/branches.py:24`와 `tests/reaudit/detours/run.py:233`도 같은 import 오류가 난다.** 두 스크립트의 폴더 조건에서 `review.py`를 불러 확인했고 전체 실행은 하지 않았다. 같은 한 줄로 풀린다.
3. **`way`는 옆으로 빗나가 다른 턱에 선 경우를 따로 거르지 않는다.** 이번에 확인한 쉼터 122곳은 모두 목표 턱 안이다.
4. `docs/highpass/verification.md`의 "종료값과 마지막 높이만 보면 바람벽의 추락이 누락된다"는 수정 전 도구에 관한 설명이다.
