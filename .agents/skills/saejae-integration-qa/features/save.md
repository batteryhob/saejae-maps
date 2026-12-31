# 기도굴 저장 후 다리를 건너 귀환

## Sub-features

[bridge-save 계획](../../../../tests/plans/bridge-save.json)의 두 프로세스가 같은 임시 저장소를 사용한다. [입력 드라이버](../../../../tests/transit.gd)의 `_boot`는 메뉴 입력, 디스크 기록, 실제 도착과 기도 신호를 관찰한다. [재생기](../../../../tests/play.py)는 계획과 복사한 소스의 해시를 남긴다.

## How to get to it (user POV)

타이틀에서 새로 시작한다. A의 출발지에서 a_f1, a_f3을 지나 a_l1을 역방향으로 건넌다. a_f8에서 산길을 따라 a_f25 기도 지점에 도착해 상호작용한다. 종료 후 이어하기를 눌러 같은 기도 지점인지 확인한다. 반대로 다리를 건너 출발지까지 걷는다.

## Driving it with Godot

```bash
python3 "$qa" replay "$run" tests/plans/bridge-save.json
```

`REPLAY PASS 2`와 `evidence/replay-*/*-saejae/results.json`을 확인한다. 두 단계의 `engine_exit`가 0, `engine_error`가 false, `error`가 빈 문자열이어야 한다. 첫 단계의 `saves`에 `a_prayer`가 있어야 한다. 둘째 단계 첫 assert는 A·a_prayer·저장 있음·빈손·쌓은 돌 0개다. 마지막 착지 위치도 대조한다. `000-new` 및 `001-resume`의 `events.jsonl`과 `frames.jsonl`에서 저장 직전과 재입장 직후, 다시 건너는 틱을 묶어 제시한다.

## Gotchas

재생기가 `saved` 신호와 `save_check`에서 읽은 기도 지점, 보고서의 `saves`를 순서대로 대조한다. 이어하기의 `resume_check`와 각 입력의 시작·끝, `frames.jsonl`의 1부터 마지막까지 모든 틱도 필요하다. 중간 기록이 잘렸다면 마지막 장면만으로 판정하지 않는다.

두 단계는 한 계획으로 묶는다. 독립된 두 번의 drive에는 공유 저장이 없다. `start=map`은 메뉴와 저장을 우회한다. 기도와 돌 쌓기 신호를 혼동하지 않는다. 이 계획에서 운반과 기단 복원은 검증되지 않으므로 [성황당과 기도굴](../../saejae-landmarks/features/prayer.md)도 개별 검사한다. 첫 실패에서 중단되면 완료한 구간과 미실행 구간을 나누고 마지막 정상 입력부터 추적한다.
