# 문경새재 1~5스테이지 · 자연물 아트

**[맵디자인팀 인계와 통합 방법](tools/woodland/HANDOFF.md)**

`art/af-nature`에서 Godot 4.7.2로 루트의 `project.godot`을 실행한다. 1~3스테이지는 자연물 아트가 적용됐고 4~5스테이지는 맵디자인 검수용 회색 지형이다. `handoff/saejae-jklmno`의 `fd28bc1`에 포함된 원본 75개 파일과 `9eea234`의 아트를 유지한다.

| 스테이지 | 계절 | 맵 |
|---|---|---|
| 1 | 늦겨울부터 해빙기 | A 감돌벼루 · B 도래골 · C 송곳니재 |
| 2 | 봄 | D 너럭여울 · E 겹굽이벼랑 · F 감투바위재 |
| 3 | 여름 | G 물안개골 · H 층층폭포 · I 용추물목 |
| 4 | 가을 · 회색 지형 | J 억새너울 · K 가랑잎골 · L 노을고개 |
| 5 | 겨울 · 회색 지형 | M 공깃돌골 · N 윷가락봉 · O 학둥지봉 |

여름 계곡에는 소나무와 참나무류, 서어나무, 느티나무, 버드나무를 군락으로 심었다. 음지에는 고사리와 비비추, 양지에는 원추리를 배치했다. 세 맵의 수로 20구간과 낙차 11곳은 맵이 제공하는 수면 단면과 벽을 따라 그린다. 하천 양안의 실제 물가를 따라 낮은 풀을 비우고 그 경계에 젖은 바위와 흙의 색을 드러낸다. [여름 배치 재생성과 검증](tools/woodland/summer/README.md)

## 관문과 기도굴

`art/jeongja-vistas`에서는 [성황당·기도굴·서낭돌·석등](grotto/README.md)과 [도래골·감투바위재 홍예다리](hongye/README.md)를 함께 검수한다. 지형과 기도 자리를 바꿀 때는 해당 문서의 접지·통행 검사도 다시 실행한다.

## 자연물 적용 맵 A~I 검사

Godot 4.7.2에서 저장소 루트를 연다. 별도의 사용자 프로필에서 아래 명령으로 맵별 보행과 시점, 계절, 접지 음영, 수관과 줄기 먹선, 가림 처리, 벽과 바위의 먹선 재질, 기본 돌다리와 폭포 윗줄의 연결을 검사한다. G·H·I에서는 물가나 전망을 한 차례, 숲길을 한 차례씩 걷는다.

```sh
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script tools/woodland/audit/nine.gd -- abcdefghi
```

화면이 있는 환경에서는 다음 명령으로 동일한 구간의 실제 플레이 카메라와 HUD를 PNG로 저장한다. 첫 번째 인수를 `ghi`로 바꾸면 여름만 확인한다.

```sh
godot -w --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script tools/woodland/audit/nine.gd -- abcdefghi "$PWD/../saejae-shots"
```

## 가까운 절벽과 바위의 먹선

[인게임 전후 비교](https://saejae-pass.chipperpilot128.chatgpt.site/near)에서 E-RIB1의 앞 벼랑과 E-EDGE1의 이끼 낀 바위를 먼저 본다. 인물을 가리는지와 무관하게 앞면과 뒤편 풍경 사이에 깊이 차가 있으면 선을 긋는다. 바닥과의 접점이나 평평한 길은 둘러싸지 않는다.

- [공통 채색 설정](art/shared/season/sansu.gdshaderinc)에서 나무껍질과 지형의 붓결 대비는 각각 `SS_BARK_STROKE`, `SS_LAND_STROKE`로 조절한다. 둘 다 1.08이다. 윤곽선 농도는 별도로 `SS_TREE_INK` 1.13과 `SS_ROCK_INK` 1.19를 쓴다. 이 배수는 카메라에서 14m까지 적용하고 55m에서 1로 돌아온다. 화면의 전체 밝기나 채도를 바꾸는 값은 아니다.
- [절벽과 바위](art/shared/season/ink_land.gdshader)는 열린 암벽 앞면도 근경에서 선을 그릴 수 있게 하고, 큰 바위의 평평한 윗면은 최소 필압을 유지한다. [배치한 돌](art/d/stone/stone.gdshader)은 실제 폭과 화면 크기를 함께 본다. 작은 돌의 추가 먹선은 10~28m에서 사라지며 자갈은 제외한다.
- [산 그림자](art/shared/season/hills.gdshader)는 그림자 계산에서만 골바닥보다 높이 솟은 지면에 한지 붓결을 반영한다. 플레이 화면의 지형 정점과 충돌은 움직이지 않는다. D의 전용 지면은 공통 채색과 먹선을 사용하고 이 그림자 보정은 쓰지 않는다.
- 줄기와 가지는 인물 바로 앞에서 얇게 비친다. 나무가 겹치면 색이 짙어질 수 있다. 낮은 식생의 가림 규칙은 유지했다. 활엽수 잎은 가까이서 끝이 가늘어지고 작아지면 기존의 둥근 붓점으로 돌아간다.
- A의 레버 다리는 기존 석재 이음매를 유지한다. B·F 홍예다리는 위쪽 보행면의 가로 줄눈을 생략한다. G·H·I에서 벼랑을 넘어가는 폭포는 상류 수면과 폭포 윗줄의 정점을 맞춘다. 레버, 통행, 수위와 물 판정은 맵이 정한 값을 유지한다.

### 실제 화면에서 선 확인

아래 검사는 화면을 그릴 수 있는 Godot 환경이 필요하다. 게임 카메라를 고정하고 검사 대상의 먹선만 숨겨 한 번 더 그린다. 절벽 모서리와 바위 윗면에서 밝기 차이가 0.12를 넘는 픽셀이 각 영역의 1% 이상, 12.5% 미만이어야 통과한다. E의 지형이나 카메라가 바뀌면 [검사 위치와 영역](tools/woodland/audit/near_ink.gd)을 함께 검토한다.

```sh
godot -w --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 --disable-render-loop --fixed-fps 60 --script tools/woodland/audit/near_ink.gd
```

## 이전 A~F 승인본과 비교 자료

[능선과 암벽의 먹선 비교](https://saejae-seasons.chipperpilot128.chatgpt.site/ridge/) · [14개 구간 걷기와 전후 비교](https://saejae-pass.chipperpilot128.chatgpt.site/groves) · [4번 여울](https://saejae-pass.chipperpilot128.chatgpt.site/groves#ford) · [실행 중 확인할 항목](art/WOODLAND.md)

### 능선과 암벽의 먹선

기준 커밋 `2ca927d`에서 아트 파일 30개를 수정하고 9개를 추가했다. 지형과 이동, 충돌, 저장을 담당하는 원본 파일 49개는 그대로다.

- **기본 선폭**은 720p에서 10m 거리 3.1픽셀, 200m 거리 1.2픽셀이다. [공통 셰이더](art/shared/season/sansu.gdshaderinc)의 `ss_brush`에서 조절한다.
- **먹선 농도**는 직전의 옅은 먹선 시험본을 기준으로 배경 산과 암벽에서 1.18배가 됐다. [대상별 설정](art/shared/season/ink.gd)의 `MORE`를 참조한다. 일반 지형은 40m까지 기존 농도이고 80m부터 1.18배다. 거리로 구분하기 때문에 먼 평지의 윤곽선도 진해질 수 있다. 이번 농도 조정에서 선폭과 색, 식생·개별 바위·동굴의 선은 유지했다.
- **날씨 시험**은 [별도 도구](tools/woodland/weather/README.md)에서 C 송곳니재의 가을 노을과 D 너럭여울의 여름비를 재현한다. 기본 계절과 본편 3·4스테이지에는 이 효과를 적용하지 않았다.

### A~F 통합 검수 기록

Godot 4.7.2에서 [14개 지점 검수본](tools/woodland/review/README.md)을 다시 만들었다. 기존판과 14곳의 이동 거리, 나무 표시 단계, 시간대 기록이 일치했다. 별도의 A~F 입력 재생 14개 구간에서 6,000틱 모두 접지를 유지했다. 검수 도구로 찍은 낮 4장, 여름비 6장, 노을 3장은 같은 환경에서 촬영한 외부 시험본 PNG와 일치했다.

이전 옅은 먹선 시험에서 C·D·F 이동 화면 34장의 그리기 호출 합계는 먹선을 넣기 전 28,292회에서 적용 후 48,070회로 늘었다. GL Compatibility와 llvmpipe로 잰 값이다. 상용 GPU의 프레임 시간과 떨림은 아직 확인하지 않았다.

## 바로 실행하기

Godot 4.7.2로 루트의 `project.godot`을 열고 F5를 누른다. 원래 제목 화면에서 시작한다. 개별 맵은 `maps/a.tscn`부터 `maps/o.tscn`까지 열어 F6으로 실행한다.

기존 A~F 14개 지점의 영상과 같은 조명, 봄의 추가 꽃잎, 촬영지 이동 기능은 별도 검수본에만 들어간다. 저장소 루트에서 다음 명령으로 프로젝트 밖에 사본을 만든다. 숫자 1~6으로 맵을 선택하고 대괄호 키로 구간을 옮긴다.

```sh
python3 tools/woodland/review/build.py --game . --out ../saejae-review
godot --headless --path ../saejae-review --import
godot --path ../saejae-review
```

## 파일을 찾을 때

|경로|용도|
|---|---|
|[art/](art/)|게임이 읽는 수종·바위 모델, 채색과 붓결, 풀과 관목, 물길 표현, 이식표와 음영|
|[tools/woodland/](tools/woodland/)|현재 배치 생성기와 회귀 검사, 검수본 제작, 촬영 스크립트|
|[art-lab/](art-lab/)|이전 수종·바위 제작기, D맵 사계절 키트, 과거 실험과 검수 기록|

두 도구 폴더는 `.gdignore`로 게임의 리소스 가져오기 대상에서 분리했다. 실행본을 다른 프로젝트에 옮길 때는 같은 지형인지 먼저 확인한다. 실행용 아트는 `art/`에 있고 재생성과 검수에는 `tools/woodland/`를 함께 가져간다. 지형과 물길이 바뀌면 이전 좌표를 그대로 옮기지 말고 [A~F](tools/woodland/placement/README.md) 또는 [G~I](tools/woodland/summer/README.md) 절차로 배치와 음영을 다시 계산한다.

## 보관 기준

기존 D 키트는 [archive/art/saejae-d-kit](https://github.com/batteryhob/saejae-maps/tree/archive/art/saejae-d-kit), 사계절 실험과 이전 검수 프로젝트는 [archive/art/season-foundation](https://github.com/batteryhob/saejae-maps/tree/archive/art/season-foundation) 태그에 보관한다. 이전 프로젝트는 다른 맵 버전을 기반으로 하므로, 이 브랜치에는 해당 프로젝트의 `art-lab/`만 가져왔다. 최신 성목 이식과 거리별 상세도 변경은 `10ba1d4`에 있다.
