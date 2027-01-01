# 새재의 하늘에 남긴 붓결

## 폭우와 폭설의 붓결

[두 장 크게 보기](stormview.jpg) · [지난 시안과 비교](storms.jpg) · [겨울 세 맵](winter.jpg) · [용추물목의 폭우](rain.jpg)

- [폭우](../../art/shared/season/monsoon/sky.gdshader)는 파묵에서 착안했다. 젖은 바탕에 먼저 청회색을 퍼뜨리고, 그 위에 진한 먹을 올려 젖은 가장자리에 안료가 고인 것처럼 표현했다. 용추물목의 낮은 길과 조곡관 너머에서 먹구름 아랫면과 먼 능선이 따로 읽히는지 본다.
- [폭설](../../art/shared/season/frost/storm.gdshaderinc)은 흰 종이를 남기는 유백에서 착안했다. 눈구름 사이의 그늘에만 차가운 청색을 얹고, 바람에 끊긴 자리에는 흰색을 남긴다. 공깃돌골의 옅은 눈발은 그대로 두고 윷가락봉 위쪽부터 점차 강해진다. 학둥지봉에서는 운학문 위와 문 너머를 비교한다.
- 두 하늘 모두 시선이 수평에 가까워질수록 가상의 구름층을 멀리까지 보도록 투영한다. 머리 위의 큰 획은 능선 쪽에서 작아지고 색은 산 사이의 공기 빛에 가까워진다. 비와 눈의 양, 안개, 지형 및 조명은 그대로다.

[폭우·폭설 촬영표](../../tests/vistas15/storm.json)의 14개 시점을 Godot 4.7.2 GL Compatibility에서 세 번 촬영했다. 게임 원본은 `b52f588`, 지난 시안은 `e9ef1a9`, 이번 시안은 `8cf721b`다. 비교표는 지난 시안과 이번 시안을 위아래로 배치했다. 공깃돌골은 이번 강도 조정이 적용되지 않는 곳이라 첫 시안의 같은 화면을 썼다. 재현할 때는 아래 명령에서 촬영표를 `storm.json`으로, 맵 묶음을 `nio` 하나로 바꾼다.

## 첫 시안

[봄·노을·새벽 세 장](sky.jpg) · [구름 확대 비교](compare.jpg) · [능선 위 하늘](clear.jpg) · [길과 관문에서](path.jpg) · [밤·폭우·눈](weather.jpg)

![감투바위재와 노을고개에서 본 구름의 변화](compare.jpg)

### 화면에서 볼 곳

- **감투바위재**에서는 밝은 획이 겹치는 자리와 푸른 하늘을 비워 둔 자리를 나눴다. 산마루와 구름 사이에는 좁게 하늘이 보인다. 주흘관 앞에서는 처마 위 흰 붓끝과 기와의 윤곽이 구별되는지 본다.
- **노을고개**에서는 보랏빛 구름 아래쪽에 살구색을 얹고 해 주위는 비웠다. **송곳니재**의 새벽에는 엷은 분홍색이 능선 쪽에서 풀린다.
- **감돌벼루**에서는 별이 보이게 구름을 어둡게 뒀다. **용추물목**의 비구름과 **학둥지봉**의 눈구름은 흐린 하늘의 명도 안에서 붓결을 냈다. **공깃돌골**에서는 맑은 하늘 위로 얇은 눈구름이 겹친다.

[공통 구름 셰이더](../../art/shared/season/cloud_brush.gdshaderinc)는 산과 소나무에 쓰는 한지 결을 세 가지 크기로 읽는다. 넓은 부분에 안료를 겹치고 끝에서는 획을 끊는다. 카메라의 시선 방향으로 하늘 위의 위치를 구한다. 맑은 날·새벽·노을은 획의 형태를 공유한다. 장마와 겨울에는 각 날씨의 구름량과 색을 따라간다.

### 확인한 범위

Godot 4.7.2 GL Compatibility에서 `b52f588`과 `fcb7026`을 같은 카메라로 각각 11장씩 촬영했다. [7개 맵의 시점 목록](../../tests/vistas15/sky.json)과 [게임 카메라 촬영 도구](../../tests/vistas15/shots.gd)를 사용했다. 두 판의 발 위치·카메라 위치·방위·기울기·시야각·지물 검사 결과가 일치했다. 1280×720 원본 PNG의 아래쪽 180행은 11쌍 모두 RGB 값이 같았다. 비교표는 이 PNG에 제목을 붙여 만든 JPEG다.

맑은 하늘을 별도로 960×540에서 촬영해 방위 168°·180°·192°와 87°·107° 사이의 겹친 하늘을 비교했다. 카메라 회전을 보정한 뒤 위쪽 절반에서 같은 방향을 보는 픽셀의 평균 채널 차이는 255 중 0.73~0.89였다. 87°와 447°에서도 구름의 위치가 일치했다. 이 검사는 정지 화면의 위치를 대조한다.

## 같은 구도 다시 찍기

저장소 루트에서 [통합 검증](../../.agents/skills/saejae-integration-qa/SKILL.md#launch)의 Launch와 Doctor를 실행한다. 두 버전 모두 같은 촬영표를 쓰도록 원본을 촬영할 때는 수정판의 `sky.json` 절대 경로를 `SKY_SHOTS`에 지정한다. 맵 순서와 실행 묶음이 바뀌면 눈발과 꽃잎의 위치도 달라질 수 있다.

```bash
shots=${SKY_SHOTS:-"$project/tests/vistas15/sky.json"}
for keys in flc moai
do
  out="$run/evidence/sky-$keys"
  mkdir "$out"
  XDG_DATA_HOME="$run/work/data-$keys" XDG_CONFIG_HOME="$run/work/config-$keys" XDG_CACHE_HOME="$run/work/cache-$keys" \
    xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp' godot --path "$project" \
    --rendering-method gl_compatibility --resolution 1280x720 --audio-driver Dummy \
    --fixed-fps 60 --disable-render-loop --script res://tests/vistas15/shots.gd -- "$shots" "$out" "$keys" game
done
```
