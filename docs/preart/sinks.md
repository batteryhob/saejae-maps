# 공통 수계: 지도 안에서 스미는 물 (`sinks`)

`game/src/geo/water.gd` 515행 한 줄을 반영했다. 파일은 검증에 쓴 `first/cand`의 것과 바이트까지 같다(sha256 `60e1a3c7…`, 반영 전 `f7bd160c…`). Godot은 새로 돌리지 않았고, 아래 수치는 `first/logs`의 기록이다.

**쓰는 법**

- `maps/<맵>_water.gd`의 `PLAN`에 `"sinks": ["a_f28"]`처럼 구간 id를 적는다. 그 구간은 맵 경계까지 늘어나지 않고 설계선의 마지막 점에서 끝난다.
- 강의 마지막 구간이고 `into`가 `""`일 때만 듣는다. 다른 구간이나 없는 id를 적으면 경고 없이 무시된다.
- `rivers()`의 `into`는 스미는 물도 맵 밖으로 나가는 물과 똑같이 `""`다. 둘을 가르려면 계획의 `sinks`를 본다.
- `sinks`가 없으면 조건이 예전과 같다. 지금 `game/maps`의 D·G·H·I·J 계획에는 `sinks`가 없다.

**시험 결과**

- D·G·H·I·J: 반영 전후의 단면·낙차·이름 있는 자리·지면 격자 파일 10쌍(`same-base-*`, `same-cand-*`)을 `cmp`로 다시 대조했고 모두 같다. 시험에 쓴 자료와 계획도 지금 공유본과 같다. 재현은 `first/work/patch-same.sh`.
- A, 줄을 넣기 전후 초안(`a-draft1`, `a-draft2`): 폭포 낙차 −233.79 m가 −0.11 m로, 물길 총길이 870.04 m가 628.60 m로 바뀌었다. `a_f29`의 마른 표본 6개가 남아 **둘 다 실패**다.
- A, 자료까지 고친 초안(`a-draft4`): 낙차 24.18 m, 마른 표본 0, 종료값 0. **이 줄만으로는 통과하지 않으며** `first/cand`의 `a_data.gd`와 `a_water.gd`가 함께 들어가야 한다. 둘은 A 담당 몫이고 아직 공유본에 없다.
- A 재현: `first/cand`에서 `godot --headless --path . --script res://tests/hydro/continuity.gd -- <결과.json> a --raw`
