# 아트 배치용 지형·수계 조회

여름 계곡 G~I의 [강변과 발치](../terrain.md)는 실제 지면에 들어간다. `bank`는 지형 생성 여유 높이이며 수면이나 수심을 만드는 값으로 사용하지 않는다. I의 `i_s1`, `i_s6`은 낙수 직전에 폭이 빠르게 줄어든다. 이곳에서 특히 양안 바깥 25cm까지 현지 수심을 표본화하고 마른 경계에서 메시를 닫는다. `i_s2` 끝은 안전 바위 아래를 지나는 물길이다. 바위 밑과 급류 `i_fall4`는 같은 XZ에도 높이가 여러 개이므로 물줄기 높이는 `fall_at`과 `line`에서 읽는다. `ground.tscn`을 교체할 때의 물 포함 방식은 [외형 시험](../../tests/summer/README.md)을 참고한다.

[여섯 맵 기술 검수](../art-review/README.md) · [D의 실측 결과](../art-review/water/README.md) · [지형](../../src/geo/land.gd) · [물](../../src/geo/water.gd) · [D 계획](../../maps/d_water.gd)

Godot 4.7.2에서 해당 맵의 `playable` 이후 한 번 만들고 맵이 바뀌면 새로 만든다. 좌표는 게임의 X·Y·Z, 수평면은 X·Z, 단위는 m다. 카메라·안개·저장·접지·등반은 이 조회를 읽지 않는다. 넓은 영역은 제작 단계에서 나눠 미리 계산한다. 반환 배열과 사전은 읽기 전용으로 취급한다.

```gdscript
const Land = preload("res://src/geo/land.gd")

func inspect_site(world: Node3D, x: float, z: float) -> void:
    var land = Land.of(world)
    var site: Dictionary = land.at(x, z)
    var reasons: PackedStringArray = land.bars(x, z, "tree", Vector2(3.0, 10.0))
    print(site.pos, site.normal, site.slope, reasons)
    var water = land.water
    for river in water.rivers():
        for id in river.reaches:
            var path: PackedVector3Array = water.flowline(id, 0.1)
            print(id, water.reach(id), path.size())
    for fall in water.falls():
        print(fall.id, water.fall_at(fall.id, fall.length * 0.5))
```

## 어느 높이를 써야 하나

|필요한 정보|조회|주의점|
|---|---|---|
|지면 높이·경사·법선|`land.at(x,z)`의 `pos`, `slope`(도), `normal`|지형 삼각형 기준이다. 절벽의 별도 메시, 상판과 바위 윗면은 같은 XZ에도 높이가 다르다. 여러 층의 실제 접촉은 해당 충돌면을 다시 확인한다.|
|길과 절벽|`path`, `edge`, `area`|길 경계 안쪽은 음수다. `PATH`는 길 폭, `WALK`는 길에서 이어진 보행 경사, `CLIFF`는 가파른 면 또는 벽, `BRINK`는 추락 턱이다. 자동 주행 결과는 별도다.|
|다리와 수위 미정 수로|`deck`, `channel`, `deck_edge`, `channel_edge`|6 m 안의 가장 가까운 ID와 경계까지의 거리다. 범위 밖은 빈 문자열과 INF다. `KEEP`로 발밑을 보호한다. 다리 개폐와 무관하게 상판을 확보한다.|
|나무·바위·풀|`land.bars(x,z,what,size)`|사유가 비어야 후보가 된다. 기본 반경·키는 tree 3/10, rock 2.5/3, low 0/0.5다. 반경 6 m까지 평가한다. 다리에는 수관까지 보고 `path`를, 수위 미정 하상에는 `water`를 돌려준다.|
|넓은 범위|`land.raster(rect,step)`|양수 간격, 서→동 순으로 북쪽 줄부터 셀 중심을 읽는다. 열 수는 `ceil(rect.size.x / step)`이다. `LOW`, `TREE`, `ROCK` 비트가 허용 종류다. 격자는 첫 선별에 쓰고 실제 크기와 자리에서 `bars`를 다시 확인한다.|
|침수·수변·바위|`site.water` 또는 `land.water.at(x,z)`|`wet`이 참인 지점을 수면으로 삼는다. `WATER`, `BANK`, `WORN`은 각각 수면 아래, 젖은 둔덕 후보, 수변 급사면이다. `KEEP`에는 전투터·발차기·상호작용 보호 영역도 포함된다.|

`bars`의 다른 사유는 맵 밖 `edge`, 경사 `slope`, 전투터 `arena`, 발차기 `kick`, 상호작용물 `prop`, 등반벽 `wall`, 지물 `solid`, 끝단 `brink`, 목표 시야 `sight`, 앞길 `ahead`, 카메라 `camera`다. 단독 후보가 여러 개 겹치거나 수관이 자란 뒤에는 카메라와 접근·복귀를 재검사한다.

### 배치 입력과 실패 처리

- `bars`에 허용하는 종류는 `low / tree / rock`이다. 기본 크기 요청은 `Vector2.ZERO`다. 사용자 지정 크기는 유한한 반경 0~6 m와 양의 유한한 높이를 사용한다. 잘못된 종류, 비유한 좌표, 범위를 벗어난 규격은 `["invalid"]`가 되어 배치에서 제외된다.
- `raster`에 양의 크기를 가진 사각형과 유한한 양의 간격을 전달한다. 잘못된 입력으로 빈 배열이 오면 배치를 멈추고 매개변수를 확인한다. 자동 채우기는 작은 타일 단위로 나눠 실행한다.
- `kick`은 같은 전투터 ID의 모닥불 또는 돌에서 해당 표적까지 반폭 2 m를 비운다. 근처 다른 전투터와 섞지 않는다. 전투터 전체가 비어 있어도 모든 발차기 선에서 이 사유가 잡히는지 검사한다.

## D 수계 사용 순서

1. `water.rivers()`에서 `id / reaches / into`를 읽는다. `reach(id)`는 `river / up / down / fall / meets / length`를 준다. `meets`는 지류가 합쳐지는 받는 구간의 거리다. `sections(id)`는 상류에서 하류 순이다. 낙차를 받는 구간은 설계선 앞까지 연장돼 첫 `run`이 음수일 수 있다.
2. `section(id,run)`은 인접 단면을 보간한다. `left / right`는 하류를 볼 때의 양안, `width`는 단면 폭, `axis`는 설계선의 땅, `center`는 양안의 기하 중앙, `bed`는 탐색 폭에서 가장 낮은 지면 표본이다. `surface / depth`는 단면 계획 수위와 저점 수심이다. `dir / flow / speed / slope / froude`는 방향, 유량(m³/s), 유속(m/s), 기울기, 프루드 수다.
3. 물결과 소리의 위치는 `flowline(id,0.1)`의 실제 수면을 따른다. `true`를 세 번째 인자로 주면 하상 저점의 수직 위를 따른다. D 합류부의 단면 중앙과 실제 수면에는 최대 약 5.2 cm 차이가 난다. D의 단면끼리 따로 이으면 젖은 폭 안에서 최대 5.79 cm까지 벌어진다. [대조 기록](../summer/qa/d-regression.json)에서 `d_s3.receiver`를 참고한다. 표면 메시를 만들 때 양안 사이와 양쪽 여유 폭 0.25 m까지 `at`을 조회하고, `wet`이 바뀌는 경계는 좁혀서 지면에 붙인다. `axis`를 물의 위치로 쓰지 않는다.
4. `at`은 근처 계획이 없으면 빈 사전이다. 조회 반경은 기본 9 m다. `reach / run / side`는 근처 구간, 진행 거리, 왼쪽이 양수인 횡방향 거리다. `surface / ground / depth / wet / dir / speed / kind`는 그 위치의 결과다. 마른 점은 수심 0이며 수위는 주변 물의 참고값이다. `shore`는 물가까지의 근삿값으로 젖은 면에서 음수다. 실제 외곽선은 `wet`과 지면을 쓴다.
5. `zones(kind)`에서 `pool / plunge / ford / join / riffle`을 찾는다. `parts`별 `reach / from / to / outline`이 영역이다. 도하는 `path / across / wade`로 길 ID, 젖는 길이, 길 중심 최대 수심을 읽는다. 일반 수로는 `rill / brook / main`으로 구분한다.
6. `falls()`의 `top / foot / drop / width / wall / axis / pool / length / line`을 쓴다. 벽을 타는 폭포에서 `axis`는 `wall.point(axis, y)`에 넣는 가로 거리다. `line` 안의 `pos / run / free / wet`은 위치·누적 3D 거리·자유 낙하 여부·미끄러운 암벽 범위다. `fall_at(id,distance)`는 길이 범위에 맞춘 `pos / dir / free` 등을 준다. 상단과 소가 겹치면 `at(x,z)`는 아래 소를 먼저 돌려준다. `kind=fall`의 `depth`는 4 cm 모델 물막 두께다. 실제 폭포의 수심이나 고도는 평면 조회로 복원할 수 없다.

계획 수위는 `maps/<맵>_water.gd`가 있는 맵에만 있다. 판본 2662440에서는 D·G·H·I·J다. 파일이 생기면 이 조회와 [물 교체](../replacement.md)가 함께 따라가므로 맵 목록을 따로 고치지 않는다. 같은 판본의 A `a_f28/a_f29`, F `f_f24/f_f25`, M `m_s1/m_s2`에는 계획이 없어 미확정 하상 보호만 적용된다. 이 보호는 맵에 강이 하나라도 계획되면 모두 꺼지므로 `stream` 바닥을 빠짐없이 계획에 넣는다. M은 [흐르지 않는 언 물길](../winter/m.md)이고 B·C·E·K·L·N·O에는 `stream` 바닥이 없다. 빈 응답을 건조 판정으로 사용하지 않는다. 기존 아트 키트의 `d_f5` 폭 보정이나 `d_f1` 수동 연결은 해제하고 `d_s3` 지류와 새 본류를 읽는다. 물색·거품·계절·조경은 아트 쪽에서 이 기준에 맞춰 작업한다.
