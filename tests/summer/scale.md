# 3스테이지 규모와 선택 경로 대조

`scale.py`는 이미 수집한 공간 측정과 패드 재생을 읽는다. Python 3.10 이상, 표준 라이브러리, 저장소의 `.agents/skills/saejae-level-review/scripts`가 필요하다. 게임을 실행하거나 판정표를 수정하지 않는다.

## 재측정

저장소 루트에서 `QA`에 검수 자료 폴더를 지정한다. 출력은 새 경로 또는 비어 있는 일반 디렉터리만 받는다. 검수 결과가 들어 있는 디렉터리와 심볼릭 링크에는 쓰지 않는다.

```bash
python3 -B tests/summer/scale.py \
  --runs "$QA/runs" --survey "$QA/space.json" --out "$QA/scale"
```

- `--survey`는 같은 실행본에서 측정한 D~I가 포함된 원본이다. `--prior`는 이전 버전의 같은 측정 파일이며 기본값은 `docs/summer/qa/space.json`이다. 두 실행본 지문이 같으면 기준판 자체의 재측정이다.
- `--plans` 기본값은 `tests/summer`다. G 9개, H 8개, I 10개 계획을 각각 `runs/<소문자 맵>-<계획 파일명에서 .json 제외>/<실행명>/000-map` 한 곳씩과 대조한다. 여러 재시험이 섞였다면 같은 실행본의 한 묶음만 지정한다.
- 각 실행명 아래에 `plan.json`, `manifest.json`, `results.json`이 필요하다. 그 안의 `000-map` 또는 `000-new` 아래에서 `events.jsonl`, `frames.jsonl`을 읽는다. 각 파일의 `.gz`도 허용한다. `--pad` 전체 재생, 실행본 지문, 엔진 버전, 입력 계획, 명령 완료, 연속 물리 틱과 이동 거리 합계를 검증한다.
- `runs/*/*/000-new`에서 타이틀부터 주벽 4개를 오르고 세 흔적만 회수해 관문을 통과한 경로를 찾는다. 여러 개이거나 별도 보관한 경우 `--story`로 해당 실행 폴더나 그 아래의 `000-new`를 지정한다. 해당 기록이 없으면 독립 맵 진입부터 출구 접근까지만 기록하며 `optional_skipped`는 거짓이다. 열린 관문까지의 직행 판정은 남겨 둔다.

## 읽는 법

- `SUMMARY.md`, `comparison.csv`, `aggregate.json`에서 D→G, E→H, F→I와 전판 대비 증감을 확인한다. 지도 경계, 보행 추정 면적, 주동선 밖 여유 공간과 선언된 길 수를 구별한다.
- `runs.json`에 입력 계획, 압축을 푼 이벤트와 프레임의 SHA-256, 접지 이탈, 만난 벽과 상호작용이 남는다. 물웅덩이는 방문한 지물 ID와 마당 ID를 기록한다.
- `direct_m`과 `direct_s`는 맵 전체 본길이다. `side_m`과 `side_s`는 대표 갈림에서 다시 합류할 때까지다. 우회 비용은 같은 양 끝 사이의 `branch.segment_direct`와 `branch.segment_side`를 비교한다. 전체 본길에 선택 경로를 그대로 더하면 중복된다.
- 분기점과 합류점은 실제 접지 프레임의 3차원 좌표로 잡는다. 각 기준점까지 거리와 두 입력 사이의 간격이 모두 측정 격자 한 칸인 1.5m 이내여야 한다. 시간은 물리 틱 차이를 60으로 나눈 값이다. 동선, 보상 또는 벽이 바뀌면 스크립트의 지점과 필수 이벤트, 설명이 유효한지 재검토한다.

## 판정표와 연결

`scale_record.json`은 3스테이지 판정표의 `scale_record` 후보이며 `*-input.json`과 `*-comparison.json`을 참조한다. `--prefix` 기본값은 `docs/summer/technical/scale`이다. 저장소에 반영할 때 일곱 파일을 그 경로에 함께 두고 판정표에서 같은 실행본의 원본 `survey`를 가리킨다. `--prefix`는 저장소 기준 참조 경로만 정한다. 실제 출력은 `--out`으로만 제어한다.

`experience.py`의 12개 지표를 사용한다. 맵별 `losses`는 앞 스테이지 동순번 대비 감소다. 비교 증거의 `losses`는 이 값과 `baseline.json`에 등록된 같은 맵 기준의 감소를 합친다. `baseline_losses`는 등록본이 없으면 전판 비교값을 담는다. `historical_losses`와 `all_losses`에 별도로 지정한 전판 대비 감소와 전체 합집합도 남긴다.

기본 판정은 모두 `open`이다. 다음은 판정을 비워 둔 `review.json` 예시다. `runtime`을 검토한 `space.json`의 지문으로 교체한다.

```json
{
  "stage": 3,
  "runtime": "c7c22fcd119497e6b4f0e034fe2fa363778d3bfaf1c393dcdc2b11c1fc9ccb8c",
  "fields": {
    "g": {"verdict": "open", "comparison_verdict": "open", "observation": ""},
    "h": {"verdict": "open", "comparison_verdict": "open", "observation": ""},
    "i": {"verdict": "open", "comparison_verdict": "open", "observation": ""}
  }
}
```

```bash
python3 -B tests/summer/scale.py \
  --runs "$QA/runs" --survey "$QA/space.json" \
  --review "$QA/review.json" --out "$QA/reviewed-scale"
```

`verdict`는 맵별 규모와 동선, `comparison_verdict`는 감소한 지표의 재검토 결과다. 독립 검토자가 해당 판본과 미해결 사항을 확인하고 근거를 `observation`에 기록한 경우에만 해당 항목에 `pass`를 넣는다. 이때 타이틀 재생과 모든 비교 구간의 합류 증거가 있어야 한다. 실제 초행 기록과 관찰자 메모는 따로 필요하다. 이 도구는 `stage.py`의 전체 검수, 봉인 또는 아트 승인을 수행하지 않는다.
