# A~C의 GL 텍스처 누수

원인을 찾아 `art/shared/season/firstlight/firstlight.gd` 한 곳을 고쳤다(2026-12-30 02:57). 누수는 A~C를 열 때마다 2장이었고 지금은 0장이다. A~C 화면은 고치기 전과 바이트까지 같다. D~O에는 같은 문제가 없다.

## 원인

1. `grove.gd`의 `_surfaces()`가 Sky를 세운다. 같은 프레임에 `firstlight.gd`의 `_sky()`가 그것을 버리고 새 Sky를 끼웠다. A에서 재 보니 둘 다 처리 프레임 5였고, 그리기는 그 프레임의 맨 끝이다. 첫 Sky는 한 번도 그려지지 않은 채 해제됐다.
2. Godot 4.7.2의 GL 호환 렌더러는 Sky를 해제할 때 갱신 대기 목록(`dirty_sky_list`)에서 빼지 않는다(`drivers/gles3/rasterizer_scene_gles3.cpp`의 `free()`, 4488행). 다음 그리기의 `_update_dirty_skys()`가 이미 해제된 Sky에 반사 텍스처 두 장(radiance, raw radiance)을 만든다. 주인이 없으니 아무도 지우지 않는다.

349,524바이트는 256×256 RGBA8의 밉맵 전체 크기이고, 256은 Sky의 기본 반사 크기다. 엔진은 큐브맵의 한 면만 적는다. 소스대로 여섯 면을 셈하면 A~C에 한 번 들어갈 때마다 약 4.2 MB가 남는다.

로그마다 달랐던 까닭도 같다. 구판에는 firstlight가 없었다. headless에는 GL이 없다. census는 GL로 뜨지만 `--disable-render-loop`에서 한 번도 그리지 않아 대기 목록을 처리하지 않는다.

## 고친 것

`_air.sky = Sky.new()` 한 줄을 지우고 이유를 주석으로 남겼다. `grove.gd`가 세운 Sky에 반사 크기 32와 새벽 물감만 넣는다. 다른 파일과 검수 도구는 건드리지 않았다.

고친 파일의 SHA-256: `d796c1c0a0e7508f2c02098773ffbd3e915b2fb802b61c898a9cb4fc4426026f`

## 결과

Godot 4.7.2, GL Compatibility, llvmpipe, 1280×720, 개인 사본.

|실행|옛 코드|고친 코드|
|---|---:|---:|
|`nine.gd` A|2장|0장|
|`nine.gd` A→B→C|6장 (`qa/initial/walk/abc.log`)|0장|
|`nine.gd` E→G|해당 없음|0장|
|빈 프로젝트에서 Sky 세 번 교체|6장|0장 (Sky를 두고 물감만 교체)|

- 고친 코드의 `nine.gd` 실행은 모두 `failures=0`이다. A·B·C의 PNG는 옛 코드로 찍은 QA 화면과 `cmp`로 같다.
- 빈 프로젝트에서 첫 Sky를 한 번 그린 뒤에 버리면 0장이다. 그리기 전에 버리는 것이 조건이다.
- D~O에는 Sky를 갈아 끼우는 코드가 없다. 남은 `Sky.new()`는 `grove.gd`와 `art/d/field.gd`에 하나씩이고, 맵이 처음 세우는 것이다. E와 G는 직접 열었고, 나머지는 다른 담당의 통합 이후 GL 로그에서 0장을 확인했다(D·F `thicket/logs/tour_*.log`, H·I·M·N·O `weatherfix/logs/nine-final.log`, J `reed/logs/pairs.log`, K·L `ember/logs/x-*.log`).

## 다시 확인하기

```sh
xvfb-run -a -s "-screen 0 1280x720x24" godot -w --path . --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script tools/woodland/audit/nine.gd -- a /절대/경로/shots > a.log 2>&1
grep -c leaked a.log   # 0이어야 한다
```

누수 문구는 `nine.gd`가 끝난 뒤에 나온다. 누수가 있어도 종료값은 0이고 `failures=0`이므로 로그를 따로 봐야 한다.

## 한계

- 일반 렌더 루프와 실제 그래픽 카드로는 돌리지 않았다. 게임에서도 들어갈 때마다 쌓인다는 판단은 프레임 순서와 엔진 소스에서 나온 것이고, 4.2 MB는 계산값이다.
- 엔진의 결함은 그대로다. 2026-12-30의 Godot master도 같은 코드다. 앞으로 하늘을 바꿀 때는 Sky를 새로 만들지 말고 `sky_material`과 `radiance_size`만 고친다.
