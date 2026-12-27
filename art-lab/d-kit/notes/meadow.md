# D 지피식생 최종 인계

통합 대상은 `delivery5/patch/`와 `delivery5/generators/brushmeadow/` 두 곳이다. 앞선 `delivery/`는 V3 비교용이다. 원본 게임, 공유 배치 스크립트, 카메라·충돌 로직은 건드리지 않았다.

- `plants/`의 6분류, 18개 모델, 거리별 54개 메시와 `herbs.gdshader` 두 개, 공용 `meadow.gdshaderinc` 하나를 바꾼다. `azalea`는 진달래형 두 변주와 병꽃형 한 변주로 이루어진 봄꽃 관목이다. `yellow`는 낮은 양지꽃을 참고한 겹잎과 오목꽃잎을 쓴다.
- 각 포기는 한 표면으로 구성된다. 18변주 한 포기씩 합산한 삼각형은 LOD 0부터 14,463 / 4,329 / 1,398개다. 식물 도감에서 참고한 특징과 화면용 과장은 생성기 README에서 구분했다.
- `field.gd`에서 light 선택 후 blade 재질에 spring과 site를 설정한다. site에는 shader_land의 paths 텍스처를 전달한다. 기본 bounds는 D맵의 (-240, -432, 474, 726)이다.
- `verify.py`로 54개 메시의 중복, 부위 구분, UV 영역, 법선, 삼각형, 줄기와 꽃·이삭의 접합점을 검사했다. 다른 사본에서 생성기를 돌린 결과 54개 모두 SHA256, 기하 해시, 높이, 삼각형 수가 같았다.

## 확인할 자료

- `proof/v5/dark.png`는 실제 모델 18개의 Godot 정사영 모음이다. 바람을 정지했고 카탈로그별 배율은 다르다. 큰 원본은 같은 위치의 dark 하위 폴더에 있다.
- `proof/v5/spring/crest.png`, `bend.png`, `pass.png`는 실제 D맵 플레이 카메라로 촬영했다. 이 사본은 지피식생 전용 확인본으로 이전 지형과 기본 플레이어를 사용한다.
- `proof/v4/{spring,summer,autumn,winter}/`는 앞선 V4의 사계절이다. V5는 V4 대비 봄꽃 관목 꽃잎 끝과 색면을 조정하고 억새 가는 이삭 두 줄을 양쪽으로 펼쳤다. 최종 V5 추가 촬영은 통합판과의 렌더링 경합을 피하려고 봄까지 마쳤다.
- 근거는 `proof/v5/audit/inventory.json`, `proof/verify5/audit/inventory.json`, `delivery5/generators/brushmeadow/triangles.csv`에서 확인한다.
