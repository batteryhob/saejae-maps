# 문경새재 분기 시점 검수

같은 패드 입력을 재생한 뒤 플레이 카메라와 진단용 고정 카메라를 분리해 대조한다. 게임 코드와 판정표는 수정하지 않는다. 1·2스테이지의 비교 기준은 `913a81f`의 지형이다.

## 실행

저장소 루트에서 Python 3.10 이상, Godot 4.7.2, X11과 OpenGL을 사용한다. 아래 예시는 가상 화면을 여는 Linux 환경이다. 같은 카메라의 픽셀을 확인하는 impact.py에는 ImageMagick도 필요하다.

```bash
KIT=tests/reaudit/cameras
WORK=$(mktemp -d)
export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=1
xvfb-run -a -s '-screen 0 1600x900x24 -nolisten tcp' python3 -B "$KIT/run.py" --source . --out "$WORK/ref" --fixed --crowns
python3 -B "$KIT/verify.py" --out "$WORK/ref"
python3 -B "$KIT/compare.py" --out "$WORK/ref"
python3 -B "$KIT/branches.py" --out "$WORK/ref"
python3 -B "$KIT/impact.py" --out "$WORK/ref"
```

후보 게임 경로를 `CANDIDATE`에 지정한다. 같은 입력·기준 카메라로 모두 비교하거나 `--fields f`처럼 해당 맵만 지정한다.

```bash
xvfb-run -a -s '-screen 0 1600x900x24 -nolisten tcp' python3 -B "$KIT/run.py" --source "$CANDIDATE" --tests "$PWD/tests" --out "$WORK/next" --before "$WORK/ref" --fixed --crowns
python3 -B "$KIT/verify.py" --out "$WORK/next"
python3 -B "$KIT/compare.py" --before "$WORK/ref" --out "$WORK/next"
```

- `--fields` 다음에 맵 글자를 공백으로 구분한다. 생략하면 A~F 전체를 순서대로 돈다. `--only`는 맵 한 개를 지정하고 해당 맵의 재생 이름을 고를 때 쓴다. 예를 들어 `--fields e --only ginseng`이다. 부분 재생의 무결성 검사에는 `--partial`이 필요하다.
- `--before ref`를 줄 때 플레이 카메라는 게임이 결정한다. 입력 계획의 SHA가 같아야 한다. 지형과 물리에 따라 시선과 틱 수가 달라질 수 있다. 화면의 좌표, 회전, 렌즈를 일치시키는 것은 `--fixed`로 추가하는 진단 이미지다. 고정 카메라는 기준판의 실제 플레이 카메라 변환과 FOV를 사용한다.
- 프로세스마다 격리된 실행 복사본과 새 프로필을 사용한다. `--tests "$PWD/tests"`는 기존 재생 문법이 바뀌는 것을 막는다. 원본 테스트는 `tests/spring/qa-travel`, `tests/spring/qa-sightline`, `tests/plans`에서 왔다. 재시험 구간에서 입력을 자르고 정지, 둘러보기, 지도 버튼, 같은 경로 역주행을 추가했다. `tests/reaudit/cameras/plans.py`와 각 실행 계획 파일에 근거를 남긴다.
- 기기 입력은 Godot의 실제 패드 바인딩에 축과 버튼 이벤트를 합성해 60 Hz로 자동 재생한다. 이동 방향은 위치를 따라 보정하므로 후보판의 물리 입력값이 매 틱 완전히 동일하다는 뜻은 아니다. 플레이어와 게임 카메라의 변환을 대입하지 않는다. 각 장면에서만 렌더링해 동영상 녹화나 실제 GPU 성능 시험과 구별한다.
- `--fixed`는 별도 실행에서 캐릭터와 HUD를 숨기고 카메라만 명시적으로 배치한다. 획득 전 소품이 보일 수 있다. 아이템 수거, 안개, 지도 정합성은 플레이 장면에서 확인한다. `--crowns`는 이미 존재하는 블록아웃 수관 메시만 렌더에서 숨긴 대조 이미지를 더 만든다. 수관이 없는 맵은 추가하지 않는다.
- 게임 또는 도구가 배치 실행 중 바뀌면 실패로 간주한다. 로그에서 스크립트 오류, 카메라·지도 상태 불일치, 입력 단계 미완료, 잘못된 소지 상태를 확인한다. 특정 구간이 끊겼다면 진단 카메라가 정상이어도 플레이가 통과한 것으로 보고하지 않는다.

## 볼 곳

`index.html`은 로컬 검수용으로 원본 PNG에 연결한다. 두 버전을 함께 보려면 기준과 후보 폴더의 상대 위치를 유지한다. `report.json`에 게임 지문, 카메라 전역 좌표와 기저, 각도, 렌즈, 플레이어 위치, 소지품, 지도 핀, 레이 측정값과 이미지 SHA가 남는다. `*-frames.jsonl.gz`와 `*-events.jsonl.gz`는 재생 당시의 원자료다. `verified.json`은 압축을 풀어 원본의 체크섬, 전체 틱 수, 촬영 틱과 위치, PNG, 점검 쌍을 교차 확인한다. 끝까지 플레이한 거리와 소요 시간은 별도 주행 시험에서 얻어야 한다.

|맵|재생 이름|대조 대상|
|---|---|---|
|A|high-left, gate-left|타이틀 새 게임에서 같은 갈림에 도착한다. 큰벼루와 보통 벽 직후 시점, 고개를 돌리고 내려다보는 방향을 구분한다.|
|B|stones-loop, stones-waterfall|타이틀부터 실제 돌을 쌓고 두 번째 돌을 든 채 속마당을 지나 서쪽 b_p5와 동쪽 b_p9 방면으로 각각 나간다. 두 경로의 여우 발견 여부가 다르므로 HUD 상태도 함께 본다.|
|C|hidden, found|BC 출입구부터 여우를 지나는 경우와 찾는 경우를 대조한다. 같은 분기에서 기본 화면, 지도 열고 닫기, 좌측 확인을 본다. 여우 동작 전후 안개가 그대로인지와 핀 두 개가 실물 좌표와 일치하는지 검사한다. 두 동선의 보행 안개 면적은 다를 수 있다.|
|D|main, streams|start에서 두 여울의 양쪽을 지난다. 남쪽 지류와 북쪽 약초를 각 여울의 반대쪽과 대조한다.|
|E|main, ginseng, walk|DE부터 주벽과 보행 길, 벽 아래와 매달림 위 보기, 산삼 바로 전 7번 턱과 실제 회수, 윗굽이 시야를 확인한다. 수관이 없는 E의 첫 나무 배치에는 새 대조가 필요하다.|
|F|drop, return|EF부터 관문이 닫힌 상태에서 마른 골의 곶감을 회수하고 성문 앞 터까지 돌아오거나, f_f11을 내려가 실제 절단면 직전과 낙차 후 f_f1에 착지한다. f_b11의 둘째 돌 전망대는 다른 장소다.|

한 점이 화면에 들어오고 world 레이어 광선이 통과해도 플레이어가 해당 목표를 쉽게 식별했다는 의미는 아니다. 수관, 안개, 겹친 실루엣, 캐릭터와 HUD 가림, 무채색 명암은 실제 화면에서 본다. E의 돌출부는 윗면의 서기 위치와 바깥 충돌면을 분리한다. 바깥면의 가로 세 지점과 세로 네 지점에서 해당 표면의 4cm 이내에 도달한 광선을 센다. 윗면이 가려졌을 때 아래쪽 암면은 보일 수 있다. 실제 플레이어의 첫 선택, 복귀 판단, 탐험 동기는 별도 초행 검수에서만 기록한다.

## 같은 진행선에서 여울 비교

D의 두 여울은 양쪽을 같은 진행선에서 비교한다. 재생 도구를 임시 폴더에 복사하고 관찰점 네 곳에서만 추가로 촬영한다. 주행을 보정하거나 캐릭터를 옮기지 않는다. z = 97m와 −14m의 5.01cm 안에 도달하지 않으면 해당 장면을 확보하지 못한 것으로 처리한다.

```bash
cp -R "$KIT" "$WORK/lines"
patch -s -d "$WORK/lines" -p0 < "$KIT/lines.patch"
xvfb-run -a -s '-screen 0 1600x900x24 -nolisten tcp' python3 -B "$WORK/lines/run.py" --source . --tests "$PWD/tests" --out "$WORK/d-lines" --fields d --fixed --crowns
python3 -B "$KIT/verify.py" --out "$WORK/d-lines" --fields d
python3 -B "$KIT/branches.py" --out "$WORK/d-lines" --fields d
```

같은 경로의 세부 물리 프레임 해시와 기본 촬영 해시를 대조한다. 플레이 장면과 고정 진단은 구별한다. `impact.py`는 F 착지 좌표를 다시 투영하고, 카메라의 위치와 회전이 일치할 때에만 실제 화면과 캐릭터를 숨긴 화면의 픽셀을 비교한다.
