# 너럭여울의 기본 장식석 9개

이 생성기는 판석, 물돌, 각석을 각각 세 가지 형태로 만든다. [치수표](inventory.csv)의 모델 9개를 하나씩 세면 368정점, 700삼각형이다. 여러 조각을 묶은 추가 모델 12개는 [암반·돌무리 생성기](../granite/README.md)에서 만든다.

- `slab_0~2`는 경사와 깊이가 다른 넓은 판석이다. 들길 가장자리와 풍화된 바위 어깨에 둔다.
- `stream_0~2`는 둥근 물돌이다. 물가에 따라 긁힌 면을 줄이고 밑동을 어둡게 채색했다.
- `shard_0~2`는 서로 다른 방향으로 쪼개진 뾰족한 덩어리다. 돌무더기와 경사에서 큰 형태와 작은 파편을 나눠 쓴다.

형태와 크기는 게임을 위한 설계다. [미국 국립공원관리청의 화강암 설명](https://www.nps.gov/yose/learn/nature/geology.htm)에서 광물색과 절리, 돔과 암봉의 차이를 대조했다. 문경새재의 실제 암종과 분포는 [키트의 지역 근거](../../REFERENCES.md)에서 별도로 다룬다.

## 배치와 재질

모델은 모두 충돌이 없는 ArrayMesh다. 원래 폭은 1m이고 최저점은 원점 아래 0.1m다. 키트의 `field.gd`는 지면 기울기를 일부 반영해 회전하고 폭의 4.8%만큼 원점을 지면 아래로 내린다. 실제 배치 폭은 인스턴스의 확대 비율로 정한다.

`UV`에 계열과 변주, `UV2`에 기준면 위의 상대 높이와 원래 최고점을 기록한다. 최고점은 양수라서 추가 모델의 음수 태그와 겹치지 않는다. `res://art/d/stone/stone.tres`에서 가을과 겨울 색을 일괄 전환한다. 한지 무늬, 공통 재질, 셰이더와 두 개의 include 파일은 키트 최상위 `patch`에서 읽는다.

## 재현 방법

Linux, Bash, GNU coreutils, taskset, Python 3, NumPy, SciPy와 Godot 4.7.2를 사용한다. [검증한 버전](audit/tools.txt)과 [공통 입력 5개의 해시](audit/inputs.sha256)를 보관했다. 아래 명령은 **키트 최상위 폴더**에서 실행한다. 여기에 `generators`와 `patch`가 나란히 있어야 한다.

```bash
KIT="$PWD"
WORK=$(mktemp -d)
bash generators/quarry/generator/rebuild.sh "$KIT/patch" "$WORK/quarry"
(cd "$KIT/patch" && sha256sum -c "$KIT/generators/quarry/audit/inputs.sha256")
(cd "$WORK/quarry" && sha256sum -c "$KIT/generators/quarry/audit/pack.sha256")
cmp "$KIT/generators/quarry/inventory.csv" "$WORK/quarry/audit/inventory.csv"
```

인수를 생략하면 스크립트가 키트 최상위 `patch`와 새 임시 폴더를 자동으로 선택한다. 첫 인수는 위 예시처럼 `patch` 폴더를 권장한다. 기존 명령의 `.../patch/art/hanji.png` 경로도 같은 패치의 입력 파일을 읽는다. 두 번째 인수로 지정하는 출력 폴더는 아직 존재하지 않아야 한다. 실행할 때 실제 출력 경로를 표시한다.

- `$WORK/quarry/stage`는 별도 제작 프로젝트다. 복사한 `make.py`가 이곳에만 `source.json`을 쓴다. Godot은 헤드리스 모드로 가져오기와 저장·재로드 검사를 수행한다. 게임 장면은 열지 않는다.
- `$WORK/quarry/patch/art/d/stone`에 모델 9개가 생긴다. 공통 재질은 원래 패치에 있다. 기존 프로젝트와 입력 파일은 그대로 유지된다.
- `$WORK/quarry/audit`에 치수표, 해시, 로그가 생긴다. [저장 검사](audit/bake.log)에서 법선, 삼각형 방향, 닫힌 모서리, 폭, 높이, 속성 구간과 공통 재질을 확인했다. [기준 모델 해시](audit/pack.sha256)는 검증 당시 키트의 기본 모델 9개와 일치한다.

작업은 CPU 한 개와 nice 16으로 실행한다. 첫 허용 CPU를 기본으로 쓰며 `ROCK_CPU` 환경변수로 바꿀 수 있다. 추가 모델까지 합친 21개 재생성과 재질 검사는 [추가 모델 안내](../granite/README.md)의 명령을 따른다.
