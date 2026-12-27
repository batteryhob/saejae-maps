# 문경새재 물박달나무

## 어떤 곳에 놓을지

[한국관광공사 글](https://korean.visitkorea.or.kr/detail/rem_detail.do?cotid=18cffe5d-c8fe-4ede-a071-8f9711ab49c9)은 물박달나무를 문경새재 생태의 상징으로 소개한다. [대구일보의 현지 취재](https://www.idaegu.com/news/articleView.html?idxno=232298)는 새재 계곡 주변에 흔히 보이는 물박달나무와 상대적으로 드문 박달나무를 구분한다. D맵에서는 물길을 가리지 않는 계곡 위 사면과 길가로 한정해 시야를 확보한다. 초기 간격 제안은 5~8m다. 실제 조사한 자생 간격은 아니다.

## 형태를 어떻게 잡았는지

- [국립수목원 〈물박달나무〉, BRIS 수록](https://www.bris.go.kr/portal/book/childIlustbkDetailPopup.do?menuId=114&ilustbkNo=1054)에서 낙엽성, 곧은 생장, 흰 점이 박힌 회갈색 껍질의 얇은 박리, 작은 가지의 흑갈색, 어긋나는 달걀형 잎과 톱니를 확인했다.
- [코네티컷대 식물 자료](https://plantdatabase.uconn.edu/detail.php?pid=69)는 여러 줄기와 펼쳐진 수관, 노란 단풍색을 기술한다. [국제수목학회 자료](https://www.treesandshrubsonline.org/articles/betula/betula-davurica/)는 조밀한 숲의 길고 곧은 줄기와 높은 수관, 수피의 불규칙한 박리를 설명한다. 이 세트는 길가에 맞춘 비교적 작은 크기다.
- 모델 본체는 두세 줄기가 한 밑동에서 갈라진다. 여섯 마디마다 좌우가 번갈아 달라지는 가지를 두고 작은 가지는 거리에 따라 생략한다. 나뭇잎은 7장씩의 어긋난 잎과 가장자리의 톱니를 수식으로 그린다. 기존 넓은 잎 생성기의 UV 범위만 공유한다. 껍질에는 한지 무늬를 수평과 수직으로 다르게 읽어 엷은 부스러기와 흰 점, 어두운 틈을 낸다.
- 봄의 연두, 여름의 짙은 청록, 가을의 황갈색은 화면 배색에 맞춘 3단 명암이다. 겨울은 잎을 감추고 가지에서 위를 향한 부분에 눈색을 올린다. 바람, 계절색과 눈은 미술 효과다.

## 파일과 사용법

리소스는 Godot 4.7.2 GL Compatibility에 맞췄다. 프로젝트에서 `art/d/birch/birch_<LOD>_<변주>.res`를 읽는다. `birch_bark.tres`는 줄기, `birch.tres`는 잎이다. 두 공유 재질에 `spring`, `autumn`, `winter` 중 해당 계절만 true로 설정한다. 여름은 모두 false다. 잎의 `wind`는 기본 1이다. 외부 의존성은 기존 패치의 `res://art/hanji.png`이다.

| 변주 | 수형 | 원점 위 높이 | 최대 수평 폭 | LOD 0 / 1 / 2 삼각형 |
|---|---|---:|---:|---:|
| 0 | 낮은 두 줄기 | 6.24m | 5.27m | 15,270 / 1,026 / 182 |
| 1 | 높게 갈라진 두 줄기 | 8.12m | 5.34m | 15,270 / 1,026 / 182 |
| 2 | 넓은 세 줄기 | 8.98m | 6.93m | 22,536 / 1,446 / 258 |

크기는 LOD 0의 잎 면을 포함한 기하 경계다. 뿌리는 기준면에서 0.28m 아래까지 내려간다. `inventory.json`에 단계별 범위와 정점 수가 담겨 있다. 경사면에서 뿌리가 뜨는지, LOD 전환 시 수관이 갑자기 작아지는지와 겨울의 잔가지 두께를 별도로 확인한다.

## 다시 만들기

아래 명령은 이 안내서가 있는 폴더에서 실행한다. `ART`는 위 파일이 있는 전체 아트 패치의 art 폴더다. Godot 4.7.2와 Python 3, NumPy를 사용한다. 도구는 임시 프로젝트의 `bake/art/d/birch/`에만 결과를 쓴다. 완성한 .res 파일이 있으면 재생성은 생략할 수 있다.

```bash
ART=/path/to/patch/art
mkdir -p bake/art/d/birch bake/mesh bake/art/d/view
cp "$ART/d/view/clear.gdshaderinc" bake/art/d/view/
cp "$ART/hanji.png" bake/art/
cp "$ART"/d/birch/*.gdshader "$ART"/d/birch/*.tres bake/art/d/birch/
printf 'config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n' > bake/project.godot
python3 -B tools/make.py
godot --headless --path bake --editor --import
godot --headless --path bake --script "$PWD/tools/pack.gd"
godot --headless --path bake --script "$PWD/tools/verify.gd"
```
