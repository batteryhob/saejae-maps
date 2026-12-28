# 검수 범위와 재현

**이웃 나무 수형 수정**　[이번 변경과 재현 절차](TREES.md) · [확대 비교와 카메라 회전](https://saejae-turn.chipperpilot128.chatgpt.site/trees/)

아래의 시야 수정 및 기존 촬영 자료는 수형을 재배정하기 전의 기록이다. 최신 수형은 배치 원장의 좌표별로 별도 표에서 읽는다.

Linux X11, Godot 4.7.2 GL Compatibility, Mesa llvmpipe 환경이다. Python 검사에는 NumPy, SciPy와 Pillow가 필요하고 영상에는 FFmpeg, ffprobe와 libx264가 필요하다. 아래 명령은 키트의 루트에서 실행한다. `game`과 `raw`는 모두 가져오기를 끝낸 별도 사본이다.

현재 기본값은 `D_BRUSH=raw`다. `evidence/default`는 이번 사계절 실행, `qa/movement/results`는 이번 이동 대조, `qa/ownership/full.log`는 이번 배치 원장 재검사의 결과다. 기존 도판, 산행 영상, 채널과 채색 실험은 당시 설정의 기록으로 보존했다. 일반 촬영에서 이전 화풍을 재현하려면 `D_BRUSH=medium`을 지정한다. `qa/mountain-view.sh`와 `qa/channels.sh`는 효과 비교를 위해 명시적으로 보통 강도를 사용한다.

```bash
game=/path/to/saejae-review
raw=/path/to/plain
out=/path/to/new-results
mkdir -p "$out"

# D_BRUSH 환경 변수 없이 사계절을 시작해 화풍 전환과 B 키의 동작을 검사
bash qa/brush-default.sh "$game" "$out/brush"

# 30개 지점에서 성장한 숲과 원맵의 위치, 게임 카메라와 착지 상태 검사
bash qa/stills.sh "$game" "$raw" "$out/stills"
python3 -B qa/verify.py "$out/stills" "$out/poses"
bash qa/contact/render.sh "$game" "$out/catalog"
bash qa/inventory.sh "$game" "$out/audit"
python3 -B qa/ownership/check.py "$game"

# 같은 틱의 기본, 지형만, 채색만, 결합 장면
bash qa/mountain-view.sh "$game" "$out/variants" summer autumn

# 게임 상태 비교 및 등반 재생
bash qa/movement/replay.sh "$raw" "$game" "$out/movement" summer autumn spring winter
bash qa/states.sh "$raw" "$game" "$out/props"
D_SEASON=summer WIDTH=1280 bash qa/path/launch "$game" "$out/climb"

# 산행과 냇가 비교
bash qa/media/film.sh "$game" "$out/earlier"
for season in spring summer autumn winter; do
    bash qa/media/season-cut.sh "$game" "$out/latest" "$season"
done
python3 -B qa/media/sync.py "$out/earlier/summer-log.csv" "$out/latest/summer-log.csv" > "$out/creek-delta.csv"
python3 -B qa/media/compare-cuts.py "$out/earlier" "$out/latest"

# 별도 지형 채널 검사
bash qa/channels.sh "$game" "$out/diagnostic" autumn crest
bash qa/channels.sh "$game" "$out/diagnostic" summer falls
bash qa/channels.sh "$game" "$out/diagnostic" summer streamside
bash qa/channels.sh "$game" "$out/diagnostic" autumn shelf
```

- `out/poses.csv`에는 원맵 30장과 사계절 120장의 PNG 해시, 위치, 각도, 착지 여부가 있다. 서로 다른 그래픽 드라이버의 픽셀 해시는 달라질 수 있다. 원맵은 같은 장면을 계절마다 재사용한다. 여름 계곡 3곳은 이번에 더한 시점이다.
- `qa/movement/results`는 12개 구간에서 각 120 물리 틱의 짧은 전진·후진·시점 회전 입력을 재생한다. 출발 지점 사이는 캐릭터 위치를 다시 지정한다. 전체 맵을 처음부터 끝까지 한 번에 통과하는 검사가 아니다. `qa/movement/foundation`은 수종 확장 이전 기준 기록이다.
- `evidence/prop`의 검사는 별도 사용자 환경에서 기믹 메서드를 호출해 결과를 대조한다. 상호작용 UI를 손으로 조작하는 전 구간 테스트와 범위가 다르다.
- `qa/path`는 여름 수종과 붓결을 보강한 통합 검수본이다. 지면과 충돌은 동일하다. 8번 발판에서 폭포 뒤를 가로질러 정상으로 올라가는 연속 2,876틱의 기록과 대표 사진을 넣었다. `qa/anchors`와 `qa/cascade`의 시각 자료는 물벼랑 제작 단계의 표본이다.
- `qa/early-lod`는 나무를 추가하기 전의 부담과 크기 변화 진단이다. 겨울 물박달은 근경에서 중경으로 바뀔 때 독립 투영 면적 감소가 컸고, 설송은 밝은 눈의 면적이 늘었다. 기본 두 수종의 전환은 남은 과제다. 확장 수종은 `generators/streamtrees`에 별도 확인 자료가 있다.
- `evidence/style`은 여름·가을에 각 7곳에서 채색과 지형 효과를 따로 켠 기록이다. `summary.csv`는 게임 시야의 상단 22행, 하단 50행과 오른쪽 위 HUD 영역을 뺀 뒤 기본 화면 대비 RGB 한 채널이라도 10단계 이상 달라진 픽셀 비율과 HSV 채도 중앙값을 나타낸다. `out/color.csv`는 인물 양옆의 가까운 지면 두 구역만 본 별도 지표라 서로 직접 비교하지 않는다.
- `evidence/rushes`는 수종·기법을 확장하기 전 사계절의 동선, `evidence/newcreek`은 확장 뒤의 같은 여름 냇가를 검증한 자료다. 산행은 구간마다 시작점을 정하고 60 Hz 물리 틱 세 번에 한 장씩 캡처한 20 fps 무음 영상이다. 첫 봄 영상은 먼 서쪽 샛물 합류부의 색 마스크를 소폭 수정하기 전이다. 영상의 20 fps는 재생 속도이며 실시간 성능을 뜻하지 않는다.

- `evidence/channels`는 4개 위치에서 각 3장씩 렌더한 기록이다. `channels.gd`는 매번 게임에 다시 들어가 캐릭터와 카메라를 배치하고, 한 틱 안에서 완성 장면·가중치·붓자국을 출력한다. 셰이더 소스는 해당 프로세스 메모리에서만 바꾼다. 완성 장면을 그린 다음 지형과 원경만 카메라에 남기므로 나무나 인물 뒤에 숨은 지형도 보인다. 진단색은 세로획·미점에 각각 남색과 비취색을 쓰며 농담을 강조한다. `zones`는 경사와 무늬에 따른 가중치로, `marks`는 실제 획의 분포로 칠한다.
- `evidence/foundation`은 추가 식생을 넣기 전 27곳의 정지 화면 집계다. `evidence/newcreek`에는 적용 후 냇가에 더해 나머지 계절의 5초 대표 구간 동선도 보관한다. `creek-delta.csv`는 양쪽 냇가 영상의 로그 좌표 최대 축 오차다. 100장 중 1장에서 카메라 좌표가 0.00001 m 달랐다. 플레이어 좌표와 각도, 입력 틱, 접지는 같은 값으로 찍혔다. CSV는 문자열로 저장된 좌표 정밀도 범위 안의 비교다.

[분류별 재생성 방법](generators/README.md)에는 195개 메시를 다시 만드는 명령을 정리했다.

## 배치표와 하천 재생성

아래 명령은 키트 안의 생성 결과를 새로 쓴다. 키트 복사본에서 수행한다. 처음 제공된 검수본과 비교하려면 배포본의 `patch`도 따로 보존한다.

```bash
bash design/build.sh "$raw"
python3 -B qa/ledger.py
python3 -B qa/niche_stats.py design/field/niches.csv out/distribution.csv
python3 -B qa/water.py design/field out
python3 -B qa/grades.py design/field out
godot --headless --path "$game" --script "$PWD/qa/maps.gd" -- "$game/art/d/site" "$PWD/patch/art/d/site"
```

`evidence/field/niches.csv`는 중복 없는 고정 배치표 각 항목의 종류·위치·경사·물가까지 거리를 담는다. `grades.csv`는 물빛 중심선 아래의 지면을 구간별로 보간해 이전 최저점보다 얼마나 올라오는지 본다. 일부 기존 구간의 약 3 cm 이하 굴곡은 유지했다. 물빛이 이어지는지와 물리적으로 물이 흘러갈 수 있는지는 별개다. 지형 수로·웅덩이 깊이·수영·배수 판정은 맵 설계자의 별도 작업이다.

## 배포 자료만으로 검사

`python3 check_delivery.py`는 Python 표준 라이브러리로 329개 패치 파일과 195개 메시의 해시, 위치별 대조표, 배치 유형별 수, 동선 및 물리 입력 로그의 집계를 확인한다. 게임을 직접 실행하는 위 절차와 독립된 검사다. 최초의 전달 파일 검사에 쓰며 배치표나 패치 재질을 바꾼 뒤에는 기존 서명이 달라지는 것이 정상이다.
