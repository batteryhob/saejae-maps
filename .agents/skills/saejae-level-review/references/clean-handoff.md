# 소스 정리와 인계 검증

실제 전달 예시는 [A~F 정리 기록](../../../../docs/final/README.md)에 있다. 검수 저장소와 아트팀이 여는 Godot 소스 사본을 분리한다. 인계본은 에디터에서 여는 프로젝트다. 실행 파일이나 Steam 배포 패키지로 표시하지 않는다.

## 지워도 되는 자료 판별

1. 현재 브랜치와 공개한 커밋, 다른 작업 사본, 저장 위치를 대조한다. 사용자 변경, 원본 아트, 미커밋 작업, 세이브, 원본 조사 기록과 라이선스를 보호한다. 메모리와 디스크를 확인하고 중복 출력은 한 사본에만 보관한다.
2. 실제 로드 경로를 확인한다. `preload`, `load`, `extends`, `project.godot`, TSCN 외부 리소스, 문자열로 조립하는 맵·모델 경로, 임포트 설정, 코드가 생성하는 모델과 게임 안 지도를 포함한다. 텍스트 검색 결과 0건만으로 삭제하지 않는다.
3. Markdown, HTML, JSON, CSV, 압축 측정 자료와 봉인 목록에서 참조를 확인한다. 전후 결과가 같다는 증거인 두 파일은 내용이 같아도 남긴다. 예전 커밋 링크만 쓰면 그 커밋의 파일과 해시를 대조한다. 대체 자료가 있는 미사용 중복본과 재생성 가능한 캐시만 제거한다. 정리 전후 변경 목록과 용량을 적는다.
4. 캐시 없는 상태에서 제목과 맵을 열고 한글·입력·저장·전환을 본다. 에디터 임포트 뒤 같은 입력을 다시 실행한다. 서버의 헤드리스 시험만으로 화면을 확인했다고 쓰지 않는다. 가상 화면에서 촬영하면 렌더러와 해상도를 표시한다. 잘못된 저장·모델·입력의 거부 시험은 예상 오류와 예기치 못한 오류를 구분한다.
5. 비슷한 코드를 합칠 때는 같은 데이터의 소유자부터 확인한다. 예를 들어 글꼴 로더는 공유하고, 지형에 식생을 배치할 수 있는지 조회하는 코드는 전투 판정을 바꾸지 않는다. 바뀐 공통 코드의 모든 소비자를 다시 실행한다.

## 실행 전용 소스 만들기

### 건축을 포함한 프로젝트

[실행 파일 기준](../scripts/runtime_files.py)은 지형·그림·건물과 실제로 필요한 임포트 설정을 고른다. 검수 장면, 자동 생성한 UID, GLB에서 추출한 색상 이미지와 그 임포트 설정은 제외한다. Git에 기록된 파일은 [인계 목록](../../../../tests/vistas15/inventory.py), 작업 폴더는 `stage.files(stage.RUNTIME)`으로 집계한다. 두 결과가 다르면 누락 또는 임시 파일 혼입부터 찾는다. 새 모듈은 실행 목록과 재생 사본에 모두 추가한다.

- [전체 진행과 모듈 검사](../../../../docs/vistas15/playthrough.md)를 따른다. 그림·캐시가 없는 프로젝트에서도 지형 조각을 조립한다. 역방향 의존성은 충돌 메시의 재질이나 외부 자원에 간접적으로 생길 수도 있다. 파일명 검색, 독립 로드, 일반 맵의 실제 물리 도형 대조를 함께 쓴다.
- [건축 검수 절차](../../../../docs/vistas15/verify.md)에 따라 가져오기 전후의 목록과 실제 ZIP을 대조한다.
- 새 에셋 브랜치의 기존 맵 파일을 통째로 덮어쓰면 계절 효과가 사라질 수 있다. 원본 기준점과 추가·변경 파일을 먼저 확인한다. 보류된 모델과 검수 전용 카메라는 게임에서 제외한다. 플레이 장면에서 중복 설치와 누락을 모두 확인한다.
- 길목은 같은 좌표에서 전후 지형 폭, 열린 모델과 부속물이 차지한 폭, 실제 캐릭터 왕복을 따로 측정한다. 넓힌 쪽으로 뛰어내린 뒤 복귀할 수 있는지도 본다. 관문이 열리기 전, 열린 뒤, 복귀할 때의 카메라와 진입 조건을 확인한다.
- 건물 발치에서 식생을 걷어내는 공통 코드를 고칠 때는 같은 입력으로 제거 수, 남은 위치와 순서, 원근 전환 경계를 대조한다. 원본 장부와 실제 맵에서 빠진 이유를 구분한다. 새 랜드마크가 시선 자동 선택을 바꾸면 이전 시점도 고정해 다시 찍는다.
- GLB가 임포트 때 추출하는 그림은 원본과 분리한다. 깨끗한 사본에서 임포트한 뒤만 생기는 파일인지 확인하고 원본에 있던 설정과 라이선스를 보존한다. 게임 파일 목록과 내려받은 ZIP 안의 모든 파일 해시를 대조한다.

### 검수한 게임과 인계본 대조

[통합 검수](../../saejae-integration-qa/SKILL.md#launch)에서 사용한 `$run`의 `evidence/sources.json`을 쓴다. 검수 사본을 정리한 뒤에도 이 파일은 남는다. 배포 목록의 파일 수와 임포트 전 경로별 원본 지문을 대조한다. 도구까지 포함한 `sha256` 대신 게임만 담은 `runtime`을 쓴다. 아래 예시는 전달할 ZIP의 절대 경로를 `archive`에 지정한 상태다.

```bash
set -euo pipefail
snapshot="$run/evidence/sources.json"
delivery=$(mktemp -d)
python3 -B tests/vistas15/inventory.py --qa "$snapshot" --copy "$delivery/game" > "$delivery/files.json"
godot --headless --path "$delivery/game" --import
python3 -B tests/vistas15/inventory.py --qa "$snapshot" --check-tree "$delivery/game" > "$delivery/imported.json"
python3 -B tests/vistas15/inventory.py --qa "$snapshot" --zip "${archive:?ZIP 경로 필요}" > "$delivery/zip.json"
cmp "$delivery/files.json" "$delivery/imported.json"
cmp "$delivery/files.json" "$delivery/zip.json"
```

`QA MATCH`는 해당 검수와 게임 파일이 같다는 뜻이다. 기능 통과는 별도 로그로 판정한다. 게임만 남긴 사본에서 [실제 입력 시험](../../../../docs/vistas15/playthrough.md#입력-재생)을 다시 실행해 검수 전용 모델에 대한 의존도 확인한다. 검수 이후 게임을 고쳤으면 새 사본을 만들고 관련 동선을 재시험한다. 전체 측량 자료로 ZIP을 만들 때에도 [포장 도구](../scripts/runtime_zip.py)에 `--qa "$snapshot"`을 함께 준다.

### 기존 지형 측량 인계

`runtime_zip.py`는 측량 시점의 `inputs` 및 `runtime`과 프로젝트를 대조한다. 이 목록에는 검수용 파일이 포함될 수 있다. 이 절차는 기존 측량판을 재현할 때 해당 커밋에서 실행한다.

```sh
tool=.agents/skills/saejae-level-review/scripts
out=$(mktemp -d)
# A~I에서 검증했다. 새 스테이지는 측량기에서 대상 맵과 진행 규칙을 먼저 확인한다.
python3 -B tests/reaudit/space/run.py --out "$out/space.json"
python3 -B "$tool/runtime_zip.py" "$out/space.json" --out "$out/map.zip"
python3 -B "$tool/runtime_zip.py" "$out/space.json" --check "$out/map.zip"
python3 -B "$tool/test_runtime_zip.py"
python3 -m zipfile -e "$out/map.zip" "$out/game"
godot --headless --path "$out/game" --script "$PWD/tests/handoff/font.gd" -- source
godot --headless --path "$out/game" --import
godot --headless --path "$out/game" --script "$PWD/tests/handoff/font.gd" -- imported
```

- ZIP은 프로젝트 밖의 새 파일에 쓴다. 필요 없는 파일, 누락, 변조, 중복 경로, 상위 경로, 심볼릭 링크, 빌드 지문 차이가 있으면 인계하지 않는다. 실패한 산출물 대신 새 이름으로 다시 만든다.
- 공개가 허용되면 동일한 파일을 별도 인계 브랜치나 승인된 배포 위치에 둔다. 실제 다운로드한 ZIP에 `--check`를 다시 적용한다. 저장소 서비스가 만든 상위 폴더 한 겹을 허용한다. ZIP 압축 방식·시간 차이와 내부 파일 해시 차이는 구별한다.
- 새 프로필에서 다운받은 프로젝트를 열고 등록된 모든 스테이지의 전환과 저장·복귀를 확인한다. 다음 스테이지는 그 단계의 진입과 별도 저장 슬롯도 검사한다. 검수 사진과 도구는 전체 저장소에 둔다. 비공개 원화·인증 정보·사용자 프로필을 공개하지 않는다.
- 사용자에게 검수본과 실행본의 주소, 실행법, 조건부 위험과 미측정을 함께 남긴다. 배포판을 확인한 뒤 이번 실행에서 만든 임시 사본만 정리한다.

## 지형과 리소스 경계를 정리할 때

[A~I 전후 대조](../../../../docs/cleanup/README.md)에서 사용한 검사는 외형, 물리, 배치, 플레이를 분리한다. 현 단계의 맵과 교체 규약에 맞게 쓴다.

- 비교할 두 버전에서 같은 Godot 빌드, 그래픽 장치와 깨끗한 프로필을 사용한다. [장면 비교](../../../../tests/handoff/README.md)는 메시, 충돌, 변환, ID와 기준점, 진입 상태를 대조한다. 이 값이 같아도 HUD, 물의 색과 보이는 범위는 눈높이 화면을 따로 비교한다.
- 교체 지면은 레이어와 모양 규약은 맞지만 실제 도착 위치에 설 바닥이 없는 장면으로도 시험한다. [왕복 시험](../../../../tests/collision/README.md)에서 진입 후 가만히 있을 때 자동 재진입이 없는지, 다른 맵에 둔 돌이 살아 있는지, 직접 뒤로 걸으면 돌아오는지 본다. 정상 지면까지 거부하면 실패다. 다음 스테이지는 해당 문과 돌 위치를 별도로 넣는다.
- 길과 절벽의 좌표열은 중간과 끝에 빈 값·짧은 행·문자를 각각 넣는다. 원래 오류를 반환해도 엔진이 별도 스크립트 오류를 남기면 실패다. 이전 `space.json`은 덮어쓰지 않는다. 마지막 검사 함수만 바꿔도 측량과 ZIP 검사를 새로 실행하고, 이전 입력을 재사용했다면 어떤 실행 경로가 같은지 기록한다.
