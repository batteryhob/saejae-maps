# 2스테이지 재현 방법

모든 명령은 저장소 최상위에서 실행한다. Godot 4.7.2와 Python 3.10 이상을 사용한다. 결과물은 프로젝트 밖에 남기며, 다른 실행과 게임 저장·캐시를 공유하지 않는다. 다음 명령은 화면과 입력에 필요한 설정, 단계별 경계부터 확인한다.

```sh
python3 -B tests/spring/qa-contract/run.py
python3 -B tests/spring/qa-travel/suite.py --check
python3 -B tests/spring/qa-eye/capture.py --stage 2 --dry-run
```

|무엇을 확인할 때|도구|해석|
|---|---|---|
|단계별 진행 상태|[qa-contract](qa-contract/README.md)|의도적으로 손상시킨 저장 사본과 거부 신호를 포함한다.|
|모든 길과 합류부|[qa-ground](qa-ground/README.md)|실제 몸을 각 시험 시작점에 배치한다. 이동 중 순간 이동은 허용하지 않는다.|
|교체와 카메라|[qa-art](qa-art/README.md)|대체 조각과 실패 대조군은 시험 폴더에만 만든다.|
|맵 내 이동과 세 맵 관통|[qa-travel](qa-travel/README.md)|가상 패드를 사용한다. 출입구의 실제 전환과 종료 후 복원은 cross 계획에서 확인한다.|
|물건 발견과 줍기|[qa-sightline](qa-sightline/README.md)|광선이 통하는 시간, 조사 거리와 실제 획득을 구별한다.|
|조망과 상공도|[qa-eye](qa-eye/README.md)|입력 중 촬영, 동선의 특정 좌표에 서서 회전한 장면, 외부 관측을 따로 남긴다.|

화면 캡처는 Linux X11 환경에서 한 번에 한 작업만 실행한다. 재생 원본 전체와 자동 생성한 임시 폴더는 저장소에 추가하지 않는다. 검사기와 입력도 변경될 수 있으므로 결과를 비교할 때는 게임·검사기·입력·카메라·엔진 버전을 같이 확인한다.
