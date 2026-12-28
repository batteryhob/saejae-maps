# 새재의 사계 · 너럭여울 D

Godot 4.7.2 GL Compatibility에서 돌린 환경 미술 검수본입니다. 기준은 `batteryhob/saejae-maps`의 `c999ca317247564ad048f87db1ae87e5c8aed750`입니다. 프로젝트 전체를 포함하지 않습니다. 원맵 개발자가 작업하는 브랜치를 수정하지 않고 별도 테스트 사본에서 확인할 수 있습니다.

**이웃 나무의 수형을 다시 배정한 D 검수 사본입니다.** 화면 한지 효과는 기본 꺼짐입니다. 배치 원장, 그늘과 지면 자료, 수목 모델 보정, 셰이더가 함께 바뀌어 `field.gd` 한 파일만 교체하면 일부 수정이 빠집니다. 아래 명령으로 깨끗한 원맵에서 새 사본을 만드세요.

- [사계절 나무 전후 비교와 새 영상](https://saejae-turn.chipperpilot128.chatgpt.site/trees/)
- [수형 변경과 검사 결과](TREES.md)
- [직전 시야 수정본](https://saejae-turn.chipperpilot128.chatgpt.site/fix/)
- [문제별 조치와 남은 검수 사항](ISSUES.md)
- [수정 전 진단 기록](ISSUES-before.md) · [당시 6곳 회전 영상](https://saejae-turn.chipperpilot128.chatgpt.site/#crest/off)
- [사계절 비교용 이전 촬영본](https://saejae-grove.chipperpilot128.chatgpt.site/sansu/)
- [기술 노트와 같은 순간의 네 가지 렌더](https://saejae-grove.chipperpilot128.chatgpt.site/sansu/tech/)
- [레퍼런스와 적용 판단](REFERENCES.md)
- [메시 195개의 생성과 비교](generators/README.md)
- [제작 노트](HOW.md)와 [검사 범위](CHECKS.md)

## 1. 별도 사본 만들기

파일과 기록의 일관성을 확인하려면 압축을 풀고 `python3 check_delivery.py`를 실행하세요. 이 명령은 엔진을 실행하지 않고 파일과 검사 결과를 대조합니다.

원본이 있는 컴퓨터에서 압축을 풀고 키트의 루트에서 실행하세요. Python 3.9 이상을 사용합니다. 사본을 만드는 데에는 추가 패키지가 필요 없습니다. 아래 두 경로는 서로 다른 위치로 지정합니다.

```bash
python3 preview.py /path/to/saejae-maps /path/to/saejae-review
godot --headless --path /path/to/saejae-review --import
godot --path /path/to/saejae-review res://maps/d.tscn
```

이 명령은 기준 맵의 게임 파일과 패치만 새 폴더에 모읍니다. Codex나 Claude의 작업 폴더, Git 기록, 기존 캐시는 복사하지 않습니다. 원본과 키트 밖에 아직 존재하지 않는 출력 경로를 지정하세요. 기존 파일을 덮어쓰지 않습니다. 원본이 다르면 관련 파일을 표시합니다. 맵 좌표나 아트 연결부가 달라진 경우에는 아래의 재검토가 필요합니다. 이미 예전 아트가 설치된 맵과 겹치면 깨끗한 사본에서 다시 시작합니다.

Python 없이 열려면 기준 맵을 별도 복사하고 그 루트에 `patch` 안의 `art`, `plants`, `src`를 이름 그대로 합칩니다. `src` 안의 원래 파일은 유지해야 합니다. Godot 편집기에서 복사본의 `project.godot`을 열고 가져오기가 끝난 뒤 `maps/d.tscn`을 열어 F6으로 실행합니다. 사본에서 플레이어 저장 상태까지 분리하려면 테스트 전용 사용자 환경을 사용하세요. 검수 스크립트는 별도의 HOME을 사용합니다.

## 2. 계절과 비교 모드

계절은 실행 전에 선택합니다. 기본 화풍은 숫자 키 2입니다. 아래는 bash의 예입니다.

```bash
D_SEASON=summer D_STYLE=light godot --path /path/to/saejae-review res://maps/d.tscn
D_SEASON=winter D_STYLE=light godot --path /path/to/saejae-review res://maps/d.tscn
```

Windows PowerShell의 예입니다. 프로그램 이름은 설치된 실행 파일에 맞춥니다.

```powershell
$env:D_SEASON = "spring"
$env:D_STYLE = "light"
godot --path "C:/saejae-review" res://maps/d.tscn
```

| 설정 | 동작 |
|---|---|
| `D_SEASON` | `spring`, `summer`, `autumn`(기본), `winter` |
| `D_STYLE=light` | 주 시안. 1~4 키는 base, light, ink, print 순입니다. 이전 비교용 화풍은 물가와 겨울 효과가 다릅니다. 1번도 아트가 있는 상태입니다. |
| `D_MUK` | `all`(기본), `off`, `surface`(지형의 준법), `palette`(화면 채색), `bold`(강한 먹). 화면 채색은 B 키로 화면 효과를 켰을 때만 보입니다. |
| `D_BRUSH` | `raw`(기본), `medium`, `bold`. 기본 상태에서는 전체 화면 붓칠 레이어를 숨깁니다. B 키를 누르면 보통 → 강함 → 끔 순서로 바뀝니다. 화풍을 바꿔도 선택 상태가 유지됩니다. |
| `D_ECO=off` | 수종과 바위 확장 전의 배치표로 돌아갑니다. `D_MUK=off`와 함께 쓰면 초기 산행 영상용 구성에 가깝습니다. |
| `D_CORD=off` | 느티나무 한 그루의 금줄만 숨깁니다. |
| `D_TRAVELLER=off` | 원래 캐릭터 외형으로 확인합니다. |
| `D_RANGES=off`, `D_SHELTER=off`, `D_CHART=off` | 추가 원경 지형, 기도굴 외장, 지도 채색을 각각 끕니다. |

원맵과 직접 비교할 땐 별도의 새 경로를 쓰세요.

```bash
python3 preview.py /path/to/saejae-maps /path/to/plain --raw
godot --headless --path /path/to/plain --import
```

## 3. 무엇을 검수할까

아래 목록은 후처리를 켠 이전 촬영본입니다. 현재 기본값의 장면은 [회전 영상 페이지](https://saejae-turn.chipperpilot128.chatgpt.site/)에서 확인하세요.

| 위치 | 확인할 것 |
|---|---|
| [가을 물벼랑 정상](https://saejae-grove.chipperpilot128.chatgpt.site/sansu/#crest/autumn) | 오른쪽 산의 세로획과 가는 잎 끝이 경쟁하는지, 중앙의 길이 열려 있는지 |
| [여름 금줄 느티나무](https://saejae-grove.chipperpilot128.chatgpt.site/sansu/#streamside/summer) | 수관과 밑동이 서어나무·물박달과 구별되는지, 반대편에 꼬리진달래의 흰 송이가 보이는지 |
| [봄 굽잇길](https://saejae-grove.chipperpilot128.chatgpt.site/sansu/#bend/spring) | 낮은 풀과 관목 사이에 황톳길 폭이 읽히는지 |
| [겨울 폭포 아래](https://saejae-grove.chipperpilot128.chatgpt.site/sansu/#pool/winter) | 눈, 얼음, 물빛의 경계와 소의 진입 방향이 보이는지 |
| [샛물 본선](https://saejae-grove.chipperpilot128.chatgpt.site/sansu/#riverpath/summer) | 흐르는 띠 옆으로 마른 발 디딜 길이 이어지는지 |

페이지의 검수 메모는 해당 브라우저에 남고 외부로 보내지 않습니다. 장면별로 적은 뒤 ‘메모 모아 받기’로 내려받을 수 있습니다.

## 4. 개발자에게 넘길 때

`patch/`만 게임 사본에 넣습니다. `design/`, `generators/`, `audit/`, `qa/`, `evidence/`, `out/`은 프로젝트 밖에서 쓰는 제작 및 검사 자료입니다. 배포용 export preset을 만들 때는 경로로 읽는 JSON과 동적 로드용 리소스가 포함되는지 별도로 확인하세요. 이번 검수는 프로젝트를 직접 실행한 결과입니다. 기기별 실행 파일과 콘솔·모바일 성능은 검증하지 않았습니다.

맵이 바뀌면 지면 격자, 여울과 길 중심선, 물벼랑의 턱과 소, 기도굴 입구, 첫 등반 발판, 보호영역, `d_pine1` 아트 슬롯부터 확인합니다. 인물·기믹의 표현은 기존 슬롯을 사용합니다. 새 지면에서 배치표를 재생성해도 정상의 수동 식재, 금줄이 있는 느티나무 좌표, 물줄기 접점과 동굴 외장 등 직접 정한 위치는 검토가 필요합니다. 디자이너의 물길·충돌 수정 사항은 [맵 설계 검토서](https://saejae-grove.chipperpilot128.chatgpt.site/brief/)와 함께 읽어 주세요.
