# 새재의 하늘에 남긴 붓결

## 15개 맵에서 본 하늘

한 줄에 한 스테이지다. 왼쪽에서 오른쪽으로 읽으면 날이 밝거나 날씨가 깊어지는 순서가 보인다.

[전체 확대](atlas/all.jpg) · [달빛과 은하수](atlas/moon.jpg) · [비구름과 눈구름](atlas/ceiling.jpg) · [같은 자리에서 본 전후](atlas/changes.jpg)

[1. 밤과 새벽](atlas/stage-1.jpg) · [2. 봄볕](atlas/stage-2.jpg) · [3. 장마](atlas/stage-3.jpg) · [4. 노을](atlas/stage-4.jpg) · [5. 눈보라](atlas/stage-5.jpg)

![감돌벼루에서 학둥지봉까지 15개 맵의 하늘](atlas/all.jpg)

### 물안개골의 구름 너머 해

[정자 앞 원본](atlas/mulangaegol.png) · [같은 구도에서 본 전후](atlas/mist-sun.jpg) · [장마 구간 촬영표](atlas/veiled.json)

[장마 하늘](../../art/shared/season/monsoon/sky.gdshader)에서 해의 방위는 맑은 날과 같다. 지난 모음의 물안개골 구도에서 해가 화면 위에 걸려 고도를 47°에서 36°로 낮췄다. 구름 두께와 한지 결에 따라 둥근 가장자리와 옅은 미색이 비쳐 보인다. 지면의 그림자나 골안개는 바뀌지 않는다. [날씨](../../art/shared/season/monsoon/monsoon.gd)의 빗줄기 세기가 0에서 0.16으로 늘어나는 동안 해가 흐려지고 층층폭포 입구에서 사라진다.

촬영표를 아래 명령에 넣고 `for keys in ghi`로 실행해 `bcceb09`와 `f3a13db`를 비교한다. 물안개골에서 해를 등진 시점, 층층폭포의 부슬비, 용추물목의 폭우는 같은 화면이어야 한다.

### 달빛, 빗구름, 눈구름을 그린 기준

- **감돌벼루**에서 [달](../../art/shared/season/firstlight/sky.gdshader) 가까이 놓인 얇은 구름에 은빛을 얹었다. 별마다 중심과 번짐의 크기를 달리했다. 은하수는 묽은 청색과 보라색을 겹쳐 칠한 뒤 가운데 길게 어두운 틈을 남기고 양옆에 작은 별을 모았다. 달과 수평선에 가까울수록 별이 옅어진다. 빛은 하늘과 구름 안에서만 그린다.
- **용추물목**의 [폭우](../../art/shared/season/monsoon/sky.gdshader)는 [세계기상기구의 산악 비층운 사진](https://cloudatlas.wmo.int/images/compressed/5174_main_nimbostratus-pannus_clouds.jpg)에서 하늘을 가득 메운 구름 아래로 낮은 조각구름이 보이는 모습을 참고했다. [비층운의 특징](https://cloudatlas.wmo.int/en/explanatory-remarks-nimbostratus.html)에 맞춰 하늘 위쪽을 진한 먹으로 덮고, 아랫단에는 젖은 붓끝이 번진 자락을 남겼다. 정선의 [〈인왕제색도〉](https://www.heritage.go.kr/heri/cul/culSelectDetail.do?ccbaCpno=1111102160000)에서 흰 안개가 짙은 바위를 나누듯, 구름과 먼 산 사이에 옅은 회색을 남겼다.
- **학둥지봉**의 [폭설](../../art/shared/season/frost/storm.gdshaderinc)은 [강설 사진](https://cloudatlas.wmo.int/en/snow.html)에서 먼 산이 흰 눈발에 묻히는 모습을, 김시의 [〈한림제설도〉](https://www.clevelandart.org/art/1987.187)에서 눈 덮인 봉우리보다 하늘을 더 어둡게 그린 명암을 참고했다. 은회색 바탕에 마른 붓을 비스듬히 끌어 흰 결을 남긴다. 운학문 위와 문 너머에서 바람의 방향과 가까운 획의 크기를 비교할 수 있다.

### 이번 검수 범위

Godot 4.7.2 GL Compatibility에서 게임 카메라로 촬영했다. [15개 대표 시점](atlas/views.json)을 다시 찍으려면 아래 명령의 `shots`에 이 파일의 절대 경로를 넣고 `for keys in abc def ghi jkl mno`로 실행한다. 촬영표에는 각 화면의 이름, 지면의 X와 Z, 방위와 기울기가 있다. 맑은 날과 노을에는 이전에 확인한 하늘을 유지했다. 감투바위재와 노을고개는 첫 시안에서 찍은 같은 장면을 썼다.

전후 비교는 `9900cf3`과 이번 시안의 같은 좌표에서 촬영한 화면 위쪽 490행이다. [밤부터 새벽까지 13곳](atlas/night.json)은 `abc`, [폭우와 눈보라 14곳](../../tests/vistas15/storm.json)은 `nio` 순서로 비교했다. 눈발과 빗줄기가 있는 원본 화면을 그대로 사용했다. 지형과 장면 조명, 강수량은 그대로다. 이번 비교는 정지 화면 기준이며 이동 중의 변화와 기기별 성능은 포함하지 않는다.

## 이전 시안에서 본 폭우와 폭설의 붓결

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
