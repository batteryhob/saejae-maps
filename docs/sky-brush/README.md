# 새재의 하늘

[새재의 열다섯 풍경 · 4K 사진](landscapes/README.md) · [풍경 모아 보기](landscapes/all.jpg)

[전체 확대](atlas/all.jpg) · [밤과 새벽](atlas/stage-1.jpg) · [봄볕](atlas/stage-2.jpg) · [장마](atlas/stage-3.jpg) · [노을](atlas/stage-4.jpg) · [눈보라](atlas/stage-5.jpg)

![감돌벼루에서 학둥지봉까지 15개 맵의 하늘](atlas/all.jpg)

각 줄이 한 스테이지다. 왼쪽에서 오른쪽으로 고개를 넘으며 바뀌는 하늘을 읽는다. 모든 화면은 Godot 4.7.2 GL Compatibility에서 게임 카메라로 촬영했다.

## 계절마다 달라지는 붓결

[공통 구름 셰이더](../../art/shared/season/cloud_brush.gdshaderinc)는 산과 소나무에 쓰는 한지 결을 세 가지 크기로 읽는다. 붓 배에는 안료를 두껍게 얹고 끝에서는 획을 끊는다. 카메라가 돌아도 획은 하늘의 같은 방향에 남는다.

- **달밤과 새벽** · [감돌벼루](atlas/moon.jpg)에서는 달 가까이 놓인 얇은 구름에 은빛을 얹는다. 은하수는 청색과 보라색을 엷게 겹쳐 칠한 뒤 가운데 어두운 틈을 남기고 양옆에 잔별을 모은다. [날이 밝아지면](../../art/shared/season/firstlight/sky.gdshader) 별빛이 먼저 사라지고 달이 옅어진다.
- **봄볕과 노을** · [맑은 날](../../art/d/looks/light/summer.gdshader)은 밝은 획 사이에 푸른 하늘을 남긴다. [노을](../../art/shared/season/dusk/sky.gdshader)은 구름 아래쪽에 살구색을 얹고 해 주위를 비워 둔다.
- **장마** · [물안개골](atlas/mulangaegol.png)에서 해는 맑은 날과 같은 방위, 고도 약 36°에 있다. 구름 두께와 한지 결에 따라 둥근 가장자리와 옅은 미색이 비쳐 보인다. [빗발](../../art/shared/season/monsoon/monsoon.gd)이 0에서 0.16으로 늘면 [해](../../art/shared/season/monsoon/sky.gdshader)가 흐려지고 층층폭포 입구에서 사라진다. 하늘에 그린 빛은 지면과 골안개에 영향을 주지 않는다.
- **폭우와 눈보라** · [용추물목과 학둥지봉](atlas/ceiling.jpg)은 하늘 전체가 구름에 덮인다. 비구름 아래에는 먹이 번진 짙은 자락을 남기고, [눈구름](../../art/shared/season/frost/storm.gdshaderinc)은 은회색 바탕에 마른 붓을 비스듬히 끌어 흰 결을 남긴다. 먼 능선으로 갈수록 획이 작고 옅어진다.

비구름은 세계기상기구의 [산악 비층운 사진](https://cloudatlas.wmo.int/images/compressed/5174_main_nimbostratus-pannus_clouds.jpg)에서 낮은 조각구름을, 정선의 [〈인왕제색도〉](https://www.heritage.go.kr/heri/cul/culSelectDetail.do?ccbaCpno=1111102160000)에서 흰 안개가 짙은 바위를 나누는 방식을 참고했다. 눈구름은 [강설 사진](https://cloudatlas.wmo.int/en/snow.html)에서 먼 산이 눈발에 묻히는 모습을, 김시의 [〈한림제설도〉](https://www.clevelandart.org/art/1987.187)에서 눈 덮인 봉우리보다 하늘을 어둡게 그린 명암을 참고했다.

## 같은 구도 다시 찍기

[촬영표](../../tests/vistas15/sky.json)의 맵별 첫 시점이 전체 모음의 구도다. 추가 시점은 달과 별, 물안개골의 앞뒤 하늘, 비가 내릴 때 해가 사라지는 방향, 폭우와 눈보라 속 능선을 확인하는 데 쓴다.

저장소 루트에서 [통합 검증](../../.agents/skills/saejae-integration-qa/SKILL.md#launch)의 Launch와 Doctor를 실행한다. 아래 검사는 그래픽 화면이 필요하다. 화면이 없는 환경에서는 [가상 디스플레이 실행 예시](../../.agents/skills/saejae-integration-qa/SKILL.md#drive)를 따른다.

```bash
python3 "$qa" capture "$run" tests/vistas15/sky.json abcdefghijklmno
```

수정 전후에는 같은 순서로 실행한다. 각 맵의 발 위치와 카메라 방향, 화각을 먼저 대조하고 능선과 구름 사이의 경계를 확인한다. 움직이는 비와 눈, 꽃잎은 촬영 시점에 따라 달라질 수 있다. 화면을 돌릴 때 무늬가 붙어 보이는지는 별도로 확인한다.
