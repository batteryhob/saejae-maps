# 무채색 원형에서 새재의 인공물로

새 지물을 만들 때 [현재 지물별 기준](../features/README.md)에서 가장 가까운 대조군을 고른다. 기존 지물의 위치나 광원만 바꿀 때는 저장소의 가공본을 쓴다.

## 1. 원형을 받기 전에 정할 것

- 실제 대상 맵의 접근·옆·뒤돌아보기 화면 위에서 사람 키와 길 폭을 잰다. 멀리서 찾아갈 실루엣, 처음으로 용도가 읽히는 각도, 가까이서 손이나 발이 닿을 곳을 하나씩 고른다. 석등의 빈 화창, 성황당 선반과 기도굴 입구처럼 비어 있어야 하는 부분을 명시한다.
- 한국 건축 실례에서 지붕 단면과 기둥 간격, 석재 맞춤, 지면에 닿는 부분을 확인한다. [제작 근거 기록](../../saejae-level-review/references/production.md)에 자료와 실제 관찰을 남긴다. 사람이 열고 줍고 통과할 대상은 고정물과 분리해 계획한다.
- 새 무채색 원형이 필요할 때 Higgsfield에 전달할 내용의 예시는 아래와 같다. 기존 모델과 동일한 결과를 보장하는 과거 프롬프트로 취급하지 않는다.

> 대상은 [한국 실례와 용도] 한 점. [실측한 폭·높이와 지지점]을 보존한다. 세운 자세에서 기둥은 수직, 바닥은 수평이며 [통로·화창·선반]은 속이 열린다. 처마를 아래에서 보아도 기와 끝과 서까래가 각각 읽힌다. 균일한 무채색 표면을 쓴다. 채색, 윤곽선, 불빛, 지면, 풀, 사람, 표지와 임의 장식은 빼고 [문짝·놓이는 돌 등]은 따로 만든다.

원형의 정면·측면·아래와 뒤를 확인한다. 바닥 받침이 통로를 막거나 기둥이 기울거나 큰 빈 공간이 메워졌으면 그 단계에서 다시 선택한다. 채택한 작업 ID, 실제 옵션·참조·입력, 원본 GLB 해시와 축, 가공 명령, 결과 해시를 기록한다. 생성 도구의 임시 주소가 끊겨도 승인된 가공본은 저장소에서 읽혀야 한다.

## 2. 모델별 가공 경계를 지킬 것

|대조군|재사용할 처리|새 원형에 맞춰 다시 잡을 값|
|---|---|---|
|[정자](../../../../jeongja/README.md)|가공된 GLB, 다섯 안료, 계단과 기둥 접지, 처마와 적설 처리|계단 +Z, 출입 방향과 마루 높이, 균등 배율. 저장소에는 정자 원본 전체를 재생성하는 전용 도구가 없다|
|[관문과 문짝](../../../../gwan/README.md)|[기와 단면](../../../../tools/gwan/roof.py), [부재 연결](../../../../tools/gwan/joinery.py), [정자의 안료 추출](../../../../tools/gwan/common.py)|기둥 축과 홍예 통로, 문설주 회전축, 철물의 개방 궤적. 기존 원형을 실측해 만든 전용 도구다|
|[성황당·서낭돌·석등·기도굴](../../../../grotto/README.md)|작업 ID, 검증한 원본별 가공 명령과 부재별 분리 방법|입구 축과 절단 높이, 다리 길이, 발광 기준점, 접합 곡선. 원형이 달라지면 기존 해시 검사를 그대로 두고 별도로 가공한다|
|[홍예다리](../../../../hongye/README.md)|아치와 상판 분리, 아래쪽 막힌 면과 접속부, 화강암 안료|양안 높이와 수평 경간, 아래 길 최소 여유, 두 들머리의 보행과 석등 간격|

관문은 정자 GLB와 저장소의 실측값에서 재생성한다. 외부 원형 없이 아래 네 비교가 모두 일치하는지 본다. 설계 변경 시에는 달라진 치수와 부재, 실제 화면 차이를 적는다. 성황당·굴·돌·석등과 B·F 홍예는 원본 해시를 [read_sculpt](../../../../tools/hongye/fit.py)에서 대조하므로 작업 ID만으로 재현했다고 기록하지 않는다. 이들 가공 및 A 홍예 재생성에는 NumPy·SciPy와 `fast-simplification==0.2.0`이 필요하다. 아래 두 블록은 독립적이다. 관문은 NumPy만 있으면 된다.

```bash
candidate=$(mktemp -d "$run/work/gwan-XXXXXX")
python3 -B tools/gwan/build.py "$candidate" &&
python3 -B tools/gwan/doors.py "$candidate" &&
python3 -B tools/gwan/ilju.py "$candidate" &&
python3 -B tools/gwan/summit.py "$candidate" &&
cmp gwan/gwan.glb "$candidate/gwan.glb" &&
cmp gwan/doors.glb "$candidate/doors.glb" &&
cmp gwan/ilju.glb "$candidate/ilju.glb" &&
cmp gwan/summit.glb "$candidate/summit.glb"
```

NumPy와 SciPy가 있고 `fast_simplification`만 빠진 환경에서는 해당 가공 명령에만 다음 임시 경로를 쓴다. `cleanup` 뒤 경로를 재사용하지 않는다.

```bash
deps=$(mktemp -d "$run/work/sculpt-deps-XXXXXX")
python3 -m pip install --only-binary=:all: --no-deps --target "$deps" fast-simplification==0.2.0 &&
PYTHONPATH="$deps" python3 -B -c 'import numpy, scipy, fast_simplification'
```

예를 들어 A의 `python3 -B tools/hongye/lay.py "$ramp"` 앞에 `PYTHONPATH="$deps"`를 붙인다.

## 3. 색이 어긋날 때 확인할 순서

1. **부재와 안료**. [paint.gd](../../../../jeongja/paint.gd)의 `paint`가 찾는 재질 이름은 대소문자까지 `Pine / Maru / Giwa / Granite / Celadon`이다. 등록된 안료와 `BaseMaterial3D.albedo_texture`가 모두 필요하다. 하나라도 빠지면 오류가 발생하고 해당 부재를 숨긴다. 기와 밑에 주황색 쐐기가 보이면 먼저 메시 경계·안료명·서까래 가림을 확인한다.
2. **붓 방향과 음영**. [pavilion.gdshader](../../../../jeongja/pavilion.gdshader)는 UV에서 안료와 붓결을 읽는다. `Posts`의 세로 결, 가로 부재의 장축, 석재의 짧은 사선 결을 맞춘다. `Pantiles / Fascia`의 relief는 −0.19, `RafterEnds / GableEnds`는 +0.21이다. 이 이름과 용도를 확인한 후 해당 재질의 붓 농도를 조정한다. 공통값 변경 시 세 지붕을 전부 비교한다.
3. **먹선과 계절**. [gate.gd](../../../../gwan/gate.gd)의 `_ready`처럼 부재를 선별해 `Ink.trace`를 건 뒤 `Pigments.paint`를 적용한다. 부품이 여럿이면 `trace`의 `body`에 그 한 채의 노드를 넘긴다. 빠뜨리면 부품마다 딴 몸이 되어 겹친 자리에 [선](../../saejae-environment-art/features/brush.md)이 선다. 파일에서 공유한 재질은 먼저 복제한다. 부재와 가동부가 설치된 다음 [Built.settle](../../../../art/shared/season/built.gd)로 같은 맵의 계절에 연결한다. `FALL`은 원본 셰이더의 문자열을 찾아 잔설 처리를 넣으므로 셰이더를 수정하면 눈이 있는 맵에서도 교체 오류를 검사한다. 정자·기도굴·서낭돌·사당처럼 그 뒤에 식생이나 마감을 더하는 경우 `if not await Built.settle(stage, self):`에서 실패하면 즉시 반환한다. 대기 중 맵을 떠난 건물에는 후속 처리를 하지 않는다. D의 안개와 다른 맵의 계절 처리 모두 이 규칙을 따른다. 기와 틈에 검은 이중선, 바닥 가로줄, 지면과 다른 밤빛, 떠 있는 잔설이 남으면 해당 단계로 돌아간다.
4. **용도**. 지붕은 `eaves.py --negative`와 아래에서 올려다보는 게임 화면, 가동부는 실제 진입·개방·복귀, 조명은 소등·점등 시 주변 표면까지 확인한다. [지물별 검사](../features/README.md)와 [게임 카메라 검수](../../saejae-integration-qa/features/camera.md)를 함께 적용한다.
