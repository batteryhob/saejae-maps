# 1스테이지 이전 버전 검수 기록

> 이 기록은 [0e73faf](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/README.md) 시점의 자료다. 현행 지형과 돌 운반은 [구간별 검수 기록](polish.md)에서 확인한다.

**검수 범위**  Godot 4.7.2 · Jolt · 물리 60 Hz · OpenGL Compatibility. Claude Code가 레벨과 동작을 제작하고 Codex가 독립 사본에서 입력, 충돌, 화면, 상태를 대조했다. 반려본의 지형·동선·화면은 제외했다. 각 맵에는 자체 원점과 지형, 전투터, 등반벽, 양방향 출입구가 있다. A ↔ B ↔ C를 실제로 이동할 수 있다.

[검사한 원본 SHA-256](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/source.json) · [경로별 엔진 결과](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/routes.json) · [재현 절차](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/tests/README.md) · [인수 검수 기준](acceptance.md)

## 외곽을 유지하는 이유

실제 주행에서는 감돌벼루를 짧게 가로지르는 길이 오히려 더 오래 걸렸다. 도래골은 서쪽을 경유할 때와 어미벽을 오를 때 밟는 지형이 달랐다. 송곳니재는 맵이 가장 커도 관문으로 가는 두 길이 후반에 겹친다. 동쪽 지형을 쓰는 주된 계기는 돌이다. 한 맵에서 두 길을 전부 걸어야 하는 구조로 플레이 시간을 산정하면 부풀려진다.

|맵|사각 경계|이어진 보행 지면 추정|주요 벽 실측 순상승|관문행 두 동선|돌 운반|
|---|---:|---:|---:|---|---|
|감돌벼루|252,450 m²|31,843 m²|95.22 m · 23.48 m|[동선과 높이](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/a-routes.png)|[돌 1개](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/a-stones.png)|
|도래골|310,000 m²|33,201 m²|66.66 m|[동선과 높이](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/b-routes.png)|[돌 2개](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/b-stones.png)|
|송곳니재|333,200 m²|50,137 m²|84.90 m · 75.15 m|[동선과 높이](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/c-routes.png)|[돌 1개](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/c-stones.png)|

- 각 맵의 사각 경계는 배경 능선까지 포함한다. 세 맵을 더한 895,650 m²는 하나로 붙은 필드의 면적과 다르다.
- 경사 40° 이하인 지면 삼각형 중심에서 반경 0.35 m, 키 1.8 m의 몸과 머리 위 여유를 확인했다. 변을 공유하는 면을 따라 입구에 이어지는 부분과 A 첫 등반 착지부에서 이어지는 부분을 합한 수평 투영 추정치다. 절벽과 벽에 붙은 바위, 다리 상판, 점프해야 닿는 외딴 곳은 제외했다. 모든 지점을 직접 걸었다는 뜻은 아니다.
- 동선도는 정북을 위로 고정했다. 세 그림에서 가로 100 m는 동일한 150 px다. 이동 거리는 높이 변화까지 합친 값이다. 수직 등반은 지도에서 짧은 선으로 나타난다. 고도 그래프는 각 맵에 들어선 순간을 0으로 정했다. 지면을 색으로 강조하는 게임 기능은 넣지 않았다.
- 순상승은 맨 처음 벽에 손을 댄 곳에서 정상 신호를 받은 곳까지 높이 차다. 돌출부에서 쉬고 다시 붙은 구간을 포함한다. 한 번도 쉬지 않고 그 높이를 오른다는 뜻은 아니다.

## 플레이 기록

|자동 입력 경로|3차원 이동 거리|물리 시간|확인한 결과|
|---|---:|---:|---|
|[긴 벽을 거쳐 산군전 입구 도달](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/tests/plans/high-left.json)|2,702.58 m|11분 08.85초|모닥불과 등반 완료 · 돌 없이 입구 신호 1회|
|[우회로를 거쳐 산군전 입구 도달](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/tests/plans/gate-right.json)|2,876.17 m|9분 36.50초|모닥불과 등반 완료 · 돌 없이 입구 신호 1회|
|[A→B→C→B→A](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/tests/plans/round-trip.json)|3,815.07 m|11분 03.50초|이동 4회 · 귀환 중 레버 조작과 다리 통과|
|[소원성취돌 4개 수집과 기도](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/tests/plans/stones-loop.json)|4,533.85 m|16분 42.45초|운반 1,429 m 포함 · 모두 쌓고 기도 후 다른 프로세스에서 이어하기|

길을 미리 아는 입력이다. 플레이어 위치를 직접 옮기지 않고 경유점과 실제 현재 위치를 비교해 스틱을 조절했다. 벽에서는 지정한 틱 수만큼 스틱을 밀고, 때로는 멈춰서 위를 본다. 각 시험의 시계는 입력 틱 수를 60으로 나눈 값이다. 저장 후 재시작은 별도 실행이며 처음 달린 시간에 넣지 않았다. 기계의 로딩 시간과 첫 방문자의 탐색·실수·전투 시간도 이 수치에 들어 있지 않다.

**10시간 목표**  세 맵이 일반 초회 플레이에서 몇 분을 채울지는 미검증이다. 15개 탐험맵, 전환, 보스전, 축국을 모두 처음부터 플레이하며 겹치지 않는 시간을 기록해야 한다. 이 표의 경로는 서로 대체할 수 있어 합산하면 안 된다.

## 맵별로 확인한 부분과 남은 판단

### 감돌벼루

- [초입](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/a-start.png) 오른쪽의 발밑 마당과 11 m 아래 골이 같은 면처럼 보였다. 주왕산 협곡 사진에서 밝은 길과 아래 바위 사이에 짙은 층이 끼는 위치를 대조하고 H-01의 바위 윗부분 두 점을 옮겼다. 같은 카메라 1600×900 기준 x=1160에 골바닥 약 46 px와 그 앞의 더 어두운 띠 약 67 px가 생겼다.
- 첫 마당에서 큰벼루 발치까지 여섯 방향으로 걸었다. 동쪽 x=3 m 통행에서 최대 낙차는 4.76 m에서 0.90 m로, 한 틱의 최대 카메라 이동은 0.743 m에서 0.111 m로 줄었다. 반대쪽 x=−5.5 m에서는 잠시 몸 가까이 당겨져 최단 거리가 3.19 m였다. 첫 방문자가 깊이를 알아채는지와 그 시점 변화가 불편한지는 실기 검수 항목이다.
- [같은 자리에서 몸 가까이](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/a-close.png) · [위로 시선 이동](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/a-look.png) · [정상 위](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/a-play.png). 화면을 돌리는 동안 발 위치를 유지했다. 바위 끝에서 점프로 다음 지점을 건너갈 필요가 없다.

### 도래골

- 마른소의 두 입구를 함께 보여 주도록 길과 코를 옮겼다. 양쪽으로 시선은 닿지만 첫 접근에서 낮은 왼쪽 입구의 비중이 여전히 작다.
- 주름벽을 오를 이유를 주려고 본길 위의 곶감을 세 번째 돌출부로 옮겼다. 같은 B 배치의 별도 대조에서 되굽이를 지나면 곶감이 남았다. 능각 뒤에서 [올려다본 모습](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/b-search.png), [세 번째 돌출부](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/b-item.png), [RB로 주운 직후](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/b-taken.png)를 비교했다. 발만 디뎌서는 먹지 않는다. 발치부터 마루까지 총 48.00 m를 올랐고 본길로 돌아왔을 때도 습득 상태를 유지했다.
- B의 주 진행 경로는 [벽을 타거나](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/b-play.png) 돌아가는 길을 고를 수 있다. 산등성이 위에서 소재가 비슷한 여러 갈림을 다시 알아보는지는 확인이 필요하다.

### 송곳니재

- 왼쪽 정상에서 카메라와 스틱을 고정했을 때 이전에는 같은 능선길에서 132.34 m를 달렸다. 굽이 안쪽에 남은 평평한 턱을 걷어낸 뒤 같은 입력은 11.10 m에서 그 길을 벗어났다. 그대로 밀면 낙차가 생긴다. 이 수치는 해당 입력 하나에만 적용된다.
- [동쪽 골 입구](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/c-carry-start.png)에서 [첫 비탈](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/c-carry-turn.png)을 끼고 돌면 [다음 굽이](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/c-carry-exit.png)가 드러난다. C-46에서 고도와 폭을 유지하고 중심점 두 곳을 옮겼다. 돌을 들고 같은 길 안에서 스틱과 카메라를 고정했을 때 초반의 긴 직선이 98.48 m에서 오르막 62.78 m, 내리막 62.89 m로 줄었다. 길을 따라 양방향으로 걸을 때는 바닥에서 뜨거나 돌을 잃지 않았다. [고정 방향별 수치](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/c46-straight.csv)와 한계는 [설계 기록](map-c-build.md#c-46-동쪽-골-운반길)에 있다.
- 뒤쪽 세 점을 옮긴 시안은 약 41초에 고개 쪽이 보였으나 직선이 57.80 m에서 108.03 m로 늘었다. 한 점만 옮긴 시안은 73.26 m였고 48초에도 고개 쪽이 가려졌다. 두 시안 모두 제외했다.
- 앞쪽만 고친 현행 골은 [48초 화면](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/c-carry-48.png)에서 길 끝 표본 20개가 모두 가려진다. 길 일부는 55.90초에 처음 보인다. [56초 화면](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/views/c-carry-56.png)에서는 표본 두 곳만 보이며 고개 중앙은 61.10초에 드러난다. [시야 기록](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/c46-sight.csv)의 0초는 갈림에서 방향을 잡고 걷기 시작한 8,085번째 틱이다. 길 쪽 바닥 20 cm 위의 점을 검사했다. 고개 쪽 첫 노출은 앞선 판의 54.22초보다 1.68초 늦어졌다.
- 이 길을 따라 70.97초 동안 별도 상호작용 대상이 잡히지 않았다. 처음 하는 사람이 어디로 가는 중인지 아는지, 길을 의심해 되돌아서는지 보고 판단한다. 가야 할 방향을 몰라 되돌아서는 경우 지형 확정을 보류하고 다시 검토한다.
- 돌을 갖고 내려올 때 위아래 갈림을 첫눈에 구별할 수 있는지, 전투가 붙으면 아래 길을 선택할 이유가 충분한지는 확인이 필요하다.

## 구조·동작·교체 검수

- [기동·충돌·시선 검사](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/checks.json)에서 캐시 없는 직접 실행과 임포트, 세 맵과 제목 화면의 그래픽 및 무화면 기동 10건이 오류 없이 끝났다. 구조 검사에는 일부러 잘못 만든 입력 34종이 포함됐다. 길·지면 광선 146,598개에서 누락은 없었다. 암벽 이음새 광선 231,198개에서 누락이나 12.5 cm 초과 단차는 없었다.
- 각 지점에서 가려져야 할 대상과 보여야 할 대상 191개를 대조했다. A 46개, B 72개, C 73개의 눈높이 광선이 설계와 일치했다. 실제 카메라 안에 들어오고 처음 보는 사람도 알아챈다는 뜻은 아니다. 특히 절벽 위쪽은 다음 턱의 윗면이 아래에서 보이지 않을 수 있어 실제 입력을 찍은 화면도 대조했다.
- 신작 14차의 [13개 입력 시험](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/14-routes.json)과 [그때 사용한 원본](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/14-source.json)을 보관했다. 현행 그림에는 A 초입의 바위 수정이 들어 있다. B의 여섯째 배치와 조작 코드는 유지했다. 모닥불 표현 교체와 전투터의 세부 시험은 그 14차에 실시했다. 후속 수정 후 위 표의 네 가지 통합 시험을 재실행했다.

- 주 경로를 가로지르는 단면도 확인했다. 지형만 남기고 5 m 간격으로 좌우 60 m 안에서 길보다 높은 지면을 찾고, 양쪽 최고 상승고 중 작은 값의 중앙값을 냈다. 14차 기준 A 27.25 m, B 17.51 m, C 20.31 m다. 반려본 0.93 m, 2.81 m, 2.24 m와 비교할 때 양옆 산이 크게 높아졌다. A 417곳은 세 동선의 중복을 포함하고 B 164곳, C 200곳을 썼다. 초입 수정 전 측정치이며 골짜기의 체감 품질을 숫자만으로 판정하지 않았다.
- 14차 전투터 8곳에서 14 m 반경을 표본 검사했다. 회피 24회 모두 접지를 유지했고 불차기 24회에서 방향과 거리에 맞춰 31개 표적이 멈췄다. 일부러 빗나가게 한 입력도 포함했다. A2, B2, C2 진입 시 한 화면에 보인 표적은 차례로 1/5, 3/4, 1/3이었다. 첫 모닥불 안내가 뜬 자리에서는 발이 닿지 않아 2 m 안으로 접근해야 했다. 실제 적의 공격 준비 동작과 카메라 회전은 적이 들어간 뒤 따로 검사한다.
- [억새여우 검수](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/fox.jsonl)에서 발견 직후 A의 돌, B의 장인, C의 기도굴만 새 핀으로 추가됐다. 안개가 각각 9칸, 15칸, 12칸 더 걷혔다. 별도 프로세스에서 이어하기 후에도 핀이 남았다. 장인을 먼저 발견한 대조 경로에서는 중복 핀이 생기지 않았다. 조사 위치에서는 세 목표가 미니맵 반폭 65 m 밖에 있다. 이 시험은 HUD의 핀 데이터와 저장을 확인했다. 꼬리의 실제 가시성은 별도 검수 대상이다.
- 교체 장면에서 정상 물체 옆에 등반 레이어만 켠 물체를 섞으면 남는 문제를 발견했다. 조립 전에 이를 거르는 검사를 추가한 뒤 같은 42건에서 10건을 채택하고 32건은 사유와 경로를 알리고 기본 조각으로 복귀했다. [공개 재현 검사](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/tests/collision/README.md)는 그중 자주 틀리는 유형을 정상 6건과 부적합 15건으로 구성했다.
- 세 맵의 첫 모닥불 `Skin`을 빈 Node3D로 바꾼 14차 왕복 시험에서는 다섯 번의 실제 교체 경로를 확인했고, 39,810틱의 위치·행동·상태와 결과가 전부 일치했다. **규격 밖의 카메라와 큰 충돌 상자를 넣은 별도 시험은 바이트 일치에 실패했다.** 카메라 제거와 충돌 비활성 경고는 떴고, 모든 도착과 상호작용은 같았다. 복귀 중 최대 1.29 mm의 위치 차이가 있었다. 제작 모델에 카메라나 충돌을 포함하지 않는다. 실제 모델 교체는 아직 시험하지 않았다.

## 맵을 반복해서 열 때 쓰는 메모리

[이전 공개본 c919802](https://github.com/batteryhob/saejae-maps/tree/c9198025571e179add45e3e178c445233a77f418)과 송곳니재의 굽이를 바꾼 C-46 적용본을 비교했다. Linux에서 Godot 4.7.2를 그래픽 출력 없이 실행하고 약 1초 간격으로 프로세스의 상주 메모리와 최고 기록을 읽었다. 이전 공개본에서 세 맵을 한 차례 왕복한 검사에서 관측한 최고치는 199.3 MiB였다.

[반복 주행](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/tests/plans/portals20.json)은 한 프로세스에서 A를 출발해 B와 C를 거쳐 A로 돌아오는 구간을 다섯 차례 수행했다. 두 번째부터 A의 출입구 부근에서 되돌아가고 마지막에 초입으로 복귀했다. 20회 전환과 123,054틱(게임 시간 34분 10.9초)을 완료했다. [측정 기록](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/memory.json)의 복귀 직후 첫 표본을 이번 수정본과 비교했다.

|복귀|1회|2회|3회|4회|5회|
|---|---:|---:|---:|---:|---:|
|이전 공개본(MiB)|200.5|201.1|202.3|203.6|204.2|
|C-46 적용본(MiB)|199.8|200.5|200.6|200.9|201.4|

[이번 수정본](https://github.com/batteryhob/saejae-maps/blob/0e73faf53e2d6526aa953b5a684289c336799ba1/docs/evidence/memory-c46.json)도 두 검사를 반복했다. 두 판에서 경로별 프레임 기록이 일치했다. 수정본의 한 차례 왕복에서 관측한 최고치는 201.5 MiB, 다섯 차례 왕복에서는 201.4 MiB였다. 다섯 차례 왕복 중 마지막 복귀와 첫 복귀의 차이는 앞선 판 +3.7 MiB, 수정본 +1.6 MiB였다. 판마다 한 번씩 측정했으므로 차이를 지형 변경의 효과로 단정하지 않는다.

처음에는 예상 전환 목록을 한 차례 분량으로 두어 끝에서 실패했다. 입력을 유지하고 예상 순서를 다섯 차례로 고친 뒤 재검사해 전환 순서와 정상 종료를 확인했다. 두 실행의 프레임 기록은 동일했다. 한 세션의 상주 메모리 추이만으로 누수 여부를 확정할 수 없다. GPU, 제작용 에셋, 에디터와 작업 환경 전체의 메모리는 이 수치에 포함하지 않았다.

## 인계 전후의 경계

- 지형 배치, 충돌, 표현을 분리했다. `maps/*_data.gd`의 id를 보존해야 저장과 교체 장면의 연결이 유지된다. [교체 규격](replacement.md)에 따라 모형을 한 종류씩 넣고 같은 입력을 다시 실행한다. 이번 버전에는 최종 바위, 소나무, 한지 질감, 캐릭터 모델을 넣지 않았다. 사진과 실제 게임의 배치는 복제하지 않았다.
- [불러오기 기록](load.md)에서 첫 진입이 6초 안에 끝난 것은 12회 중 3회였다. 새 플랫폼과 실제 그래픽 장치에서 다시 측정해야 한다. 등반 동작의 대역 모델에선 팔이 암벽에 조금 파고드는 자세도 있다. 최종 뼈대와 손발 보정 전에는 애니메이션 품질을 승인할 수 없다.
- 지도와 입력에 익숙하지 않은 플레이어가 세 맵을 처음 통과하는 시험이 남았다. 어떤 위치에서 위를 보는지, 마른소와 동쪽 골에서 어느 길로 가는지, 운반 후 같은 길을 몇 번 되걷는지, 전투 중에 등을 돌리게 되는지를 기록한다. 이 결과로 지형 확정과 본편의 전투·성능·출시 판정을 따로 내린다.
