# 게임에 넣은 195개 메시의 재현 경로

키트 루트에서 실행한다. Godot 4.7.2와 Python 3, NumPy를 사용한다. 소스가 없는 팀원은 하층 식생·돌·물박달·전용 소품을 별도로 확인할 수 있다. 나무 8종은 가져오기를 끝낸 아트 사본이 있어야 한다. 각 폴더의 설명에 사용하는 단위와 참고 자료가 있다.

| 묶음 | 형태 | 파일 | 이번 검사 |
|---|---:|---:|---|
| 소나무·참나무·산벚·단풍·황엽과 정상 단풍 | 16 | 46 | 정점 배열·재질 비교 |
| 느티나무·서어나무·수양버들형 | 9 | 27 | 정점 배열·재질 비교 |
| 물박달 | 3 | 9 | 9개 파일 재생성·바이트 비교 및 표면 검사 |
| 풀·관목 등 하층 11분류 | 33 | 84 | 파일별 해시와 지오메트리 검사 |
| 대숲·열매 관목·달뿌리풀 | 5 | 8 | 정점 배열·재질 할당 여부 |
| 기본 장식석 | 9 | 9 | 재생성 후 바이트 비교 |
| 자갈밭·너덜·물가 너럭암·풍화암 | 12 | 12 | 재생성 후 바이트 비교 |

변주와 거리 단계는 별개다. 예를 들어 느티 한 수형은 거리마다 3개 파일을 쓴다. 기본 장식석과 신규 장식석은 한 묶음이 한 파일이다. 교목과 풀의 개체 수는 여기서 세지 않는다. 각 모델과 삼각형 수의 대응은 [분류별 대장](../audit/groups.csv)과 [파일별 대장](../audit/files.csv)에 있다.

## 실행 예

아래는 Linux bash 기준이다. 결과 폴더는 기존 프로젝트 밖의 새 위치를 사용한다. `game`은 키트의 `preview.py`로 만든 뒤 가져오기를 끝낸 사본이다.

```bash
game=/path/to/saejae-review
out=/path/to/new-build-results
mkdir -p "$out"
bash generators/pineyard/tools/rebuild.sh "$game" "$out/trees"
bash generators/streamtrees/tools/rebuild.sh "$game" "$out/streamtrees"
python3 -B generators/newmount/check_kit.py "$out/plants"
bash generators/features.sh "$out/seasonal"
```

- [물박달](birch/README.md)의 명령은 해당 폴더를 임시 복사한 뒤, `ART`를 키트 안의 `patch/art` 절대 경로로 바꿔 실행한다.
- [기존 장식석](quarry/README.md)과 [추가 장식석](granite/README.md)의 개별 명령에는 검수표와 노출 면적 측정 과정도 있다.
- [솔숲과 단풍](pineyard/README.md), [물가의 나무](streamtrees/README.md), [들풀과 꽃](brushmeadow/README.md), [추가 하층식생](newmount/README.md)에서 조형 의도와 수형을 확인한다.
- `features.sh`는 임시 프로젝트에서 대숲·열매를 만들고 [달뿌리풀](reedbed/README.md)도 다시 굽는다. 8개 메시의 모든 표면 배열을 배포본과 비교한다. `tools/`는 이 중 대숲과 열매 생성기가 불러오는 공용 모듈이다. 실제 사용한 정상 단풍 원본은 `pineyard/`에서 관리한다.

색감과 배치는 이 검사를 통과해도 별도로 확인해야 한다. 제작 시점의 기본 입력 해시와 통합본의 해시가 다를 때는 키트의 `patch.sha256`을 배포 기준으로 쓴다.
