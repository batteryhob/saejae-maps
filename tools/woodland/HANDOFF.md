# 15개 맵 환경 아트 인계

`main`에 A~O의 지형·건축·식생·날씨가 함께 있다. [초기 A~I 이식 안내](https://github.com/batteryhob/saejae-maps/blob/e4152f8fda9b8289b4e27bf1397d30e1b41b6bd8/tools/woodland/HANDOFF.md)는 통합 전 기록이다. 해당 판을 통째로 복원하면 J~O의 작업과 이후 수정분이 사라진다.

## 변경 범위

|작업|바꿀 곳|다시 확인할 것|
|---|---|---|
|산길·등반·수계|`maps/`, `src/geo/`, `pieces/`|실제 이동과 착지, 수면과 강변, 바뀐 지면의 식생 접지|
|지형 채색·붓결|`art/<map>/ground.tscn`, `art/shared/season/`|고정 시점과 보행 시점, 그림 교체 전후의 물리 도형|
|물·폭포|`art/shared/hydro/`, D의 `art/d/site/`|합류부와 낙수점, 수면 방향, 마른 길과 여울|
|수목·관목·풀|[자연물 장부](../../art/WOODLAND.md), [3번과 4번 수형](habits/README.md), [관목 제작](shrubs/README.md)|맵별 종·밀도, 길·벽·기도굴 앞 여유, 시야|
|건물|`art/<map>/<id>.tscn`과 [건축 설치표](../../docs/vistas15/README.md)|기단과 발판 접지, 통과 폭, 접근·복귀, 카메라|

## 재질과 맵 전환

D는 봄 전용 [field.gd](../../art/d/field.gd)에서 식생을 심는다. 나머지 맵은 [grove.gd](../../art/shared/season/grove.gd)를 쓴다. 두 곳에서 파일로 불러온 메시와 재질은 다른 맵과 공유된다. 계절 색, 먹선, 골안개와 식생 지도는 해당 맵의 사본에만 넣는다. D 정자의 풀은 같은 맵의 `resource(key)`에서 가져온다.

`art/d/looks/light/`의 식생 셰이더와 `art/d/stone/`의 바위 원본은 다른 맵에서도 참조한다. D의 전용 배치 자료인 `art/d/site/`와 구분한다. 식생 재질은 `art/shared/plants/*.tres`에서 읽고 눈이 쌓이는 풀과 한겨울 소나무는 맵 사본에 겨울 셰이더를 입힌다.

[숲길 검수 도구](review/README.md)는 복사본에서도 실제 게임과 같은 채색과 날씨를 사용한다. 이전 조명 패치나 검수용 꽃잎을 다시 덮어쓰지 않는다.

건물은 [Built.settle](../../art/shared/season/built.gd)의 결과를 기다린 뒤 후속 작업을 한다. 기다리는 동안 맵이나 건물이 트리에서 빠졌으면 작업을 끝낸다. [빠른 이탈 검사](../../docs/vistas15/verify.md)로 공유 재질과 맵 해제를 확인한다.

## 다시 만드는 순서

1. 바꿀 맵의 ID, 원래 지형과 보호할 길목을 정하고 [배치 조회](../../docs/hydro/api.md)에서 높이·법선·경사를 읽는다. 지형과 수계의 원본은 맵이 소유한다.
2. 지형이 달라지면 해당 맵의 `contact.res`, `wash.res`, 식생 배치와 제외 영역을 함께 대조한다. D의 채색은 `art/d/site/wash.res`를 쓴다. 장부 원본과 생성 결과를 같은 변경에 넣는다. [여름](summer/README.md)과 [가을·겨울](j_o/README.md)의 제작 절차를 구분한다.
3. [식생 전수 검사](../../docs/seasons/vegetation.md), [실제 화면 재현](../../docs/seasons/verify.md), [건축물 교체](../../docs/replacement.md)를 바꾼 범위에 적용한다. 물리 경계 또는 여러 맵이 공유하는 파일을 건드렸다면 [전맵 진행](../../docs/vistas15/playthrough.md)도 확인한다.
4. 그림만 바꿨는데 발판이나 판정이 바뀌면 최초로 달라진 맵을 찾는다. 모형에 맞추려고 맵 진행 규칙이나 검수 기준을 임의로 완화하지 않는다.
