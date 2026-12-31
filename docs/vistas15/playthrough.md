# 15맵 진행과 모듈 교체 검사

한 스테이지에서 새 게임을 시작해 중간 위치 지정이나 강제 해금 없이 세 맵을 이어 걷는다. 각 스테이지 마지막 맵에서 보스 진입 신호를 한 번 확인한다. 스테이지마다 새 타이틀과 독립된 저장 프로필을 쓴다. 보스전, 스테이지 사이 전환, 모든 선택 경로와 초행자의 길 찾기는 이 검사의 범위 밖이다.

## 입력 재생

Godot 4.7.2와 Python 3.10 이상, Pillow를 설치한 환경에서 개발 저장소 최상위에서 Bash로 실행한다. 게임 파일 변경분을 먼저 커밋한다. 가져오기 전 게임 파일 목록을 고정하고 검사가 끝날 때까지 각 사본과 로그를 실행한 경로에 보존한다. 실행 인자에 남은 절대 경로가 검사 대상이다.

```bash
set -euo pipefail
out=$(mktemp -d)
echo "$out"
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
qa=tests/spring/qa-travel
python3 -B tests/vistas15/inventory.py --copy "$out/game" > "$out/inventory.json"
cp tests/plans/gate-left.json "$out/1.json"
cp "$qa/plans/cross/gate-main.json" "$out/2.json"
python3 -B tests/summer/route.py > "$out/3.json"
for s in 4 5; do
  python3 -B tests/highpass/travel/route.py --stage "$s" > "$out/$s.json"
done
runs=()
for s in 1 2 3 4 5; do
  python3 -B "$qa/play.py" --pad --tail --stage "$s" --source "$out/game" \
    --timeout 5400 --out "$out/run-$s" "$out/$s.json" > "$out/$s.log"
  runs+=("$(head -n1 "$out/$s.log")")
done
python3 -B "$qa/review.py" --all-stages "$out/inventory.json" "${runs[@]}" > "$out/review.json"
```

[검사기](../../tests/spring/qa-travel/review.py)는 파일 해시, 진입 위치와 포털 순서, 진행 조건, 틱 기록과 종료 신호를 대조한다. 계획에 지정한 이동을 게임패드 입력으로 재생한다. 이동 거리는 캐릭터가 이동한 3차원 거리이며 실제 플레이 시간은 사람마다 다르다.

## 지형과 그림의 경계

지형을 수정하면 같은 입력 경로로 다시 달려 위치 차이를 검토한다. 아트만 바꾸면 지면·벽·기도굴·다리 등 고정 충돌과 상호작용 영역은 그대로여야 한다. 같은 Godot 빌드에서 아래 검사를 변경 전후 한 번씩 실행한다. 두 폴더의 `physics.txt`를 `diff -u`로 대조한다.

```bash
python3 -B tests/vistas15/architecture.py --negative --isolated --bare "$out/inert"
python3 -B tests/skin_check.py --source "$out/game" --adversarial
python3 -B tests/skin_check.py --source "$out/game"
godot --headless --path "$out/game" --import
python3 -B tests/vistas15/inventory.py --check-tree "$out/game" > "$out/imported.json"
cmp "$out/inventory.json" "$out/imported.json"
godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/tests/vistas15/collision_digest.gd" > "$out/physics.log" 2>&1
if grep -m3 'ERROR:' "$out/physics.log"; then exit 1; fi
grep '^SCENE ' "$out/physics.log" > "$out/physics.txt"
test "$(wc -l < "$out/physics.txt")" -eq 15
godot --headless --path "$out/game" --fixed-fps 60 \
  --script "$PWD/tests/vistas15/collision_digest.gd" -- --immediate > "$out/early.log" 2>&1
if grep -m3 'ERROR:' "$out/early.log"; then exit 1; fi
grep '^SCENE ' "$out/early.log" > "$out/early.txt"
cmp "$out/physics.txt" "$out/early.txt"
godot --headless --path "$out/inert" --import
godot --headless --path "$out/inert" --fixed-fps 60 \
  --script "$PWD/tests/vistas15/collision_digest.gd" > "$out/inert.log" 2>&1
if grep -m3 'ERROR:' "$out/inert.log"; then exit 1; fi
grep '^SCENE ' "$out/inert.log" > "$out/inert.txt"
cmp "$out/physics.txt" "$out/inert.txt"
```

- [파일 의존성](../../tests/vistas15/architecture.py)은 명시된 리소스 경로와 맵별 필수 파일을 확인한다. 동적 경로를 추가하면 필수 목록과 누락 검사를 함께 고친다.
- `--isolated`는 지형·이동·진행·상호작용 코드와 물리 장면을 외부 아트나 임포트 캐시 없이 불러온다. `--bare`는 별도 사본에 물리 조각과 게임 코드를 복사하고 맵별 아트 장면 자리에 자식 없는 `Node3D`만 넣는다. 실제 게임에서는 필수 장면이 누락되면 계속 오류로 처리한다.
- [외형 교체](../../tests/skin_check.py)는 A→B→C→B→A를 기본 상태와 맵마다 첫 모닥불의 외형을 비운 상태로 왕복한다. 카메라와 충돌체를 넣는 실패 사례는 따로 검사한다.
- [빠른 장면 교체](../../tests/vistas15/collision_digest.gd)는 조작 가능해진 다음 물리 프레임에 도형 종류, 물리 서버 데이터, 위치·회전·배율, 레이어·마스크와 비활성 여부를 기록한다. `--immediate`는 조작 가능 신호를 받은 자리에서 바로 다음 맵으로 전환한다. 노드 이름은 무시하고 겹치는 도형의 개수는 보존한다. 캐릭터 움직임과 스킨의 시각적 일치는 각각 위의 입력 재생과 [일반 카메라 촬영](verify.md)으로 확인한다.
