# 도래골과 감투바위재 홍예다리

지도에서 처음부터 열린 b_l1, f_l1의 외형만 교체한다. A의 감돌벼루는 원래 레버와 다리를 유지한다. 보행면은 기존 길의 채색에서 가로 줄눈만 끄고, 석축과 홍예는 정자의 화강암 안료와 먹선을 쓴다.

무채색 GLB 원본은 Higgsfield 작업 기록에서 받는다.

- B `6b29d046-629b-48be-9641-94fc91b8b420`
- F `c3c789bb-bb20-4696-b2f4-0deed7f53939`

Python에 numpy, scipy, fast-simplification 0.2.0이 필요하다. 저장소 루트에서 실행한다.

```sh
python tools/hongye/fit.py b originals/b.glb hongye
python tools/hongye/fit.py f originals/f.glb hongye
godot --headless --import
HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --script res://hongye/test_bridges.gd
```

검사는 A 레버 개방, B·F의 보행면 오차와 하부 여유, 양방향 보행을 포함한다. 홍예 옆면은 장식이며 보행 충돌은 원래 지도와 같다.
