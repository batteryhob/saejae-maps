# 소스 정리와 인계 검증

실제 전달 예시는 [A~F 정리 기록](../../../../docs/final/README.md)에 있다. 검수 저장소와 아트팀이 여는 Godot 소스 사본을 분리한다. 인계본은 에디터에서 여는 프로젝트다. 실행 파일이나 Steam 배포 패키지로 표시하지 않는다.

## 지워도 되는 자료 판별

1. 현재 브랜치와 공개한 커밋, 다른 작업 사본, 저장 위치를 대조한다. 사용자 변경, 원본 아트, 미커밋 작업, 세이브, 원본 조사 기록과 라이선스를 보호한다. 메모리와 디스크를 확인하고 중복 출력은 한 사본에만 보관한다.
2. 실제 로드 경로를 확인한다. `preload`, `load`, `extends`, `project.godot`, TSCN 외부 리소스, 문자열로 조립하는 맵·모델 경로, 임포트 설정, 코드가 생성하는 모델과 게임 안 지도를 포함한다. 텍스트 검색 결과 0건만으로 삭제하지 않는다.
3. Markdown, HTML, JSON, CSV, 압축 측정 자료와 봉인 목록에서 참조를 확인한다. 전후 결과가 같다는 증거인 두 파일은 내용이 같아도 남긴다. 예전 커밋 링크만 쓰면 그 커밋의 파일과 해시를 대조한다. 대체 자료가 있는 미사용 중복본과 재생성 가능한 캐시만 제거한다. 정리 전후 변경 목록과 용량을 적는다.
4. 캐시 없는 상태에서 제목과 맵을 열고 한글·입력·저장·전환을 본다. 에디터 임포트 뒤 같은 입력을 다시 실행한다. 서버의 헤드리스 시험만으로 화면을 확인했다고 쓰지 않는다. 가상 화면에서 촬영하면 렌더러와 해상도를 표시한다. 잘못된 저장·모델·입력의 거부 시험은 예상 오류와 예기치 못한 오류를 구분한다.
5. 비슷한 코드를 합칠 때는 같은 데이터의 소유자부터 확인한다. 예를 들어 글꼴 로더는 공유하고, 지형에 식생을 배치할 수 있는지 조회하는 코드는 전투 판정을 바꾸지 않는다. 바뀐 공통 코드의 모든 소비자를 다시 실행한다.

## 실행 전용 소스 만들기

`runtime_zip.py`는 측량 시점의 `inputs` 및 `runtime`과 현재 프로젝트를 대조한다. `stage.py`의 `RUNTIME`은 `project.godot`, `main.tscn`, `maps`, `src`, `fonts`와 필요한 경우 `art`, `pieces`를 포함한다. 새 런타임 폴더가 생기면 측량·재생·판정·패키지 목록을 함께 바꾼다. 측정 전에 이미 들어 있던 미사용 파일까지 자동으로 분류하지 않으므로 목록을 먼저 읽는다.

```sh
tool=.agents/skills/saejae-level-review/scripts
out=$(mktemp -d)
# 현재 A~F에 한해 이 측량기를 그대로 사용할 수 있다.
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
- 새 프로필에서 다운받은 프로젝트를 열고 두 스테이지 전환과 저장·복귀를 확인한다. 다음 스테이지는 그 단계의 진입과 별도 저장 슬롯도 검사한다. 검수 사진과 도구는 전체 저장소에 둔다. 비공개 원화·인증 정보·사용자 프로필을 공개하지 않는다.
- 사용자에게 검수본과 실행본의 주소, 실행법, 조건부 위험과 미측정을 함께 남긴다. 배포판을 확인한 뒤 이번 실행에서 만든 임시 사본만 정리한다.
