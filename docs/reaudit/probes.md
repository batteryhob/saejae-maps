# 전수 검수 범위와 예외

**대상**　[통합판 98a0bc9](https://github.com/batteryhob/saejae-maps/tree/98a0bc993502b436d6874dc610ca74a292fbc4cd) · Godot 4.7.2 · 고정 물리 입력 60Hz. 45개 실행 파일의 지문은 [공간 기록](space.json)에 있다. 검수 전용 스크립트와 문서만 추가했다. main의 이전판과 통합판은 공용 코드가 달라 별개로 판정한다.

## 전 맵을 검사한 단위

[새 실행 기록](technical.json) · [접지 대조](contact.json) · [전투터와 경로](arenas.json) · [판정으로 돌아가기](README.md)

|맵|바닥 이동|이음부·접근|벽 진입|전투터|전투터 지면 표본|
|---|---:|---:|---:|---:|---:|
|A|66|89|15|3|2,691|
|B|69|85|22|2|1,794|
|C|76|82|18|3|2,691|
|D|46|72|10|3|2,691|
|E|42|56|8|3|3,139|
|F|42|60|10|2|2,050|
|합계|341|444|83|16|15,056|

- 앞 세 열은 검사 행 수다. 왕복·여러 축·접근·실패해야 맞는 대조를 포함한다. 한 행이 독립된 길 하나이거나 적과 맞붙은 전투 한 번을 뜻하지 않는다. 구간 검사에서는 시작점에 캐릭터를 놓는다. 전체 통과는 별도 연속 입력으로 확인했다.
- A~C에서 20개 벽에 대한 진입 55행과 정상행 16행을 확인했다. D~F에서는 8개 벽에 대한 진입 28행과 정상행 21개를 확인했다. 정상행으로 정의하지 않은 막다른 턱이 있다. 모든 발디딤 조합을 시도한 기록은 아니다.
- A~C 지형·윗면과 잘못된 구조 93개, D~F 지면·윗면과 출구 직선, 양쪽 경사 표본, 타이틀 선택, 퀘스트 13개·무결성 41개·세이브 슬롯 89개 검사를 실행했다. 기존 56개 2스테이지 입력 파일은 형식과 맵 존재를 확인했다. 이번에 56개 모두를 다시 주행하지는 않았다.
- 처음 비교한 새 연속 주행은 [1스테이지 다섯 건](first.md)과 [2스테이지 두 건](second.md)이다. 2스테이지의 [기존 관문 왕복 대조 두 건](../spring/travel/cross.md)과 역방향·돌 수집 세 건은 같은 실행본에서 보존한 기록을 대조했다. 전투터 표에는 새 일곱 건과 뒤의 세 건을 썼다. 각 경로의 첫 실행에서 물리 프레임과 이벤트의 원본 해시를 확인했다. 저장 후 재개 구간은 전투터 표에 합치지 않았다.
- 전투터는 지형·접근·이탈·표적·교체 시험을 포함한다. 구간 진입이 실제 적의 공격, 지형에 따른 인간의 판단, 회피 피로를 대신할 수 없다. 경사 격자의 모든 좌표와 방향을 캐릭터로 한 번씩 통과한 검사는 아니다.

## 성공 표시만으로 놓치기 쉬운 사례

1. **A와 C의 공중 표본.** 감돌벼루 a_f16 역방향 9틱, 송곳니재 c_f21→c_f18 4틱이 잡혔다. 이동 입력 첫 틱부터 발생했다. 검사 배치 후 대기만 6틱에서 30틱으로 바꾸자 두 경우 모두 0틱이었다. 배치 직후의 영향을 분리했다. 원래 표본도 보존했다. 실제 달리기 중 낙하로 단정하지 않는다.
2. **F의 일방 낙차.** 합류 검사에서 접지가 없는 482틱 전부가 f_f11과 f_f1 사이에서 발생했다. 내려오는 50틱과 역방향 대조 432틱이다. 턱 직전 길은 왕복할 수 있다. [F의 방향별 검사](../spring/ground/f.md)를 참고한다. 실수로 뛰어내리는 문제는 초행자가 판단할 수 있는 정보로 다시 살핀다.
3. **교체 시험의 빈칸.** A~C는 원래 표현·시험 표현·원복의 입력 결과 지문이 같았다. D~F도 시험 뒤 원복됐다. E에는 수관 대역이 없었다. D·E에는 다리 연결을 지우지 않은 불량 대조가 적용되지 않았다. D 2곳, E 1곳, F 4곳은 기본 시점 관찰 대상에서 빠져 있었다. 추가 각도에서 광선이 통하는 경우와 사람이 알아보는 경우를 구분한다.
4. **경로 편중.** B의 두 번째 전투터와 C의 서쪽 전투터는 다섯 연속 입력에 들어오지 않았다. 개별 전투터의 지면·접근 검사는 실행했다. 이 두 지점은 아래의 추가 두 입력으로 접근을 따로 확인했다.

## 빠진 두 전투터 추가 주행

처음 비교한 열 경로의 첫 실행에서 전투터 14곳을 밟았다. [추가 두 경로](branches.json)를 더하면 **16/16곳에 실제 입력으로 진입**했다. 길을 알고 들어간 결과라 발견률은 미측정이다.

|표적|주행 조건|진입 결과|
|---|---|---|
|도래골 b_a2|gate-left의 b_f2 한 구간만 b_f3으로 바꾸고 타이틀부터 관문까지 입력|중심 최근접 수평 0.96m, 지정 바닥·반경 안 248틱, 관문 확인 34,552틱(9분 35.87초)|
|송곳니재 c_a3|BC 입구부터 기존 reward-recovery-c로 서쪽 갈림, 전투터, 벽, 곶감과 합류를 재생|최근접 4.06m, 지정 바닥·반경 안 479틱, c_loot2 수집. 761.87m의 지역 탐험이며 관문행이 아니다|

```sh
out=$(mktemp -d)
python3 -B tests/reaudit/branches.py --out "$out" >"$out/branches.json"
```

## 재현

저장소 루트에서 각 명령의 종료값을 확인한다. 기술 수집기는 완료된 외부 폴더의 로그와 보존한 실행본을 요구한다.

```sh
set -e
out=$(mktemp -d)
export TMPDIR="$out"
python3 -B tests/check.py >"$out/check.py.log"
python3 -B tests/network.py >"$out/network.py.log"
python3 -B tests/network.py slope >"$out/slope.log"
python3 -B tests/handoff/probe.py --source . --out "$out/handoff" --fields a b c
python3 -B tests/spring/qa-contract/run.py >"$out/run.py.log"
python3 -B tests/spring/qa-travel/suite.py --check >"$out/suite.py.log"
python3 -B tests/spring/qa-ground/run.py --out "$out/spring-ground"
python3 -B tests/reaudit/collect.py "$out" >"$out/technical.json"
python3 -B tests/reaudit/contact.py >"$out/contact.json"
```

[공간](space.md) · [전반 주행](first.md) · [후반 주행](second.md) · [보관 경로 재생](../../tests/spring/qa-travel/README.md)

[전투터 대조 도구](../../tests/reaudit/arenas.py)에 gate-left, gate-right, high-left, round-trip, stones-loop, first-main, first-walk, stack-0, stack-3, reverse의 실행 폴더 10개를 넘긴다. 순서는 무관하다. 보관된 해시와 새 원본을 혼합하지 않는다. 재실행 시에는 새 요약 JSON 경로를 각각 `--first`, `--second`, `--cross`에 지정한다. 원본 물리 로그는 용량 때문에 저장소에 넣지 않는다.

[검수 도구](../../.agents/skills/saejae-level-review/SKILL.md)에서 현재 판정은 `status`가 종료값 2로 보류를 반환해야 한다. 종전 기술 봉인은 [이전 기록](../evidence/history/README.md)에 보관한다. 현재 승인 파일은 생성하지 않았다.

전체 자료 묶음의 변경 여부와 두 보류 판정을 확인할 때는 아래 명령을 실행한다. `--grid`를 빼면 보존한 측정치를 사용한다. 이 명령은 현재 보류판의 회귀 시험이다. 다음 후보는 새 결과 폴더와 판정표로 시작한다.

```sh
python3 -B tests/reaudit/check.py --grid
```
