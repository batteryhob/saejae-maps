# 문경새재 · 산에 오르며 달라지는 계절

> 아래 화면과 ZIP은 건축 통합 이전 계절판이다. [최신 게임과 설치 안내](../../README.md)에서 현재 판을 받는다.

[게임 카메라와 입력 검증 방법](verify.md) · [이전 아트](../nature/README.md) · [기존 지형과 동선](../preart/README.md)

[Godot 4.7.2 프로젝트 ZIP · 92.1 MB](https://codeload.github.com/batteryhob/saejae-maps/zip/7af0d789d88adc62a778d4207629857f8216c39e) · [15맵 한눈에 보기](gallery/season-index.jpg) · [계절 효과 영상](gallery/moving-seasons.mp4) · [15초 이동 영상](gallery/season-walks.mp4) · [풀·꽃·억새 및 나무 전수 조사](vegetation.md) · [새 관목 아홉 종](../nature/checks/thicket-forms.jpg)

**A~O 게임 카메라 검수본** · 아래는 Godot에서 직접 찍었다. 회색 인물과 기둥은 맵 검수용 표시다. 한눈에 보기에서는 한 행이 한 스테이지이고 왼쪽에서 오른쪽으로 진행한다. 아래 개별 비교표의 앞 세 스테이지는 위에서 아래로 세 맵이 이어진다. 가을과 겨울에서는 한 행에 같은 맵의 낮은 길과 높은 길을 담았다. 색감과 빽빽한 정도는 제작자 검토 대상이다.

1. 달이 뜬 산길에서 출발해 오르는 높이와 맵에 맞춰 동이 튼다. 실제 시계와 연동하지 않는다.
2. 봄 세 맵은 밝게 유지한다. 길가에 핀 꽃과 나무 위 꽃, 공중의 낙화를 따로 다뤘다.
3. 여름은 흐림, 부슬비, 폭우로 진행한다. [먹빛이 더 짙어진 장마](../nature/rainlight.md) 속에서도 흰 물줄기와 [암벽의 먹빛](../nature/washfall.md)이 보인다.
4. 가을 초입에는 억새와 단풍을 모았다. K부터 산불의 경계가 드러나고 L은 길 한쪽 사면이 발치부터 능선까지 그을려 있다.
5. 초겨울엔 풀밭이 눈 사이로 드러난다. 산 위에서는 눈이 더 많이 쌓이고 바람에 날리는 눈발도 거세진다.

## 잔불 확인

[게임 화면 6초](gallery/embers.mp4) · [확대 GIF](gallery/ember-detail.gif) · [같은 자리에서 본 밝기 조정 전후 영상](gallery/light-before-after.mp4)

비교 영상의 위는 직전 판이고 아래는 수정한 판이다. 바닥에도 시간에 따른 변화를 넣었다. 벼랑과 바닥의 숯은 지형에 붙어 있고 불빛과 잔광이 변한다. 나무 밑동의 잔불은 별도 효과를 유지한다.

- **비탈에 붙는 모양** · [불씨 전후 사진](gallery/ember-comparison.jpg)은 위가 세로줄이 남아 있던 중간판, 아래가 배포판이다. [L 굽이 36프레임](checks/ember-wall.json)에서 너비 3픽셀 이하인 밝은 조각 중 가장 긴 것의 높이는 중앙값 18.5픽셀에서 6픽셀로 바뀌었다. 화면 오른쪽 비탈 한 곳을 본 수치다.
- **먹선 보존** · [비탈에 맞춰 모양을 조정한 판](../nature/coalbed.md)의 [이전 밝기 사진](gallery/ember-flank.jpg)을 남겼다. 모양을 조정하기 전과 후에 양쪽 모두 식생과 불씨를 끄고 [K와 L 열두 시점](checks/ink-off.json)을 대조했다. 검은 붓획을 포함한 화면이 픽셀 단위로 일치했다.
- **시간 변화** · 그 뒤 [불씨가 달아오르고 식는 시점과 주변 먹빛에 번지는 잔광](../nature/emberpulse.md)을 조정했다. [L 비탈의 같은 사각형에서 각 판의 첫 36장 원본 PNG에 한 번이라도 붉게 나타난 화소를 각각 선별했다](checks/coal-light.json). 화소별 1초 간격 밝기 차이의 평균은 0~255 기준으로 6.0에서 14.8로 커졌다. [배포 영상과 GIF](checks/ember-playback.json)는 각각 90프레임이고 전후 비교는 36프레임이다.

## 1~3스테이지

[장마 색감 조정 전후](gallery/rain-walk.jpg) · [숲과 길 조정 전후](gallery/rain-trail.jpg) · [강둑 보완 전후](../nature/checks/bankfinish-stream.jpg)

각 비교의 왼쪽은 해당 작업 직전, 오른쪽은 직후다. 강둑 보완은 장마 색감 조정 전 단계다. 장마 색감은 물안개 보완 전 기록이다.

|밤에서 새벽|봄꽃과 낙화|여름 장마|
|---|---|---|
|[![1스테이지](gallery/abc.jpg)](gallery/abc.jpg)|[![2스테이지](gallery/def.jpg)](gallery/def.jpg)|[![3스테이지](gallery/ghi.jpg)](gallery/ghi.jpg)|

[같은 위치에서 찍은 밤과 새벽 전후](gallery/abc-pairs.jpg) · [봄 전후](gallery/def-pairs.jpg) · [여름 전후](gallery/ghi-pairs.jpg) · [여름 숲 안쪽 전후](gallery/ghi-more.jpg)

[달과 여명, 낙화](../nature/firstlight.md) · [하늘 교체 시 자원 해제](../nature/leak.md) · [비와 젖은 땅](../nature/monsoon.md) · [장마와 적설 수정](../nature/weatherfix.md)

## 4스테이지 · 노을에서 불탄 산으로

J는 억새와 단풍이 길을 감싸고, K의 높은 길에는 잿빛 땅이 나타난다. L은 산불이 지나간 산이다. [식재 근거](../nature/reed.md) · [화재 전환](../nature/ember.md) · [밑동과 통나무의 접지](../nature/charcheck.md)

[8차와 붓획 조정판의 같은 바위, 굽이와 측면](gallery/ember-flank.jpg)에서 첫 두 화면의 붓자국과 불씨 분포를 비교할 수 있다. [경사에 맞춘 중간 검토](gallery/ember-slope.jpg)

![J·K·L의 낮은 길과 높은 길](gallery/jkl-rise.jpg)

## 5스테이지 · 깊어지는 눈

M은 풀이 드러나고 N과 O로 갈수록 설면이 이어진다. 눈은 아트에서만 쌓인다. 원래 걷는 지면과 충돌은 같다. [눈의 양과 바람](../nature/snowdrift.md) · [적설층 경계와 관목의 바람](../nature/weatherfix.md)

![M·N·O의 낮은 길과 높은 길](gallery/mno-rise.jpg)

## 전후 사진과 자료

아래 링크에서 같은 카메라의 왼쪽은 `d6de672`, 오른쪽은 맵별 최종 검수 화면이다. J~L은 배포판 `7af0d78`, A~I와 M~O는 동일한 아트가 적용된 기준판을 사용했다. [식재 전수 조사](vegetation.md)에서 항목별 변화와 의도한 여백을 확인할 수 있다.

|스테이지|보행 뒤|맵별 고정 카메라|
|---|---|---|
|1|[세 맵 비교](gallery/abc-pairs.jpg) · [다른 구간](gallery/abc-more.jpg)|[A](gallery/a-fixed.jpg) · [B](gallery/b-fixed.jpg) · [C](gallery/c-fixed.jpg)|
|2|[세 맵 비교](gallery/def-pairs.jpg) · [다른 구간](gallery/def-more.jpg)|[D](gallery/d-fixed.jpg) · [E](gallery/e-fixed.jpg) · [F](gallery/f-fixed.jpg)|
|3|[세 맵 비교](gallery/ghi-pairs.jpg) · [다른 구간](gallery/ghi-more.jpg)|[G](gallery/g-fixed.jpg) · [H](gallery/h-fixed.jpg) · [I](gallery/i-fixed.jpg)|
|4|[세 맵 비교](gallery/jkl-pairs.jpg) · [다른 구간](gallery/jkl-more.jpg)|[J](gallery/j-fixed.jpg) · [K](gallery/k-fixed.jpg) · [L](gallery/l-fixed.jpg)|
|5|[세 맵 비교](gallery/mno-pairs.jpg) · [다른 구간](gallery/mno-more.jpg)|[M](gallery/m-fixed.jpg) · [N](gallery/n-fixed.jpg) · [O](gallery/o-fixed.jpg)|

[15초 이동 영상](gallery/season-walks.mp4)은 A부터 O까지 각각 게임에서 60틱을 걸으며 얻은 15장을 순서대로 묶었다. 실제 그래픽 카드의 초당 프레임을 나타내지는 않는다.

## 최종 검수 범위

기준판 [2323c06](https://github.com/batteryhob/saejae-maps/tree/2323c0655b385bbac55644455ff71a5c6a756b0d)에서 A~O를 모두 검사했다. 이후 바뀐 게임 파일은 [4스테이지 전용 셰이더 2개](checks/coal-retake.json)다. [계절 적용 코드](../../art/shared/season/grove.gd)에서 J·K·L에만 이 재질을 불러온다. 세 맵에서 보행 6곳, 고정 시점 9곳, 이동 3개를 다시 검사했다. 다른 열두 맵의 렌더링과 전체 식생 수량은 기준판 기록이다.

- **[관문 확인](../nature/fwindow.md)과 [강둑 보완](../nature/bankfinish.md)** · F의 새 벚나무 한 그루를 빼고 F~I 물길 주변에 낮은 식생 46,723포기를 덧심었다. 이 작업은 [1차 화면](https://github.com/batteryhob/saejae-maps/tree/7ca158ddcd8ff892151320d5df5f8f64aa8d3fcc/docs/seasons)에 대한 재검에서 시작했다.
- **게임 시점** · [보행 24곳과 이동 15개](checks/paths.json), [고정 시점 38곳](checks/views.json)을 1차로 확인했다. 이후 [보행 9곳, 고정 시점 9곳, 이동 4개](checks/bank-retake.json)를 재촬영해 대조했다. [계절 효과와 산불 구역까지 적용한 뒤](checks/weather-retake.json) A~O의 보행 24곳, 고정 시점 38곳, 이동 15개를 다시 검사했다. 사진과 이동 영상은 각 맵의 마지막 촬영분이다.
- **효과별 비교** · [장마 전후 같은 시점](checks/storm-retake.json)과 [여름 단서 노출](checks/gl-storm.json)은 수변 식재를 마친 뒤 물안개를 고치기 전의 중간 기록이다. [장마](../nature/rainlight.md) · [폭포와 물안개](../nature/sprayfall.md) · [낙화와 눈발](../nature/petalswind.md) · [날리는 단풍잎](../nature/maplewind.md) · [영상 촬영 위치](checks/season-clips.json) · [불탄 산과 불티](../nature/flyingcoals.md)
- **단서 노출** · [349쌍 1차 기록](checks/gl-sight.json)에서 [수정한 네 맵의 53쌍](checks/gl-banks.json)을 교체한 뒤 [기준판 전체 349쌍](checks/gl-weather.json)을 다시 재고 [4스테이지 52쌍](checks/gl-coal.json)을 추가로 확인했다. 336쌍은 첫 시점에, 13쌍은 그 자리에서 카메라를 돌리면 보인다. 끝까지 가려진 쌍은 없다. 이는 [단서 표식의 가림 검사](../nature/glsight.md)다. 안개나 빗속에서 플레이어가 실제 단서를 알아차리는지는 따로 판단해야 한다.
- **가상 패드 재생** · 기준판에서 [1스테이지 5개](checks/s1.json) · [2스테이지 5개](checks/s2.json) · [3스테이지 4개](checks/s3.json) · [4스테이지 4개](checks/s4.json) · [5스테이지 2개](checks/s5.json)를 다시 실행했다. 배포판에서 [4스테이지 4개](checks/s4-coal.json)를 다시 재생했다. 실행 ID와 프로젝트 해시를 제외한 결과 요약은 최초 통합본과 모두 일치했다.
- **배포** · [압축 파일과 개별 파일의 SHA-256](checks/package.json)을 검증했다. 게임 파일 77개와 아트 664개다. 공개 ZIP을 새 폴더에 풀고 사용자 데이터를 분리한 뒤 Godot 4.7.2에서 초기 가져오기, 헤드리스 실행, OpenGL 호환 모드 기동을 확인했다. 소프트웨어 그래픽 드라이버가 수직 동기 설정을 지원하지 않는다는 경고가 한 건 있었고 실행 오류는 없었다. 지형과 게임 규칙은 기존과 같다. ZIP을 풀어 Godot에서 `project.godot`을 열고 타이틀에서 좌우로 스테이지를 고른다.
- **한계** · 화면은 소프트웨어 GL로 촬영했다. 실제 게이밍 PC에서의 성능, 긴 전투 중 효과의 가독성과 미술 최종 승인은 남아 있다. 개별 제작 보고서는 해당 공정 당시의 상태를 설명한다. [검수 방법](verify.md)

**산불 작업 중간 기록** · [사면을 태운 범위](gallery/burn-study.jpg) · [붓획에 붙인 첫 시안](gallery/flat-ember-study.jpg) · [세로줄을 걷어 낸 8차 시안](gallery/ember-study-08.jpg)

[관목의 초기 수형](shrub-forms.jpg) · [D·E 강변의 초기 교체](shrubs-d-stage.jpg) · [최초 통합판](../nature/README.md)
