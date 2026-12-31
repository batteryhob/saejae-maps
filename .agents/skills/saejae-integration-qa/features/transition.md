# 맵을 떠나거나 외형을 교체한 뒤의 플레이

## Sub-features

- [Journey](../../../../src/journey.gd)는 도착한 맵의 조작을 허용한다. [외형 조립](../../../../src/view/blockout.gd)과 [지형 표면](../../../../src/view/surface.gd)은 물리 도형을 읽는다. 그림을 바꿀 때 이동 판정은 그대로여야 한다.
- [D의 안개와 식재](../../../../art/d/field.gd)는 지역 재질을 쓴다. [건축 대기](../../../../art/shared/season/built.gd) 중 맵을 떠나면 사라진 정자에 식생을 붙이지 않는다.
- C 송곳니재의 [산군전 입구](../../../../art/c/pass_mist.gd)는 배움에 따른 진입 상태를 안개로 보여 준다. [목조 관문](../../saejae-landmarks/features/gate.md)의 문짝과 구분한다.

## How to get to it (user POV)

1스테이지 C에서 등반 기록 없이 입구에 접근한다. 10 m 이상 벽을 올라 정상에 선 뒤 다시 접근해 안개가 걷히는지 확인한다. 맵을 다시 열면 이미 걷힌 상태여야 한다.

2스테이지 D에서 정자가 보이는 곳까지 걷고 E로 넘어간다. E의 기도굴과 정자를 본 뒤 D로 돌아간다. D에서 바로 나간 경우와 주변 식재가 다 보인 뒤 나간 경우의 안개·접지·조작을 대조한다. 다른 스테이지도 첫 맵에서 두 출입구를 지나 마지막 보스 입구까지 확인한다.

## Driving it with Godot

[통합 실행](../SKILL.md#launch)으로 준비한 한 사본에서 순차 실행한다. 아래 검사는 이탈 시점을 고정하는 장면 전환 시험이다. 검증기에 들어간 [D 이탈](../../../../tests/vistas15/leave_d.gd)과 [물리 도형](../../../../tests/vistas15/collision_digest.gd) 로그를 함께 남긴다.

```bash
python3 "$qa" drive "$run" tests/vistas15/pass_mist.gd
python3 "$qa" drive "$run" tests/vistas15/leave_d.gd
python3 "$qa" drive "$run" tests/vistas15/collision_digest.gd
python3 "$qa" drive "$run" tests/vistas15/collision_digest.gd --immediate
```

- [C의 재방문](../../../../tests/vistas15/pass_mist.gd)은 등반 전 닫힘, 등반을 마친 뒤 열림, 맵 재진입 후 세 겹 모두 열림과 진입 신호 총 1회를 확인한다. 배움은 시험 코드가 직접 설정한다.
- D는 분리한 정자의 자식 0개, 0·1·4틱 모두 해제와 원본 재질 보존, 4틱의 식생 수 양수를 확인한다.
- 일반 전환을 먼저 실행한다. `--immediate`는 같은 사본의 일반 전환과 A~O의 맵별 고정 충돌·상호작용 영역 수와 해시를 자동 대조한다. `MATCH 15`를 확인하고 두 `LOG` 경로의 `scenes.json`과 원본 로그를 함께 남긴다. 같은 엔진에서 아트만 바꾼 두 판은 일반 전환의 `scenes.json`끼리도 `cmp`로 대조한다. 지형 자체를 고쳤으면 의도한 차이와 영향 구간을 기록한다.
- 공유 모듈을 수정하면 개발 저장소에서 [지형만 불러오기와 빈 아트 대조](../../../../docs/vistas15/playthrough.md#지형과-그림의-경계)를 추가한다. 동일 후보를 커밋한 뒤 실행하고 배포용 소스에 빈 장면을 남기지 않는다.
- 진행을 검수할 때 [입력 재생](../../../../docs/vistas15/playthrough.md#입력-재생)으로 미리 정한 출입구, 조건 해금, 보스 진입 신호를 대조한다. 현재 A~O는 타이틀 시작 5회, 맵 전환 10회, 보스 입구 신호 5회다. 추가 스테이지가 생기면 [스테이지 구성](../../../../src/schema.gd)과 독립 검사 목록을 함께 검토한다.

## Gotchas

위 드라이버는 직접 장면을 연다. 자연스러운 접근과 복귀, [기도 후 재실행](save.md), 실제 보스전은 입증하지 않는다. 물리 도형이 같아도 먹선·수면·안개·가림이 같다는 뜻은 아니다. [같은 카메라](camera.md)에서 별도로 비교한다. 빠른 이탈 때에만 발생하는 엔진 오류도 남긴다.
