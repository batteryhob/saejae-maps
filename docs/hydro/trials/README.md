# 너럭여울 하상 1차 조정 · 게임 화면과 판정

> 아래는 당시 기록이다. [2026-12-28 후속 기술 검수](../../art-review/water/README.md)에서 새 실행본과 남은 조건을 확인한다.

[6B 합류부와 물가 재검사 · 수계 인계 보류](6b/README.md)

[6차 첫 수정본에서 발견한 새 단차와 5차의 같은 좌표 비교](west-6a.md)

[5차 조회에서 확인한 합류 단차](query5.md)

[4차 조회 결과와 다시 고칠 세 곳](query4.md)

[여섯 맵의 진행과 남은 확인 사항](six.md) · [지형 및 아트 배치 조회](land/README.md)

**수계 인계 보류**　2026년 12월 28일 · Godot 4.7.2 · 지도와 충돌만 적용한 개발 화면이다. 물색과 계절 아트는 넣지 않았다. 수면과 수심은 조회용 수치이며 수영, 감속 등 이동 규칙을 추가하지 않았다.

[6개 맵과 공개판 비교](../../integrated/README.md) · [아트팀의 과거 측정](../../reaudit/water/README.md) · [이전 하상에서 발견한 문제](../README.md) · [서쪽 합류부의 설계 근거](../../river/evidence.md)

## 전후의 차이

[수정 전](https://github.com/batteryhob/saejae-maps/tree/13ea70f287184b17a21bed16e2e508786b740948)의 D 파일 해시는 91104365다. [수정 후](https://github.com/batteryhob/saejae-maps/tree/45235bc85a9ff4f51ba1593b2b72f5b4af2dcf60)의 D 파일 해시는 da5431bf다. [수계 3차 조회](https://github.com/batteryhob/saejae-maps/tree/171cedea785a82913a5128bd787020a67c87209a)도 이 지형을 쓴다. 처음 의뢰한 공개판 c999ca3과는 이미 물길이 달라져 있다.

**지형 변경량과 수심은 다른 값이다.** 본류 일곱 곳과 지류 한 곳을 더 깊게 팠다. 아래는 각 소에서 3차 조회가 가장 깊다고 한 표본의 동일 X·Z 지면을 Godot 높이 격자의 실제 삼각형에서 비교한 결과다. 수면은 아직 배치 기준으로 쓸 수 없다. [좌표와 원시 높이](beds.json)

|위치|수정 전 하상(m)|수정 후 하상(m)|낮아진 양(m)|계획 수면(m)|계획 수심(m)|
|---|---:|---:|---:|---:|---:|
|물벼랑 소|48.680|48.680|0.000|49.031|0.350|
|벼랑 위 소|124.204|122.631|1.573|123.421|0.790|
|앞마당 아래 소|48.798|46.640|2.158|47.842|1.201|
|둘째 여울 아래 소|37.606|36.035|1.570|37.155|1.119|
|두 물이 만난 소|12.310|10.881|1.429|11.714|0.833|
|여우등 밑 소|9.083|7.354|1.729|8.330|0.975|
|큰 굽이 소|6.492|4.938|1.555|6.125|1.187|
|물굽이 목 소|6.002|5.059|0.943|5.964|0.905|
|지류 소|20.015|18.643|1.372|19.364|0.721|

폭포 바로 아래의 물벼랑 소는 이 수치에서 지면 변화가 없었다. 낙차 아래 침식 웅덩이와 연결되는 구간은 별도 검수한다.

### 같은 카메라에서 본 지형

[입력 26곳](cases.json) · [수정 전 실제 위치](before/d-views.json) · [수정 후 실제 위치](after/d-views.json) · [정북 상공](north.png) · [고저차](relief.png) · [두 방향에서 본 계곡](sides.png)

52장 모두 게임 카메라의 충돌과 착지까지 기다렸다. 자동 포털 전환만 끄고 지정한 자리에 한 번씩 세웠다. 대응하는 카메라 위치 차이는 모두 0 m다. 구간마다 변화가 화면에서 두드러지는 것은 아니다. 실제 주행은 아래 별도 기록으로 판정한다.

|위치|이전|하상 수정 후|
|---|---|---|
|정북 상공|![이전 지형](../../integrated/views/d-north-after.jpg)|![시험 지형](north.png)|
|벼랑 위 소|![이전 d_pool1](before/d_pool1.png)|![시험 d_pool1](after/d_pool1.png)|
|앞마당 아래 소|![이전 d_pool2](before/d_pool2.png)|![시험 d_pool2](after/d_pool2.png)|
|둘째 여울 아래 소|![이전 d_pool3](before/d_pool3.png)|![시험 d_pool3](after/d_pool3.png)|
|두 물이 만난 소|![이전 d_pool4](before/d_pool4.png)|![시험 d_pool4](after/d_pool4.png)|
|여우등 밑 소|![이전 d_pool5](before/d_pool5.png)|![시험 d_pool5](after/d_pool5.png)|
|큰 굽이 소|![이전 d_pool6](before/d_pool6.png)|![시험 d_pool6](after/d_pool6.png)|
|물굽이 목 소|![이전 d_pool7](before/d_pool7.png)|![시험 d_pool7](after/d_pool7.png)|
|지류 소|![이전 d_pool8](before/d_pool8.png)|![시험 d_pool8](after/d_pool8.png)|
|물벼랑 소|![이전 d_plunge1](before/d_plunge1.png)|![시험 d_plunge1](after/d_plunge1.png)|

## 이동 결과

- [경로 21개](paths.log)에서 주 진행 882.46 m, 도보 1,086.90 m, 역방향 1,085.95 m, 소원성취돌 운반과 저장, 양안 접근 및 도하, 남쪽 출구와 수원 접근이 끝났다. 물을 밟았는지와 물의 깊이는 이 입력만으로 판정하지 않는다.
- [직행 입력 두 건](fork.log)은 실패했다. 이전 기록과 동일하게 5·6단계에서 멎는다. 첫 자리는 (−38.05, 18.98, 122.49)로 바닥이 d_pool8이다. 목표 높이만 바꾼 입력도 (−43.96, 20.48, 120.70)에서 멈췄다. 옛 입력 실패를 다른 입력의 성공으로 지우지 않는다.
- [남쪽 맵 끝 이탈 시도](leap.json)에서 달리기·점프·구르기 640회 중 Z 272 m를 넘은 경우는 0회였다. 가장 멀리 간 위치는 Z 271.50 m였다.
- [지면 검사](d-coverage.json)에서 바닥 84건, 이음 88건, 벽 12건, 정상 4건, 경사 10건을 검사했다. d_s7 역방향 공중 4틱과 d_pool8 중심선에서 1 m 옆 전진 공중 8틱이 기록됐다. 두 경로는 완주했다. 마른 길의 접지 수와 구별한다.
- [진행과 저장 등 여섯 검사](checks.json) 및 [2스테이지 관문 네 경로](gates.json) 통과. 주 진행과 도보로 각각 바로 진입하거나 잠긴 관문을 보고 돌아가도 문이 열렸다. 무안내 초행자의 판단은 미측정이다.
- [공개판과 265개 단면 대조](sections-results.csv) · [검사 수치](sections-results.json) 두 판에서 각각 112,095점을 검사했다. 옛 물색 중심 중 237곳은 현재 길, 21곳은 마당, 7곳만 수로다. 옛 길과 가까운 실측 하상 차이 중앙값은 약 0.65 m다. 261~263번은 길이 더 낮아 둑과 수면이 필요하다.

## 수계 조회에서 다시 볼 위치

[최초 동작판](v1.json)과 [3차 추출](v3.json)은 6개 구간, 996개 단면이다. 각 구간 내부에서 하류로 높아진 계획 수면은 두 판 모두 0건이다. 구간 사이 연결과 폭포는 별도다.

|위치|최초|3차|판정|
|---|---|---|---|
|물가 길·첫·약초 여울|영역 길이 124.47 / 221.46 / 119.26 m, 깊은 소까지 포함|8.09 / 6.56 / 7.35 m, 영역 수심 약 0.12 / 0.13 / 0.21 m|분류 개선. 발밑 수심을 별도로 확인|
|합류|합류로 분류된 단면 0개|10개|지류 끝을 본류 선분에 투영한 거리 16.436 m에서 두 수면이 약 7.6 cm 다르다. 가장 가까운 단면끼리 대조하면 차이가 드러나지 않는다|
|강변|경계 한쪽이 계획 수면보다 2 cm 이상 낮은 단면 44개|5개|실제 개방된 합류부인지 경계가 잘린 것인지 구별 필요|
|중심선|중심이 양안을 잇는 선분에서 2 cm 이상 벗어난 단면 136개|136개|설계 축과 실제 물이 차는 중심선을 구분해야 한다|
|물벼랑|낙차 약 72.67 m|끝과 다음 단면 중심의 간격 2.87 m|발치의 소가 이 사이를 채우는지 확인. 간격만으로 단절을 판정할 수 없다|
|남쪽 턱|낙차 약 2.99 m|선의 끝에서 약 21.1 cm 오름|하상선과 수면선이 섞였는지 확인|

2 cm는 차이를 분류해 표시하기 위한 값이다. 아트 승인 기준은 아니다. 위 표는 이 두 측정본에만 해당한다.

## 나머지 시점 17곳

|카메라|이전|하상 수정 후|
|---|---|---|
|ford-before|[이전 화면](before/ford-before.png)|[수정 화면](after/ford-before.png)|
|mid-low|[이전 화면](before/mid-low.png)|[수정 화면](after/mid-low.png)|
|fork-near|[이전 화면](before/fork-near.png)|[수정 화면](after/fork-near.png)|
|fork-look|[이전 화면](before/fork-look.png)|[수정 화면](after/fork-look.png)|
|back-junction|[이전 화면](before/back-junction.png)|[수정 화면](after/back-junction.png)|
|back-ford|[이전 화면](before/back-ford.png)|[수정 화면](after/back-ford.png)|
|spring-side|[이전 화면](before/spring-side.png)|[수정 화면](after/spring-side.png)|
|target-line|[이전 화면](before/target-line.png)|[수정 화면](after/target-line.png)|
|yard-east-in|[이전 화면](before/yard-east-in.png)|[수정 화면](after/yard-east-in.png)|
|falls-in|[이전 화면](before/falls-in.png)|[수정 화면](after/falls-in.png)|
|fox-mouth|[이전 화면](before/fox-mouth.png)|[수정 화면](after/fox-mouth.png)|
|pool-up|[이전 화면](before/pool-up.png)|[수정 화면](after/pool-up.png)|
|lip-down|[이전 화면](before/lip-down.png)|[수정 화면](after/lip-down.png)|
|south-start|[이전 화면](before/south-start.png)|[수정 화면](after/south-start.png)|
|south-near|[이전 화면](before/south-near.png)|[수정 화면](after/south-near.png)|
|gap-front|[이전 화면](before/gap-front.png)|[수정 화면](after/gap-front.png)|
|gap-back|[이전 화면](before/gap-back.png)|[수정 화면](after/gap-back.png)|
