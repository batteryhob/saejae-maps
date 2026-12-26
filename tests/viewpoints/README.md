# 갈림길에서 시야가 열린 폭 재기

[세 경로의 연속 입력](../README.md)을 보완하는 **지정 위치 검사**다. 관찰점을 지정해 캐릭터와 실제 게임 카메라를 놓고 72프레임 동안 안정시킨다. 벽에 부딪혀 당겨지는 카메라를 그대로 쓴다. 달리는 동안의 카메라와 미세한 차이가 생길 수 있다.

저장소 최상위에서 Godot 4.7.2로 실행한다. 아래 셸 예시는 각 경우에 새 프로필과 출력 폴더를 만든다.

```sh
root="$PWD"
out="$(mktemp -d)"
for name in line-a line-b line-c wall-a; do
    mkdir -p "$out/$name"
    FIELD="${name##*-}" DEST="$out/$name" CASES="$root/tests/viewpoints/$name.json" \
      XDG_DATA_HOME="$out/$name/data" XDG_CONFIG_HOME="$out/$name/config" \
      XDG_CACHE_HOME="$out/$name/cache" \
      godot --headless --fixed-fps 60 --path "$root" --script "$root/tests/viewpoints/views.gd"
done
printf '%s\n' "$out"
```

이전 판과 대조할 때는 `--path`에 해당 프로젝트의 디렉터리를 넣고 현재 검사를 그대로 쓴다. 화면이 있으면 `--headless` 자리에 `--resolution 1280x720 --rendering-method gl_compatibility --disable-render-loop`를 넣어 화면도 저장할 수 있다.

- `targets`의 각 항목은 세계 좌표 또는 배치 ID다. ID의 기준점 위 1 m를 기본으로 쓰며, 도래골의 곶감은 기준점 위 0.19 m를 쓴다. 카메라에서 표본까지 가는 광선에 충돌 레이어 1이 걸리지 않으면 `clear`, 카메라 시야 안이면 `in_frame`이다. [비교 기록](../../docs/evidence/viewpoints.json)의 `in_frame_clear`는 둘 다 충족한 표본의 번호다. 번호는 0부터 센다. 캐릭터나 HUD가 덮는 경우는 실제 화면으로 확인한다.
- `line`에서 0~4와 5~9는 곁길 중간과 안쪽을 각각 가로지르는 4 m의 단면이다. 길 설계 중심 고도 위 25 cm에 1 m 간격으로 다섯 점씩 고정했다. 지형이 바뀌어도 같은 점을 본다. 나머지 표본은 벽이나 보상이다. 5개 중 몇 개가 열렸는지는 길의 면적이나 발견 확률을 뜻하지 않는다.
- `wall-a`는 난간벽 밑동 기준 높이에서 1 m 위를 따라 18점을 놓는다. 벽의 첫 두 구간을 각각 8, 10등분해 각 구간의 시작점을 취하고, 충돌면을 피하기 위해 x로 −0.25 m, z로 +0.65 m 옮겼다. `span_px`는 열린 표본 중 가장 왼쪽과 오른쪽의 화면 좌표 차이에 1280을 곱한 값이다. 사이에 가림이 있을 수 있다. 나머지 세 점은 돌출부 두 곳과 장인이다.

관찰 중 `on_floor`와 `drift_m`, `aspect`를 확인한다. 공중에 뜨거나 지정 지점에서 15 cm 넘게 밀려난 경우, 화면비가 16∶9와 다르면 직접 비교에서 제외한다. `views.gd`는 측정값을 남기며 변경의 채택 여부는 자동으로 결정하지 않는다.

## 도래골에서 새밭재까지 직선으로 닿는지 확인하기

```sh
out="$(mktemp -d)"
SPACING=0.5 REPORT="$out/headings.jsonl" XDG_DATA_HOME="$out/data" \
 XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache" \
 godot --headless --fixed-fps 60 --path . --script "$PWD/tests/viewpoints/k43.gd"
python3 tests/network.py slope
```

- 첫 검사는 (75, −154)에 세우고 정북부터 동쪽으로 20°까지 0.5°씩 41회 달린다. 방향 전환과 점프는 없다. `b_p9` 안에 목표 고도 60.1 m와 1.9 m 미만 차이로 접지하면 `reached`, 180틱 동안 8 cm 이상 나아가지 못하면 `blocked`다. 출발점 이탈, 순간이동, 카메라 회전이나 시간 초과는 판정에서 제외하며 실행이 실패한다. 실행 성공은 판정이 끝났다는 뜻이다. `status`별 건수를 [보고서](../../docs/evidence/headings.json)와 대조한다.
- 두 번째 검사는 `b_f20`의 중앙과 좌우로 각각 0.5 m, 1 m 옮긴 선을 돌을 든 채 왕복한다. 마이너스는 오르막을 향한 왼쪽이다. 순방향과 역방향 각각 다섯 건에서 목적지 도달과 돌 소지를 검사한다. `max_underfoot`은 접지 때 관측한 발밑의 최대 기울기다. `air`는 공중에 있던 틱 수다. 두 값은 진단용이고 [결과](../../docs/evidence/slope.json)에서 따로 확인한다.
