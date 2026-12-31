# 냇물에서 폭포와 소를 거쳐 여울로

## Sub-features

1. [G 지형](../../../../maps/g_data.gd)의 `floors.kind=stream`에서 상류부터 하류까지 하상 중심·고도·양쪽 폭·사면을 정한다. 물이 고일 소, 낮게 넘칠 목, 받쳐 줄 양안, 마른 우회로를 횡단면에 함께 그린다. `g_f1`과 `g_s4`가 만나는 `(-16,232)`에서 길은 9.6 m, 물골은 9.5 m로 적혀 있다. 이 0.1 m는 설계점의 차이다. 수심은 생성된 바닥과 계획 수면에서 다시 잰다.
2. [G 수계](../../../../maps/g_water.gd)의 `const PLAN`에 각 하상을 `rivers.reaches`로 연결한다. 지류의 `into / join`, 구간별 `flows`의 시작·끝 유량(m³/s), `pools`, 길과 교차하는 `fords`를 맞춘다. 예를 들어 `g_s2` 끝 0.24에 `g_s7` 끝 0.10이 합쳐져 `g_s3` 시작은 0.34다. [A의 끝 구간](../../../../maps/a_water.gd)처럼 스미는 근거가 있는 곳만 `sinks`로 처리한다.
3. `falls`에는 윗물과 아랫물, 벽과 소를 연결한다. `g_fall1`은 `g_s1 → g_w1 → g_plunge1 → g_s2`다. [Water.setup](../../../../src/geo/water.gd)은 하류부터 수위를 계산한다. `sections`의 `axis`는 설계선, `bed`는 저점이다. 실제 물가에는 `at(x,z).wet`의 전환, 물살에는 `flowline`, 수직 낙차에는 `falls()`의 `line`과 `fall_at(id,distance)`를 쓴다. 같은 XZ에 윗물과 소가 겹치면 평면 조회가 아래 소를 먼저 돌려줄 수 있다.
4. [Ground._add_banks](../../../../src/geo/ground.gd)는 `DATA.bank`가 있을 때만 낮은 둑을 보정한다. 값은 목표 여유 높이 0.1~0.6 m다. 길까지 잠기거나 물가가 허공에 뜨면 먼저 단면의 저점·굽이·목·벽 발치와 이웃 수로를 고친다. 수정 뒤 지면·절벽·도하 입력을 함께 다시 잰다.

## How to get to it (user POV)

3스테이지 물안개골에서 `g_f1`을 따라 `g_ford1`로 내려간다. 양쪽 둑을 따로 오르고 하류로 비껴 들어가도 빠져나오는지 본다. 상류로 올라 `g_fall1`을 정면과 옆에서 보고, 낙수 직전부터 발밑 소와 다음 굽이까지 물줄기를 따라가며 바닥 노출·뜬 수면·마른 틈을 찾는다.

## Driving it with Godot

```sh
python3 "$qa" drive "$run" tests/hydro/continuity.gd '{output}/g-water.json' g
shore=$(mktemp -d "$run/work/shore-XXXXXX")
cp -R "$project/maps" "$project/src" "$project/project.godot" "$project/main.tscn" "$shore/"
mkdir "$shore/fonts"
cp "$project"/fonts/*.ttf "$shore/fonts/"
python3 -B "$project/tests/summer/shore/check.py" --source "$shore" --out "$run/evidence/shore"
python3 -B "$project/tests/spring/qa-travel/play.py" --source "$project" \
  --pad --stage 3 --out "$run/fords" "$project/tests/summer/g/crossings.json"
```

- [연속성 검사](../../../../tests/hydro/continuity.gd)는 결과 경로와 소문자 맵 ID 순서다. `passed_lines=true`, G~I는 `passed_raw_joins=true`도 요구한다. 하상 저점과 중앙선을 5 cm 이하로 따라가며 `dry=0`, 계획 수면 역상승 0, 실제 조회 역상승 0.003 m 이하를 확인한다. 모든 낙차의 `inlet.matched`, `outlet.matched`가 참이고 끝점 오차가 0.001 m 미만이어야 한다.
- 양안 검사기는 `fonts/`를 통째로 복사하면서 `.godot/imported`는 복사하지 않는다. 위 `shore`에는 [글꼴 로더](../../../../src/ui_font.gd)가 원본 TTF를 읽도록 임포트 메타데이터를 제외한다. 맵과 생성기는 같은 검증 사본을 사용한다.
- [G~I 양안 검사](../../../../tests/summer/shore/README.md)는 성공 종료 뒤에도 `coast.csv`의 `lateral` 후보를 본다. `gap30 / gap150` 양수는 해당 수면보다 바깥 바닥이 낮다는 뜻이다. `*-profiles.json`과 실제 화면으로 벽·다른 물길·낙수구와 열린 틈을 구별한다. 여울 입력은 `results.json`과 틱별 접지·귀환을 본다. 이 입력만으로 폭포 시야까지 통과시키지 않는다.

## Gotchas

- 현재 계획 파일은 A·D·F·G·H·I·J에 있다. 작업 시 `ls maps/*_water.gd`로 갱신한다. [M의 언 물길](../../../../maps/m_data.gd)은 정지한 흔적이다. 계획 파일이 없는 맵에 연속성 검사를 억지로 붙이지 않는다. 흐르는 물이 필요한데 계획이 없으면 수계 미완료로 남긴다.
- [Land](../../../../src/geo/land.gd)는 물길이 하나라도 계획되면 미확정 하상 보호를 일괄 해제한다. 누락된 `stream`을 대조하고 빈 `at` 응답을 마른 땅으로 처리하지 않는다. D 합류부는 [수계 API](../../../../docs/hydro/api.md)처럼 `at`으로 보간한다. 단면 직결이 필요한 맵은 검사 끝에 `--raw`를 붙인다. 물빛·거품·안개로 단절을 덮지 않는다.
