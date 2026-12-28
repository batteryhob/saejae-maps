# 너럭여울 D · 사계절 키트를 다시 얹기 전에

> 아래는 당시 기록이다. [2026-12-28 후속 기술 검수](../art-review/water/README.md)에서 새 실행본과 남은 조건을 확인한다.

**판정은 보류다.** 서쪽 지류의 지형은 이동했고 보행로가 세 곳 달라졌다. 예전 물색을 기준으로 흙길을 파면 길이나 전투 마당이 낮아진다. 예전 키트의 수동 연결부를 그대로 두면 새 물길 옆에 물색이 한 줄 더 생길 수 있다.

[기존 아트 검수](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/ISSUES.md) · [맵 변경 전후 측정표 265행](sections/report.csv) · [단면과 충돌면 대조](sections/report.json) · [원래 의뢰와 실경 근거](../reaudit/water/README.md) · [플레이와 상공](../integrated/README.md)

## 비교 대상

- 아트팀의 [사계절 키트 5a1760b](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/README.md)에 있는 [D 배치](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/maps/d_data.gd)는 [공개판 c999ca3](https://github.com/batteryhob/saejae-maps/blob/c999ca317247564ad048f87db1ae87e5c8aed750/maps/d_data.gd)와 파일 본문이 같다.
- [검수본 7ebf47a](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd)의 D 배치 파일 해시는 `9110436554a9`로 시작한다. 이 지형의 추가 하상 시험과 이번 대조는 구분한다. 아래 결과는 두 배치 파일, 아트 생성 코드, Godot 단면 측정 자료를 대조한 것이다. 검수본에 아트를 합쳐 렌더링하지 않았다.

## 키트의 가정이 어긋나는 곳

|구간|기존 키트 동작|검수본에서 확인한 변경과 인계 사항|
|---|---|---|
|서쪽 지류|[river.py 55–65행](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/design/river.py#L55-L65)에서 물길 중 `d_f5`의 폭과 시작 위치를 조절한다.|[`d_f5`](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd#L79)는 이제 보행로다. [`d_s3`](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd#L82)가 서쪽 지류다. 이전 ID의 보정량을 새 ID에 옮기기 전에 양안과 합류부를 다시 잘라 본다.|
|흙길 옆 임시 물색|[72–89행](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/design/river.py#L72-L89)은 `d_f1`에서 (−45, 97)과 (8, 142)에 가까운 표본을 찾아 별도로 물색을 낸다.|[두 기준점](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd#L53)이 아직 길 위에 있다. 기존 보정은 작동할 수 있지만 현재 지류는 (−9.8, 150.6) 부근에서 하류를 만난다. 옛 잇기 처리를 빼고 새 단면과 비교해야 한다.|
|폭포, 소와 첫 여울|[91–93행](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/design/river.py#L91-L93)은 (−2, −109), (6, 20), (14, 50) 등 고정 좌표로 물색을 잇는다.|[`d_s1`](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd#L66)과 [`d_s2`](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd#L54)는 현재 보행로다. [상부 수로와 소, 아래 본류](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd#L88-L92)의 실제 입출구로 확인한다.|
|아래쪽 물길|[66–71행](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/design/river.py#L66-L71)은 `d_s2`만 물길일 때 남쪽 여백을 만든다.|새 본류는 `d_s6`에서 `d_s7`로, 남쪽 바위 아래를 지나 `d_s8`로 이어지는 배치다. [바위 사이 단면](../outlet/south.md)은 수심을 가정한 시험이다. 실제 수위를 넣고 넘침과 통행을 다시 본다.|
|소나무와 보상 시야|[기존 `d_pine1`](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/maps/d_data.gd#L134) 첫 위치는 X 19.5, Z 26이다.|[검수본의 첫 위치](https://github.com/batteryhob/saejae-maps/blob/7ebf47a9685b2b9b1132b3897b60121bf5b9a399/maps/d_data.gd#L185)는 X 22.3, Z 31이다. 수평으로 약 5.73 m 이동했다. 다른 두 위치는 그대로다. 약초를 향하는 시야, 소나무와 물길 간 간격을 다시 본다.|

[지형 내보내기](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/design/read_map.gd)는 높이 격자, 바닥 종류와 경로 표본, 전투터·기믹·고정물 보호 영역, 벽 선을 읽는다. [기존 폭 계산](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/design/river.py#L51-L57)은 지형 폭에서 시각적 물색 폭을 추정한다. 수위나 실제 수심 판단에 그 값을 사용하지 않는다. 새 수계 API는 아직 이 검수본에서 사용할 수 없다.

## 265개 단면에서 실제로 확인한 차이

[측정 코드](../../tests/hydro/sections.py)와 [Godot 지면 검사](../../tests/hydro/probe.gd)를 보존했다. CSV의 과거 지점을 고정하고 같은 좌표에서 두 판의 지표를 비교했다.

- 옛 물색의 중심이 흙길 중심보다 높은 곳은 기준판 107개, 검수본 110개다. 검수본에서 해당 **265개 위치 중 237개는 길, 21개는 마당, 7개만 수로**다. 즉 과거 중심선의 258개 지점은 새 수로와 맞지 않는다. 110개를 현재 하천의 오르막 수로 세면 안 된다.
- 옛 길 중심에서 가까운 새 수로 저점과의 높이 차이 중앙값은 +0.62 m다. 이는 현재 복구본의 두 위치 간 차이다. 그만큼 땅을 낮췄다는 뜻은 아니다. 길이 더 낮은 곳은 261, 262, 263번이고 각각 −6.3, −4.6, −1.4 cm다. 243개 단면만 옆으로 연장했을 때 실제 수로를 만났다.
- 옛 `d_s1`의 두 위치 사이 표고 증가는 2.80 cm에서 3.34 cm로 달라졌지만 현재 이 구간은 보행로다. 하류로 높아지는 **수면**, 마른 구간, 범람, 합류 수위 불일치를 새 중심선에서 검사해야 한다. 웅덩이 출구의 하상 턱은 수위와 함께 본다.

## 다음 인계 조건

1. 수원과 상단 유입 → 폭포 끝 → 하단 소 → 첫 여울 → 서쪽 지류 합류 → 남쪽 유출 순서로 연결을 확인한다. 낙차 구간을 일반 수로와 분리해 실제 절벽 충돌면에 대조한다.
2. 실개천, 발목 물, 여울, 일반 수로, 암반 소, 폭포 아래 침식 웅덩이, 합류부마다 실제 하상, 수면, 수심, 폭, 양안과 흐름 방향을 같은 버전에서 조회한다.
3. [키트의 보행 대조군](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/ISSUES.md)은 132.07 m 왕복, 2,001틱 접지, 벽 접촉 0회, 마른 폭 최소 2.40 m다. 합류점 연장 시 물을 밟은 86틱은 따로 비교한다. 새 수위에서 반경 35 cm의 캐릭터가 지나는 마른 띠와 의도한 도하 구간을 구분한다.
4. 지면 높이·법선·경사와 절벽·등반·보행·수변·식생·암반·배치 금지 영역을 조회한다. 기도굴과 돌 운반, 복귀, 카메라와 지도 안개를 재시험한다. [사계절 키트의 30개 카메라 검사](https://github.com/batteryhob/saejae-maps/blob/5a1760b3ba38770e0d01b05434495c0230e2c5d9/art-lab/d-kit/CHECKS.md)는 지형을 받은 아트팀이 다시 진행한다.

지형, 충돌, 수면 기준과 조회 정보는 맵팀에서 관리한다. 물결과 색, 포말, 식생, 암반 외형과 계절 효과는 아트팀에서 적용한다. 양쪽 모두 사용자 검수 전이다.
