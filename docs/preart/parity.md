# 기본 장면 비교 검사 (`tests/handoff/parity.gd`)

**판정: 고침.** D를 잘못 떨어뜨리던 G·H·I 목록을 없앴다. 이제 `maps/<맵>_water.gd`가 있는 맵은 물이 있어야 통과한다. A·F도 계획 파일이 들어오면 검사를 고치지 않아도 그렇게 판정한다. 최종 검사는 A와 D에서만 돌렸고, 15개 전체는 통합 때 돌린다.

## 바꾼 것

- **물이 있어야 하는 맵.** 이름 목록 대신 `blockout.gd`와 같은 계획 파일 기준을 쓴다.
- **빈 메시.** 메시가 없거나 면이 없으면 실패다. 물뿐 아니라 모든 메시에 적용한다.
- **여는 맵.** 기본값이 A~I에서 `Journey.STAGES`의 15개로 늘었다. 출력 경로 뒤에 `a d`처럼 적으면 그 맵만 연다.
- 나머지 판정, 종료값, JSON 형식, 지문 계산은 그대로다. 런타임과 맵은 고치지 않았다.

## 결과

'한 줄 수정'은 [swap.md](swap.md)의 '통합 때 볼 것' 1번이 제안한 수정이다. 빈 메시를 통과시키므로 쓰지 않았다.

|시험한 프로젝트|고치기 전|한 줄 수정|새 검사|
|---|---|---|---|
|A 그대로 (물 없음)|통과|-|통과|
|D 그대로 (수면 꼭짓점 7,545개)|**실패, 오탐**|-|통과|
|A에 1스테이지 담당의 계획 초안을 넣음|-|-|통과. 물이 있는 맵으로 판정|
|D에서 계획을 뺌|-|-|통과. 물이 없는 맵으로 판정|
|D 불량: 빈 계획이라 메시가 없음|-|**통과**|실패|
|D 불량: 표면 0개|-|**통과**|실패|
|D 불량: 꼭짓점 2개, 면 0개|-|**통과**|실패|

[이전 기록](../cleanup/geometry.json)과 견주면 A는 JSON이 모두 같다. D는 `ids`와 `snapshot`만 같고 `meshes`, `physics`, `transforms` 지문이 다르다. 계획을 뺀 D는 이전 기록과 모두 같으므로 차이는 수면 메시 하나에서 온다.

## 재현

```sh
# 저장소 루트. 통과하면 종료값 0과 JSON, 실패하면 종료값 3과 이유가 나온다
out=$(mktemp -d)
HOME="$out" XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache" \
  LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=1 xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp' \
  godot --audio-driver Dummy --rendering-method gl_compatibility --fixed-fps 60 \
  --path . --script "$PWD/tests/handoff/parity.gd" -- "$out/maps.json" a d   # a d를 빼면 15개 전체
```

고치기 전 검사, 사본을 만드는 `work/fixtures.sh`, 전체 실행 `work/batch.sh`, 원시 기록 `logs/`는 `/workspace/scratch/preart15/parity/`에 있다.

## 남은 것

- **J~O는 이 검사로 연 적이 없다.** 소스의 메시와 충돌 종류는 모두 검사가 아는 것이지만 실행으로 확인하지 않았다. 이전 기록도 없다.
- A에 계획이 들어오면 A의 지문도 이전 기록과 달라진다. 초안에서는 `snapshot`만 같았다.
- 수면이 계획한 구간을 모두 덮는지는 보지 않는다.
