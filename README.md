# 문경새재 1~6번 맵 자연물 아트

**아트 작업 기준 브랜치는 `art/af-nature`다.** 이 브랜치 하나에서 게임을 실행하고 검수본을 만들 수 있다. 기준 지형은 `handoff/saejae-af`의 `9557ab2`다. 맵 디자이너의 49개 원본 파일은 유지한다.

[능선과 암벽의 먹선 비교](https://saejae-seasons.chipperpilot128.chatgpt.site/ridge/) · [14개 구간 걷기와 전후 비교](https://saejae-pass.chipperpilot128.chatgpt.site/groves) · [4번 여울](https://saejae-pass.chipperpilot128.chatgpt.site/groves#ford) · [실행 중 확인할 항목](art/WOODLAND.md)

## 능선과 암벽의 먹선

기준 커밋 `2ca927d`에서 아트 파일 30개를 수정하고 9개를 추가했다. 지형과 이동, 충돌, 저장을 담당하는 원본 파일 49개는 그대로다.

- **기본 선폭**은 720p에서 10m 거리 3.1픽셀, 200m 거리 1.2픽셀이다. [공통 셰이더](art/shared/season/sansu.gdshaderinc)의 `ss_brush`에서 조절한다.
- **먹선 농도**는 직전의 옅은 먹선 시험본을 기준으로 배경 산과 암벽에서 1.18배가 됐다. [대상별 설정](art/shared/season/ink.gd)의 `MORE`를 참조한다. 일반 지형은 40m까지 기존 농도이고 80m부터 1.18배다. 거리로 구분하기 때문에 먼 평지의 윤곽선도 진해질 수 있다. 이번 농도 조정에서 선폭과 색, 식생·개별 바위·동굴의 선은 유지했다.
- **날씨 시험**은 [별도 도구](tools/woodland/weather/README.md)에서 C 송곳니재의 가을 노을과 D 너럭여울의 여름비를 재현한다. 기본 계절과 본편 3·4스테이지에는 이 효과를 적용하지 않았다.

### 통합 검수

Godot 4.7.2에서 [14개 지점 검수본](tools/woodland/review/README.md)을 다시 만들었다. 기존판과 14곳의 이동 거리, 나무 표시 단계, 시간대 기록이 일치했다. 별도의 A~F 입력 재생 14개 구간에서 6,000틱 모두 접지를 유지했다. 검수 도구로 찍은 낮 4장, 여름비 6장, 노을 3장은 같은 환경에서 촬영한 외부 시험본 PNG와 일치했다.

이전 옅은 먹선 시험에서 C·D·F 이동 화면 34장의 그리기 호출 합계는 먹선을 넣기 전 28,292회에서 적용 후 48,070회로 늘었다. GL Compatibility와 llvmpipe로 잰 값이다. 상용 GPU의 프레임 시간과 떨림은 아직 확인하지 않았다.

## 바로 실행하기

Godot 4.7.2로 루트의 `project.godot`을 열고 F5를 누른다. 원래 제목 화면에서 시작한다. 개별 맵은 `maps/a.tscn`부터 `maps/f.tscn`까지 열어 F6으로 실행한다.

영상과 같은 조명, 봄의 추가 꽃잎, 촬영지 이동 기능은 별도 검수본에만 들어간다. 저장소 루트에서 다음 명령으로 프로젝트 밖에 사본을 만든다. 숫자 1~6으로 맵을 선택하고 대괄호 키로 구간을 옮긴다.

```sh
python3 tools/woodland/review/build.py --game . --out ../saejae-review
godot --headless --path ../saejae-review --import
godot --path ../saejae-review
```

## 파일을 찾을 때

|경로|용도|
|---|---|
|[art/](art/)|게임이 읽는 수종·바위 모델, 채색과 붓결, 풀과 관목, 물길 표현, 이식표와 음영|
|[tools/woodland/](tools/woodland/)|현재 배치 생성기와 회귀 검사, 검수본 제작, 촬영 스크립트|
|[art-lab/](art-lab/)|이전 수종·바위 제작기, D맵 사계절 키트, 과거 실험과 검수 기록|

두 도구 폴더는 `.gdignore`로 게임의 리소스 가져오기 대상에서 분리했다. 실행본을 다른 프로젝트에 옮길 때는 같은 지형인지 먼저 확인한다. 이 인계본에 적용할 변경 범위는 `art/`다. 지형과 물길이 바뀌면 이전 좌표를 그대로 옮기지 말고 [배치와 음영을 다시 계산](tools/woodland/placement/README.md)한다.

## 보관 기준

기존 D 키트는 [archive/art/saejae-d-kit](https://github.com/batteryhob/saejae-maps/tree/archive/art/saejae-d-kit), 사계절 실험과 이전 검수 프로젝트는 [archive/art/season-foundation](https://github.com/batteryhob/saejae-maps/tree/archive/art/season-foundation) 태그에 보관한다. 이전 프로젝트는 다른 맵 버전을 기반으로 하므로, 이 브랜치에는 해당 프로젝트의 `art-lab/`만 가져왔다. 최신 성목 이식과 거리별 상세도 변경은 `10ba1d4`에 있다.
