# 이전 실험 자료와 제작 도구

[초기 1~6번 공통 자연물과 검수 절차](review/shared/README.md) · [게임 화면 비교 및 보행 영상](https://saejae-pass.chipperpilot128.chatgpt.site/)

현재 실행과 검수는 [art/af-nature 한 곳](../README.md)에서 진행한다. 이 폴더는 통합 전 자료다. 이전 절차를 그대로 재현하려면 `archive/art/season-foundation` 태그의 프로젝트를 사용한다. 아래 검수 수치와 적용 범위는 당시 기준이다.

[1~6번 자연물 복구, 배치 수치와 회귀 검사](review/restored/README.md)

[여섯 맵 재검수와 수정 결과](review/placement/audit.md) · [계절 연구와 이전 검수 결과](review/README.md) · [사본 생성과 원복](SEASONS.md)

[나무·바위 전수 검사와 다음 맵 적용법](review/placement/README.md) · [풀·억새](review/placement/meadow.md) · [꽃·고사리·관목 등 하층식생 8개 분류](review/placement/flora.md)

[새재 채색 · 절벽, 잎과 풀, 밑동의 그늘](review/chae/README.md) · [산빛과 붓결 · 16개 재질 후보와 카메라 회전 비교](review/lookdev/README.md)

## D 키트 보존 범위

이 폴더의 `.gdignore`는 원래 프로젝트에서 백업 장면과 검수 스크립트를 불러오지 않도록 한다. 맵·충돌·진행·카메라·프로젝트 설정은 기준본 `c999ca317247564ad048f87db1ae87e5c8aed750`과 같다. 보존 키트는 4번 너럭여울의 원본 실험 자료다. 여섯 맵의 공통 아트를 빌드할 때 이 자료에서 자연물만 가져온다.

## 보존 범위

- [D 실험 키트](d-kit/README.md)에 실행용 파일 329개, 모델 제작 코드, 배치 원장, 재료, 검수 도구, 기존 결과를 함께 저장했다. 사계절은 4번의 표현 실험이다.
- 이 브랜치의 첫 아트 커밋은 나무 중복 수정 후 배포했던 키트다. 그다음 커밋은 연결 장애 직전의 사본이다. 원맵의 안티앨리어싱 설정을 보존하고 카메라 검수 시 4× MSAA와 화면 고정 효과 꺼짐을 검사한다.
- GitHub에서 내려받은 복구본 `900f0f3`으로 Godot 4.7.2에서 이동 검사를 다시 실행했다. 원본과 사계절별 D 사본의 12개 지점에서 각 120틱씩 조작한 결과와 카메라 기록이 일치했다. 화면 품질이나 다른 맵의 이동을 판정하는 검사는 별도로 진행한다. 직전의 검사 기록과 현재 기록 사이에서 달라진 항목은 안티앨리어싱을 고친 `field.gd`의 체크섬 한 건이다.

## 복구

저장소 루트에서 실행한다. Godot 4.7.2, Python 3.9 이상을 사용한다. 결과는 프로젝트 밖 새 경로에 만든다.

```sh
(cd art-lab && sha256sum -c d-kit.sha256 --quiet)
python3 -B art-lab/d-kit/check_delivery.py
python3 -B art-lab/d-kit/preview.py . ../saejae-d-review
godot --headless --path ../saejae-d-review --import
D_SEASON=spring godot --path ../saejae-d-review res://maps/d.tscn
```

이전 검수용 영상, 임시 캐시, 작업자 계정 정보와 비공개 참고 이미지는 게임 실행에 필요하지 않으며 이 백업에 포함하지 않는다. 기존 실험본을 맵 디자이너의 작업 폴더에 덮어쓰지 않는다.
