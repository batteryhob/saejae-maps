# 기도굴 저장 후 다리를 건너 귀환

## Sub-features

[bridge-save 계획](../../../../tests/plans/bridge-save.json)의 두 프로세스가 같은 임시 저장소를 사용한다. [입력 드라이버](../../../../tests/transit.gd)의 `_boot`는 메뉴 입력, 디스크 기록, 실제 도착과 기도 신호를 관찰한다. [재생기](../../../../tests/play.py)는 계획과 복사한 소스의 해시를 남긴다.

[막힌 기도](../../../../tests/highpass/contract/fault.gd)는 디스크가 차서 임시 저장이 잘린 경우다. [Journey](../../../../src/journey.gd)의 `_write`가 다시 읽어 대조하므로 확정한 저장은 남아야 한다.

## How to get to it (user POV)

타이틀에서 새로 시작한다. A의 출발지에서 a_f1, a_f3을 지나 a_l1을 역방향으로 건넌다. a_f8에서 산길을 따라 a_f25 기도 지점에 도착해 상호작용한다. 종료 후 이어하기를 눌러 같은 기도 지점인지 확인한다. 반대로 다리를 건너 출발지까지 걷는다.

디스크에 자리가 없을 때 다시 기도하면 "기도가 닿지 않았다. 저장하지 못했다."가 뜬다. 이어하기는 앞선 기도에서 열리고, 자리가 나면 다음 기도는 저장된다.

## Driving it with Godot

```bash
python3 "$qa" replay "$run" tests/plans/bridge-save.json
python3 "$qa" drive "$run" tests/highpass/contract/fault.gd
```

`REPLAY PASS 2`와 `evidence/replay-*/*-saejae/results.json`을 확인한다. 두 단계의 `engine_exit`가 0, `engine_error`가 false, `error`가 빈 문자열이어야 한다. 첫 단계의 `saves`에 `a_prayer`가 있어야 한다. 둘째 단계 첫 assert는 A·a_prayer·저장 있음·빈손·쌓은 돌 0개다. 마지막 착지 위치도 대조한다. `000-new` 및 `001-resume`의 `events.jsonl`과 `frames.jsonl`에서 저장 직전과 재입장 직후, 다시 건너는 틱을 묶어 제시한다.

막힌 기도는 LOG 경로의 `godot.log`에서 `HIGHPASS checks=4 failures=0`을 확인한다. 파일 크기 한도 4 KB를 건 자식 프로세스가 A에서 작은 저장을 확정하고 B에서 두 번 기도한다. 약 5 KB는 파일을 닫으며 버퍼를 비울 때, 약 14 KB는 쓰는 도중에 막힌다. 두 번 모두 확정 파일과 이어할 기도굴이 그대로이고, `saved` 없이 실패를 알려야 한다. 그다음 부모가 한도 없이 14 KB를 저장하고 임시 파일이 남지 않는지 본다.

## Gotchas

재생기가 `saved` 신호와 `save_check`에서 읽은 기도 지점, 보고서의 `saves`를 순서대로 대조한다. 이어하기의 `resume_check`와 각 입력의 시작·끝, `frames.jsonl`의 1부터 마지막까지 모든 틱도 필요하다. 중간 기록이 잘렸다면 마지막 장면만으로 판정하지 않는다.

두 단계는 한 계획으로 묶는다. 독립된 두 번의 drive에는 공유 저장이 없다. `start=map`은 메뉴와 저장을 우회한다. 기도와 돌 쌓기 신호를 혼동하지 않는다. 이 계획에서 운반과 기단 복원은 검증되지 않으므로 [성황당과 기도굴](../../saejae-landmarks/features/prayer.md)도 개별 검사한다. 첫 실패에서 중단되면 완료한 구간과 미실행 구간을 나누고 마지막 정상 입력부터 추적한다.

막힌 기도에는 bash가 필요하다. 검증기에는 이 검사의 완주 판정이 없으므로 항목 수 4를 직접 본다. 자식의 오류 두 줄은 예정된 것이라 실패했을 때만 로그에 나온다. 맵을 열지 않고 쓰기 한도로 대신한 시험이라 HUD에 뜬 안내, 실제로 꽉 찬 디스크, 쓰는 도중의 전원 차단은 입증하지 않는다. 이름을 바꾸는 단계의 실패도 다루지 않는다. Windows에서 기존 저장을 교체하다 실패하는 경우는 감수만 했으며 이전 저장이 남는다고 보장하지 않는다.

이 검사는 부모와 `--limited` 모두 `user://s1.json`이나 `s1.json.tmp`가 있으면 아무것도 쓰지 않고 `checks=1 failures=1`, 종료값 1로 끝난다. `drive`는 매번 새 프로필을 쓰므로 이 보호를 거치지 않는다. 보호를 고쳤으면 임시 프로필에 표본 파일을 하나씩 두고 두 방식으로 직접 실행해 표본의 해시가 그대로인지 본다. 내려놓은 돌의 높이와 저장값은 [맵 재진입](transition.md)에서 본다.
