# 문경새재 · 산에 오르며 달라지는 계절

[게임 카메라와 입력 검증 방법](verify.md) · [이전 아트](../nature/README.md) · [기존 지형과 동선](../preart/README.md)

환경 아트 기준은 `10c0c53`이다. [관목의 수형](shrub-forms.jpg)과 [D·E 강변의 초기 교체 실험](shrubs-d-stage.jpg)은 중간 검토 자료다. 아래는 최종 조합에서 찍은 실제 Godot 화면이다. 각 행의 왼쪽은 낮은 길이고 오른쪽은 산 위의 다른 길이다. 회색 인물과 기둥은 맵 검수용 표시다.

> 이번 검수에서 F 보스 문 시점 두 곳과 물길에서 보는 둔덕의 보완 필요성을 찾았다. 아래 자료는 두 부분을 다시 손보기 전 기록이다.

## 1~3스테이지

|밤에서 새벽|봄꽃과 낙화|여름 장마|
|---|---|---|
|[![1스테이지](gallery/abc.jpg)](gallery/abc.jpg)|[![2스테이지](gallery/def.jpg)](gallery/def.jpg)|[![3스테이지](gallery/ghi.jpg)](gallery/ghi.jpg)|

[같은 위치에서 찍은 밤과 새벽 전후](gallery/abc-pairs.jpg) · [봄 전후](gallery/def-pairs.jpg) · [여름 전후](gallery/ghi-pairs.jpg) · [여름 숲 안쪽 전후](gallery/ghi-more.jpg)

[달과 여명, 낙화](../nature/firstlight.md) · [하늘 교체 시 자원 해제](../nature/leak.md) · [비와 젖은 땅](../nature/monsoon.md) · [장마와 적설 수정](../nature/weatherfix.md)

## 4스테이지 · 노을에서 불탄 산으로

J는 억새와 단풍이 길을 감싸고, K의 높은 길에는 잿빛 땅이 나타난다. L은 산불이 지나간 산이다. [식재 근거](../nature/reed.md) · [화재 전환](../nature/ember.md) · [밑동과 통나무의 접지](../nature/charcheck.md)

![J·K·L의 낮은 길과 높은 길](gallery/jkl-rise.jpg)

## 5스테이지 · 깊어지는 눈

M은 풀이 드러나고 N과 O로 갈수록 설면이 이어진다. 눈은 아트에서만 쌓인다. 원래 걷는 지면과 충돌은 같다. [눈의 양과 바람](../nature/snowdrift.md) · [적설층 경계와 관목의 바람](../nature/weatherfix.md)

![M·N·O의 낮은 길과 높은 길](gallery/mno-rise.jpg)

## 전후 사진과 자료

아래 링크에서 같은 카메라의 왼쪽은 `d6de672`, 오른쪽은 `10c0c53`이다. [식재 전수 조사](vegetation.md)에서 항목별 변화와 의도한 여백을 확인할 수 있다.

|스테이지|보행 뒤|맵별 고정 카메라|
|---|---|---|
|1|[세 맵 비교](gallery/abc-pairs.jpg) · [다른 구간](gallery/abc-more.jpg)|[A](gallery/a-fixed.jpg) · [B](gallery/b-fixed.jpg) · [C](gallery/c-fixed.jpg)|
|2|[세 맵 비교](gallery/def-pairs.jpg) · [다른 구간](gallery/def-more.jpg)|[D](gallery/d-fixed.jpg) · [E](gallery/e-fixed.jpg) · [F](gallery/f-fixed.jpg)|
|3|[세 맵 비교](gallery/ghi-pairs.jpg) · [다른 구간](gallery/ghi-more.jpg)|[G](gallery/g-fixed.jpg) · [H](gallery/h-fixed.jpg) · [I](gallery/i-fixed.jpg)|
|4|[세 맵 비교](gallery/jkl-pairs.jpg) · [다른 구간](gallery/jkl-more.jpg)|[J](gallery/j-fixed.jpg) · [K](gallery/k-fixed.jpg) · [L](gallery/l-fixed.jpg)|
|5|[세 맵 비교](gallery/mno-pairs.jpg) · [다른 구간](gallery/mno-more.jpg)|[M](gallery/m-fixed.jpg) · [N](gallery/n-fixed.jpg) · [O](gallery/o-fixed.jpg)|

[15초 이동 영상](gallery/season-walks.mp4)은 A부터 O까지 각각 게임에서 60틱을 걸으며 얻은 15장을 순서대로 묶었다. 실제 그래픽 카드의 초당 프레임을 나타내지는 않는다.

- [24개 보행과 15개 이동](checks/paths.json) · [고정 카메라 38곳](checks/views.json)
- [349개 단서 시야](checks/gl-sight.json) · [검수 도구와 재현 순서](verify.md)
- [1스테이지](checks/s1.json) · [2스테이지](checks/s2.json) · [3스테이지](checks/s3.json) · [4스테이지](checks/s4.json) · [5스테이지](checks/s5.json)
