# 새재 1~6번 맵 검수본 만들기

게임 저장소 최상위 폴더에서 Python 3.10 이상과 Git을 사용한다. 결과는 프로젝트 밖의 새 폴더에 만든다.

```sh
python3 tools/woodland/review/build.py --game . --out ../saejae-review
godot --headless --path ../saejae-review --import
godot --path ../saejae-review
```

Godot 4.7.2에서 촬영한 14곳을 살필 수 있다. 숫자 1~6으로 맵을 고르고 대괄호 키로 구간을 이동한다. 촬영지 목록과 추가 조작법은 [사용법](사용법.md)에 있다.

`build.py`는 복사본의 프로젝트 설정 1개와 셰이더·인클루드 29개, 모두 30개 파일에만 `lighting.patch`를 적용한다. 검수 전용 조명과 추가 꽃잎, 이동 단축키, 별도 저장 경로를 사용한다. 원본 게임의 시작 화면과 저장 설정은 유지된다. 셰이더 구조가 바뀌어 패치를 적용할 수 없으면 해당 변경을 확인하고 검수본 생성을 다시 실행한다.
