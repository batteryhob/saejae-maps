# A~F 숲길 14곳 검수본

Python 3.10 이상으로 저장소 루트에서 만든다. 결과 경로는 프로젝트 밖의 새 폴더를 지정한다.

```sh
python3 -B tools/woodland/review/build.py --game . --out ../saejae-review
godot --headless --path ../saejae-review --import
godot --headless --path ../saejae-review --fixed-fps 60 --script "$PWD/tools/woodland/audit/validate.gd"
godot --path ../saejae-review
```

[배포 파일 규칙](../../../.agents/skills/saejae-level-review/scripts/runtime_files.py)에 따라 건축물·충돌 장면·텍스처 가져오기 설정을 포함해 복사한다. 사본에만 `override.cfg`와 `review/`, [사용법](사용법.md)을 더한다. 시작 위치와 별도 저장 경로, 촬영지 단축키가 검수용이다. 원본 프로젝트 설정과 셰이더는 그대로 둔다.

검수는 실제 게임의 A~C `FirstLight`와 D~F `Blossom`이 켜졌는지, 14곳에 도착해 걸을 수 있는지, 수목 상세도와 카메라가 맞는지 본다. 완료 시 `PASSED 14`가 찍힌다. [같은 구간을 영상으로 촬영](../capture/README.md)하거나 [15맵 날씨와 실제 플레이](../../../docs/seasons/verify.md)를 별도로 검증한다. 단축키로 옮긴 장면은 맵 사이를 걸어서 통과한 증거로 쓰지 않는다.
