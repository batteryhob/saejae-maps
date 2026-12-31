# 여름 21개 여울 횡단 근거

`fords.py`와 `fords.gd`는 함께 둔다. 도하 기록을 읽고, 임시 사본에서 Godot으로 지형과 수계를 한 번씩 만들어 발 위치와 대조한다. 플레이어·맵을 재생하지 않는다. `--source`나 로그 원본에는 파일을 만들지 않는다. Linux에서는 Python과 하위 Godot 프로세스를 허용된 CPU 하나에 묶는다.

```sh
python3 -B tests/summer/fords.py --source "$QA/game" --runs "$QA/final/runs" \
    --motor "$QA/motor-final" --out "$QA/final/ford-crossings.json"
```

`tests/summer` 바깥에 두면 `--plans tests/summer`로 경로를 줄 수 있다. `--motor`를 생략하면 패드만 검사한다. 패드 한 방향 이상의 기록이 없는 여울은 `pad.missing`에, 모터 양방향의 근거가 없는 여울은 `motor.unproven_pairs`에 나온다. 두 목록 중 하나라도 비어 있지 않으면 결과를 먼저 저장한 다음 종료 코드 1을 반환한다. 모터는 옵션을 명시할 때만 검사한다.

## 무엇을 세는가

- `pad`는 27개 장면별 계획에 맞춰 `<맵>-<계획>/*/000-map/frames.jsonl` 또는 `.jsonl.gz`를 읽는다. 다른 저장·통합 검사는 제외한다. 무결성은 계획 원문 비교, 실행 기록에 있는 파일별 SHA-256, 틱 번호와 총수, 패드 여부로 확인한다. 실제 좌표를 그대로 쓴다.
- `motor`는 `<맵>/floors.jsonl.positions`를 `floors.jsonl`, `manifest.json`과 대조한다. 시작 위치와 돌 보유를 따로 지정하는 독립 길 시험이다. 기록에 담긴 경로 식별자와 방향, 국소 틱, 발 위치와 접지 여부를 쓴다. 패드 입력 기록에 합산하지 않는다. 같은 여울에서 정방향·역방향 시험 각각이 서로 반대편에 나와야 양방향으로 인정한다.
- 판정은 `Water.zones("ford")`의 지류·하류 거리 범위와 `Water.at(x,z)`를 쓴다. 마른 양안은 `wet=false`, `shore>0`이어야 한다. 물길 가운데의 드러난 바위는 강변에서 제외한다. 양안의 `side` 부호가 반대여야 하며 물 안에서도 중심선을 통과해야 한다. 같은 지류에서 매 틱 연속 접지하고, 패드는 이동 상태가 ground이며, 설계한 길과 일치해야 한다. 전체 기록에서 한 틱 1m 초과 이동은 `tests/spring/qa-ground/segments.gd`의 복귀 감지와 같은 기준으로 제외한다. 물길이 굽어 중심선 부호가 여러 번 바뀌어도 같은 양안 통과는 한 번만 센다.
- `depth_m`는 여울 영역에 든 모든 수계 단면 중 가장 깊은 표본이다. `wade_m`는 설계한 길 중심선을 0.25m 간격으로 읽은 최대 수심이다. 횡단별 `peak_depth_m`는 실제 발의 평면 좌표에서 수면과 하상 사이의 최대 깊이다. `peak_above_feet_m`는 그 수면과 실제 발의 높이 차 최댓값이다. 평탄하지 않은 바닥에서는 캐릭터 충돌체 때문에 이 값들이 조금 다르다.
