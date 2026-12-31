# J~O의 재현 절차와 재작업 근거

[검수 요약](README.md) · [맵별 측량](scale.md) · [화면](screens.md) · [검수 데이터](qa)

맵 설계·제작과 개별 시험은 Claude Code의 Opus 5.6 최대 추론 설정에서 진행했다. Codex가 문제 위치를 되돌려 보내고 별도 사본에서 통합 결과를 확인했다. Godot 4.7.2, 물리 60 Hz. 실제 시간을 재지 않은 재생에 60틱당 1초를 적용한다. 움직임은 헤드리스 패드 입력으로 검사하고 화면은 같은 게임 카메라로 따로 렌더했다. 초행 플레이 타임, 완성 아트의 가독성, 최종 전투 난도는 측정하지 않았다.

## 어느 버전을 시험했나

- [이전 기준](baseline.md)은 `1c3509e`, [게임 소스](https://github.com/batteryhob/saejae-maps/commit/4c9351e02de4cd042538ea9b0829fffd60f8f579)는 `4c9351e`다. [측량 원본](space.json)의 `inputs`가 배포한 게임 파일 75개의 기준이다.
- 개별 맵의 재생은 준비된 맵부터 독립 사본에서 돌렸다. 같은 실행에 다른 스테이지도 들어 있어 전체 사본의 지문은 서로 다를 수 있다. 재생별 `compared_fields`에 해당하는 맵 파일과 공통 실행 파일을 최종본과 대조했다. 겨울 세 맵 연결 재생은 N 파일의 설명 주석 6줄만 다르다. 그 차이는 `comment_only_differences`에 남겼다. 전체 배치·연동, 격자 측량과 최종 N 지면 및 카메라는 주석까지 반영한 판이다.
- 이전 3개 스테이지는 [종전 패드 입력 3건](qa/regression.json)을 다시 실행했다. 기존 저장소의 [기록](../cleanup/plays.json)과 프레임 및 이벤트의 SHA-256이 모두 같다. H의 서쪽 본길에 있던 여우 노출 문제는 여전히 남는다.

## 실제로 되돌려 보낸 구간

|위치|수정 이유|확인한 결과|
|---|---|---|
|J 하류와 소|[초안](qa/j-hydro-j3.json)은 도하부와 폭포 끝의 하상·수면이 어긋났다. [중간 수정](qa/j-hydro-round4.json)을 거쳐 하류 수로와 소의 연결을 다시 잡았다.|[수계](qa/j-hydro.json) 길이 414.37 m, 단면 441개. 두 수로의 바닥·중심선 검사에서 계획 수면 역전과 마른 지점 0, 폭포 낙차 2.30 m. 두 도하선의 최대 물 깊이는 6.4 cm와 8.0 cm다.|
|K 둘째 벽과 동쪽 길|[첫 통합 재생](qa/k-grip-before.json)에서 둘째 벽의 손발 접촉이 10틱 동안 1개로 떨어졌다. 동쪽에서 셋째 벽의 윗선으로 가는 입력도 멈췄다.|턱과 접근선을 조정했다. [본길](qa/s4-cross-forward.json)에서 K의 세 벽 모두 최소 접촉 2개를 유지했다. [동쪽](qa/k-east.json)은 중간보스 표식과 돌을 거쳐 기도굴까지 통과했다.|
|L 둘째 전투터 아래|[수정 전](qa/l-slope-before.jsonl) 하행 중심에서 1 m 벗어나면 길이 겹치는 곳에서 19틱 떴다. X 62.76, Z 126.09 부근의 급격한 높이 변화를 완화했다.|[수정 후](qa/ground.json) 10회 모두 접지했다. 별개로 샛길 끝과 양달길 사이는 약 7 m 일방향 낙차다. 일반 양방향 연결 검사에서 두 방향이 실패하며 이전 지형에서도 동일하다. [실제 하행](qa/l-back.json)과 일반 왕복 경로를 따로 확인한다.|
|M 공깃돌 조망|바위 중심점은 바위 내부에 있고 바위 외곽은 보이는 곳이 있었다. 조망점과 바위 위치를 대조했다.|[시선 조건](qa/m-sight.json)과 [몸통을 보는 화면](shots/m-rock6.png)을 구분했다. 바위 한 점에 광선이 닿는지로 전체 실루엣을 판정하지 않는다.|
|N 동쪽 복귀길|[수정 전](qa/n-slope-before.jsonl) X 189, Z −94 부근의 오른쪽 0.5 m와 1 m에서 오르막이 막혔다. 반대쪽 진행에서는 각각 18·20틱 떴다.|다섯째 벽 아래 완충 폭을 10 m에서 5 m로 줄였다. [수정 후](qa/ground.json) 10회 모두 접지했다. [돌 운반](qa/n-stone.json)에서 여우, 중간보스 표식, 기단, 저장, 재개를 확인했다.|
|O 첫 벽과 약초 자리|초안의 첫 벽 접근에서 멈췄고 약초 높이와 설계 시선이 맞지 않았다.|[시선 59개](qa/o-sight.json), [첫 돌](qa/o-stone1.json), [두 번째 돌](qa/o-stone2.json), [겨울 관문](qa/s5-cross-forward.json)을 확인했다.|

J의 마지막 도하 수심은 캐릭터가 건너는 선의 수치다. 수로의 단면 최심부와 구별한다. K의 마른 폭포, L의 마른 못, M의 언 골짜기는 육지로 설계했다. 이 판에는 계절 셰이더나 강설·노을 연출이 없다.

## 선택 행동과 운반

각 행은 별도 시작 상태에서 상호작용하고 실제 모터로 이동한 거리다. 센티미터 수준 차이는 반올림했다. 돌을 들고 이동한 구간만 세며 출발지에서 돌까지 간 거리와 저장 재개는 제외했다. 여러 실험의 거리를 플레이 시간으로 합산하지 않는다.

|맵|여우와 다음 단서|돌을 손에 들거나 허리에 찬 이동 거리|
|---|---|---|
|J|[여우와 장인](qa/j-fox.json)|[걸어서 778 m](qa/j-carry.json) 또는 [등반 포함 693 m](qa/j-carry-climb.json)|
|K|[서쪽 여우](qa/k-west.json) · [동쪽 중간보스 표식](qa/k-east.json)|[840 m](qa/k-carry.json) 또는 [동쪽 655 m](qa/k-east.json)|
|L|[여우와 두 돌의 핀](qa/l-fox.json)|첫 돌 [1,318 m](qa/l-stone1.json) 또는 [662 m](qa/l-stone1climb.json), 다른 돌 [292 m](qa/l-stone2.json)|
|M|[여우와 기도굴](qa/m-stone.json) · [장인 경로](../../tests/winter/m/artisan.json)|[811 m](qa/m-stone.json) 또는 [큰 벽 포함 1,478 m](qa/m-stone-headwall.json)|
|N|[여우와 중간보스 표식](qa/n-stone.json)|[393 m](qa/n-stone.json)|
|O|[여우와 두 돌의 핀](qa/o-stone1.json)|첫 돌 [1,568 m](qa/o-stone1.json), 다른 돌 [125 m](qa/o-stone2.json)|

[배치표 4](qa/layout4.json)와 [배치표 5](qa/layout5.json)에는 각 여우가 알려 주는 두 대상과 기도굴, 돌, 전투터, 지물, 문을 기록했다. [규칙과 연동 2,331건](qa/integration.txt)은 시험 도중 물건이나 출입구 앞으로 옮긴다. 이 검사에서 여우가 알려 주는 핀은 두 개이며 맵 안개는 그대로다. 장거리 이동은 보고서의 별도 연속 재생으로 확인한다. 전투터 30곳의 표적과 낙엽·눈더미는 회색 대역이다.

## 학둥지봉 등반 25개 갈래

[벽별 설계](../../maps/o_data.gd)의 8개 벽에 25개 갈래가 있다. [본길](../../tests/winter/o/main.json), [돌 1](../../tests/winter/o/stone1.json), [돌 2](../../tests/winter/o/stone2.json), [전투터](../../tests/winter/o/snow.json), [곁길](../../tests/winter/o/loops.json)로 10개를 올랐다. 추가 15개는 `stand`로 벽 밑에 캐릭터를 놓은 뒤 패드 입력으로 올랐다. 이 15건은 벽으로 가는 길이나 초행에서 턱을 발견하는 능력을 검증하지 않는다.

[추가 15건과 실패 재현](qa/o-branches.json)에는 프레임·이벤트 지문, 최저 기력, 상태별 틱, 착지 높이가 있다. 소스 75개가 게임 전용판과 일치한다. [12개 갈래](qa/o-stand-12.json)는 고정 각도 입력으로 올랐다. 기력이 44.1 이상 남았고 55개 쉼터에서 올려다보면 다음 목표가 보였다. 나머지 셋은 기력 소진, 추락과 목표 누락을 확인한 뒤 **지형·판정은 유지하고 패드 입력만 바꿔** 독립 사본에서 다시 통과했다. 입력 파일의 갈래 번호는 0부터 센다.

|벽과 갈래|처음 입력에서 확인한 문제|다시 오른 방법|최저 기력|공중 상태|
|---|---|---|---:|---:|
|감는 벽 1|[고정 입력](qa/o_w2-1-before.json)으로 p7을 지나쳤다. 기력 소진 후 22.88 m 떨어졌고 다음 횡단에서 p9에 못 닿았다.|[각도를 낮춰 옆으로 이동](qa/o_w2-1.json)한 뒤 정해진 턱 10개를 거쳐 정상까지 올랐다.|49.2|0틱|
|바람벽 2|[고정 입력](qa/o_w4-2-before.json)이 정상에 도달해도 p14에서 p9로 갈 때 23.61 m 추락했다. 이 재생은 반려했다.|[횡단 각도 약 7도](qa/o_w4-2.json)로 접근해 p9에 바로 올라섰다. 마지막에 정상 안으로 걸어 들어갔다.|51.7|0틱|
|문봉 남벽 2|[고정 입력](qa/o_w10-2-before.json)은 p4에서 p11을 놓쳐 높이 236 m 대신 264 m에 섰다.|[벽에 붙은 채 1.68 m 내려가며 횡단](qa/o_w10-2.json)해 p11에 올라섰다. 나머지 턱을 모두 밟고 능선까지 걸었다.|46.0|0틱|

완료한 15건은 76,762틱이다. 벽 아래 배치 이후 추락과 기력 소진은 없었다. 재검수 때도 종료값과 마지막 높이만 보면 바람벽의 추락이 누락된다. 자동 입력의 `way`는 경사 약 23도로 옆걸음하므로 낮은 턱 사이에서는 기력, 공중 상태와 실제로 밟은 턱을 함께 본다. 아래는 성공한 입력의 재현 절차다. 실패를 재현할 때는 표의 고정 입력 파일을 각각 지정한다.

```sh
out="$(mktemp -d)"
for name in o-stand-12 o_w2-1 o_w4-2 o_w10-2; do
  python3 -B tests/winter/run.py "docs/highpass/qa/$name.json" --stage 5 --pad --partial --out "$out/$name"
done
```

## 재현하기

저장소 루트의 도구를 쓴다. 각 실행은 프로젝트 밖에 새 폴더를 만든다. `--group cross`를 빼면 개별 맵 계획도 재생한다. 자세한 조건은 [통합](../../tests/highpass/contract/README.md)과 [입력 재생](../../tests/highpass/travel/README.md) 문서에 있다.

```sh
out="$(mktemp -d)"
python3 -B tests/reaudit/space/run.py --check docs/highpass/space.json
python3 -B tests/highpass/contract/run.py --live 4 5 --work "$out/api"
for stage in 4 5; do
  python3 -B tests/highpass/travel/run.py --stage "$stage" --group cross --out "$out/plays" --timeout 5400
  python3 -B .agents/skills/saejae-level-review/scripts/stage.py scan "docs/highpass/stage$stage.json"
done
for m in j k l m n o; do
  stage=4
  case "$m" in m|n|o) stage=5 ;; esac
  python3 -B tests/spring/qa-ground/tool.py --field "$m" --carry --out "$out/$m" --timeout 1800 check straight slope
  QA_OUT="$out" QA_MAP="$m" EYE_MAPS=j,k,l,m,n,o godot --headless --fixed-fps 60 --script res://tests/reaudit/camera_sweep.gd -- --stage="$stage"
  godot --headless --fixed-fps 60 --script res://tests/hydro/placement.gd -- "$m" "$out/$m-sites.json" --stage="$stage"
done
godot --headless --script res://tests/hydro/continuity.gd -- "$out/j-hydro.json" j --raw
```

[모든 지면 기록](qa/ground.json)은 설계 경사가 가장 큰 길 한 곳씩에서 중앙·양쪽 0.5 m·양쪽 1 m, 오르막과 내리막을 각각 확인한다. 60회 126,831틱에서 돌 분실과 접지 이탈이 없었다. 사람이 모든 자유 이동 경로를 시험한 기록은 없다.

게임 전용 압축파일은 Godot 소스다. 내려받은 파일에 다음 명령으로 75개 경로와 해시를 대조할 수 있다. 검사 도구는 전체 저장소에 들어 있다.

```sh
python3 -B .agents/skills/saejae-level-review/scripts/runtime_zip.py docs/highpass/space.json --check "$out/maps.zip"
```
