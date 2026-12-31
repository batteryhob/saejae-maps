# 14개 보행 구간 재촬영

A~F의 실제 시간대와 꽃잎을 그대로 두고 이동·회전 입력과 물리 계산을 재생한다. 촬영 중에는 검수본의 자동 위치 이동을 꺼서 실제 맵 진입점과 촬영지를 구별한다. 구간마다 시작점으로 옮긴 뒤 8초간 이동한다. 물리 60Hz, 초당 15장, 768×432, 4× MSAA로 촬영한다. 엔진에서 그린 1,680장에 장면 이름과 별도 합성 환경음을 넣는다. 실제 게임의 음향과 GPU 성능은 별도로 확인한다.

Godot 4.7.2, 화면을 띄울 수 있는 Linux 환경, Python 3.12, NumPy, SciPy, libx264와 drawtext가 있는 FFmpeg 및 ffprobe를 사용한다. 저장소 루트에서 실행한다. 기존 프레임이 섞이지 않도록 새 폴더가 필요하다.

```bash
set -eu
capture="$PWD/tools/woodland/capture"
mkdir ../saejae-capture
python3 tools/woodland/review/build.py --game . --out ../saejae-capture/release
(
  cd ../saejae-capture
  mkdir final
  godot --headless --path release --import
  for map in a b c d e f; do
    godot -w --path release --rendering-method gl_compatibility --audio-driver Dummy \
      --resolution 768x432 --disable-render-loop --fixed-fps 60 \
      --script "$capture/replay.gd" -- "$map" "$PWD/final" \
      "$PWD/release/review/route.json" record "$capture/final.json" >"final/$map.log" 2>&1
  done
  python3 "$capture/reel.py" once finish stream
)
```

출력은 원본 `saejae-woodland.mp4`와 웹용 `groves.mp4`다. `checks.json`은 구간마다 보행 거리와 회전각, 바닥 접촉, 출발점과의 거리 등을 기록한다. 저장소의 [기준 기록](checks.json)은 이전 조명 실험 당시의 기록이다. 전체 맵의 현재 효과는 [계절별 검수 절차](../../../docs/seasons/verify.md)로 확인한다. [전후 대조 기록](pairs-check.json)은 이전 검수본과 새 배치의 카메라·인물 위치, 화각과 회전각의 최대 차이를 나타낸다. 한 버전만 재촬영하면 전후 대조 기록은 생성되지 않는다.
