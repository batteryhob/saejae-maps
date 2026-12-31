# 2스테이지 실제 입력 검사

Godot 4.7.2와 Python 3.10 이상이 필요하다. 저장소 루트에서 실행한다. Godot은 PATH에 godot으로 등록한다.

```sh
python3 -B tests/spring/qa-travel/suite.py --out /tmp/saejae-qa
```

전체 명령은 d·e·f·cross 네 그룹을 요구한다. 그룹이 빠지면 중단한다. 한 지도만 있는 제작 후보는 다음 명령으로 확인한다.

```sh
python3 -B tests/spring/qa-travel/suite.py --partial --group e --out /tmp/saejae-qa
```

- `--only main`은 선택한 그룹의 main.json만 재생한다. `--source 경로`는 다른 프로젝트를 지정한다. `--check`는 계획 형식과 맵 파일 유무만 확인한다.
- 각 배치는 새 폴더에 게임과 입력을 동결한다. 경로마다 저장·캐시가 독립적이며 같은 계획의 이어하기 단계만 프로필을 공유한다. `--out`을 생략하면 시스템 임시 폴더를 쓴다.
- 패드 이벤트를 60 Hz로 넣고 화면비 16:9의 헤드리스 카메라에서 관찰한다. `--partial`에서는 지정한 실제 출입구에서 시작해 같은 맵에서만 이동·저장·이어하기를 검사한다. 직접 시작, 타이틀 진입과 맵 전환은 결과에서 구분한다.
- `summary.json`의 complete와 failed, 각 `*.review.json`의 바닥·벽 접점·지도·운반·관문 결과를 함께 본다. 실패한 단계의 engine.log, events.jsonl, frames.jsonl과 climb.jsonl이 재현 근거다. 꼬리 광선은 카메라에서 보일 가능성을 측정한다. 실제 화면과 초행 플레이 평가는 별도로 진행한다.

## 다른 스테이지

`suite.py`와 `plans/`는 2스테이지 전용이다. 재생 드라이버 `play.py`와 기록 검수 `review.py`는 `--stage 1`부터 5까지 받는다.

```sh
python3 -B tests/spring/qa-travel/play.py --pad --tail --stage 4 --out /tmp/saejae-qa 계획.json
python3 -B tests/spring/qa-travel/review.py /tmp/saejae-qa/<실행폴더>
```

|스테이지|`rock_suite`의 지물|`quest_only`에서 챙길 수 있는 것|관문|
|---|---|---|---|
|2|kickrock|`f_skirt`|F, 치마|
|3|splash|`g_trace` `h_trace` `i_trace`|I, 흔적 셋|
|4|leaf|`j_story` `l_help`|L, 둘 다|
|5|snow|없음|O, 조건 없음|

3스테이지부터 `rock_suite`는 `--pad`가 있어야 하고 회피 공간과 출구 왕복까지 잰다. 세 맵을 잇는 도구와 일괄 실행은 3스테이지가 [route.py](../../summer/README.md), 4·5스테이지가 [tests/highpass/travel](../../highpass/travel/README.md)에 있다.

## 합본 경로

```sh
python3 -B tests/spring/qa-travel/suite.py --group cross --out /tmp/saejae-qa
```

- `gate-main`과 `gate-walk`는 타이틀에서 새 게임을 선택해 관문까지 진행한다. 닫힌 문에서 돌아가 치마를 회수한 뒤 문에 다시 접근한다. 각각 세 주벽 접촉과 등반 0회를 확인한다.
- `reverse`는 F 입구에서 출발해 닫힌 관문을 확인한 다음 E를 거쳐 D의 시작점으로 돌아간다.
- `stack-0`과 `stack-3`은 발견할 여우 수가 다르다. 소원성취돌 네 개를 모으고 F에서 저장한 다음 새 프로세스로 이어하기를 눌러 치마와 적층을 확인한다. 첫 경로는 D의 돌을 E로, 두 번째는 E의 돌을 F로 운반한다.
- `combined.py`는 각 단계의 저장·전환·관문 순서와 마지막 진행 상태를 대조해 `*.review.json`의 `evidence`에 남긴다. 이 검사는 `suite.py`에서 합본 입력을 실행할 때 적용한다. 한 경로만 고를 때는 `--group cross --only gate-main`처럼 지정한다.

`carry-1-save`는 기도굴 저장까지만 필요한 검사에서 재사용하는 첫 단계다. 해당 단계와 이어하기를 함께 검증하는 경로가 있어 거리와 틱을 합산하면 중복이 포함된다. 검사 시간은 플레이타임 측정에 쓰지 않는다.
