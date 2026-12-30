# F 보스 문 앞 시야

**새로 심은 벚나무 한 그루를 빼서 `f_b10-BOSS`와 `f_b14-BOSS`가 모두 첫 화면에서 다시 `보임`이다.** 의뢰서가 원인으로 본 oak `(-233.33, -354.54)`는 원래 있던 나무라 그대로 두었다.

## 결과

문이 남은 몫(`keep`)과 픽셀 수다. 재는 창에 따라 값이 조금 달라 같은 창끼리 견준다.

|쌍|창|기준|퇴행 판|지금|
|---|---|---:|---:|---:|
|`f_b10-BOSS`|128×128|.701 (131/187)|·|.684 (128/187)|
|`f_b10-BOSS`|`--full`|·|.385 (74/192)|.667 (128/192)|
|`f_b14-BOSS`|128×128|.529 (700/1,323)|·|.529 (700/1,323)|
|`f_b14-BOSS`|`--full`|.526 (716/1,362)|.347 (472/1,362)|.526 (716/1,362)|

## 근거

- **oak는 원인이 아니다.** 장부의 행이 `qa/base`와 지금이 똑같다. 이 나무가 덮는 몫은 기준값에 이미 들어 있다. 세워 둔 채로도 `f_b14`가 기준과 같은 픽셀 수로 돌아왔다.
- **원인은 벚나무 `(-230.934, -366.479)`이다.** `infill`이 문에서 10.1 m 앞에 0.965배로 새로 심었고 `qa/base`에는 없다. 퇴행 판에서 문의 29%(`f_b10`)와 18%(`f_b14`)를 덮었다.
- 초록과 폭포 원화는 길 끝의 목표를 트고 나무를 양옆에 둔다. 문 앞을 비우고 옆의 기존 벚나무와 oak가 받치게 했다.

## 바뀐 파일

|파일|바뀐 것|SHA-256|
|---|---|---|
|`art/f/siting.json`|벚나무 한 행과 합계|`8201c21502a4fd0377738c93e2149466e1225be64dcdefdb5704318fb2dc8fb0`|
|`art/f/clearance.json`|그 나무의 기울기 한 행|`22668a5e7dcf9a3971004c9b3814d06986bf33c07eb3eb305f5bd15c1b962b69`|
|`art/f/contact.res`|접지 음영, 그 자리 1.5 m 안|`39a2bfb54f78ce2e4556785b776ba979e95adb9222b1de901d1932f8d7be6a7c`|
|`art/f/wash.res`|수관 음영, 그 자리 7.5 m 안|`17123fed4a8b4f0ebaece3b9e4f0b8a74c45680e0aa0d520d6427c85db4322d5`|
|`tools/woodland/placement/infill/trim.json`|F에 `[-230.934, -366.479]`|`5ac685e7e707c81bc7f30e6646018953fae8e0a7ec48023e3214a6940885a9c0`|

F 성목은 1,653 → 1,652그루다. 남은 나무의 자리와 크기, `groves/f.json`, `edge/f.json`은 그대로다.

## 재현

`<작업>/game`에 `qa/combined`의 `art maps src fonts tools/woodland project.godot main.tscn`을 복사하고 위 `trim.json`을 넣는다. 앞 공정이 남긴 F의 `report.json`은 `<작업>/f/`에 둔다. 그 파일이 없으면 [도구 설명](../../tools/woodland/placement/infill/README.md)대로 `--trim` 없이 만든다. `trim.json`은 그때도 맨 끝에 적용된다.

```sh
T=<작업>/game/tools/woodland/placement/infill
godot --headless --path <작업>/game --import
godot --headless --path <작업>/game --fixed-fps 60 --script $T/land.gd -- f <작업>/f/land
python3 -B $T/build.py --before <qa/base> --out <작업> --trim f

cd <작업>/game   # --full을 빼면 128×128 창이다
xvfb-run -a -s "-screen 0 1280x1024x24" godot --path . --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 640x360 --disable-render-loop --fixed-fps 60 --script tools/woodland/audit/gl_sight.gd -- \
  f <결과> --full --only=f_b10-BOSS,f_b14-BOSS
```

## 그 밖에 확인한 것

- 세 거리의 실제 모델로 본 새 접촉 0, F 관목 312그루의 배치 규칙 어긋남 0.
- 두 시점을 게임 카메라로 찍어 보았다. 흙길 끝에 문의 기둥과 가로대가 보인다. 빈자리 3 m 안에는 낮은 풀과 꽃 11포기가 남아 있다.

## 한계와 넘길 것

1. `compare_art.py`는 F 음영을 바꾸기 전의 두 해시와 달라 멈췄다. 새 F 파일의 해시를 위 표와 대조해 `assets.json`에 반영했다. 구판은 `--reference tools/woodland/audit/assets-10c0c53.json`을 지정한다. 양쪽 사본을 각각 검사해 모두 통과했다.
2. **`f_b14`의 여유는 기준 때처럼 2.6%p뿐이다.** 문 앞에 무엇을 더 심으면 다시 뒤집힐 수 있다. 다른 담당이 심는 중인 수변 풀(04:12 판, 464포기)은 좌표로 보면 `f_b14` 시선에 없고 `f_b10` 시선보다 31 m 넘게 아래다. 합친 판을 GL로 재지는 않았으니 합친 뒤 이 두 쌍만 다시 재면 된다.
3. `f_b10`은 기준보다 3픽셀 적다. 도구가 가린 그루를 짚는 하한(4%)보다 작아 원인을 찾지 않았다.
4. `green.md`에 적힌 F 성목 1,653, 새 성목 233, '마지막에 뺀 여섯 그루'는 이제 1,652, 232, 일곱 그루다.
5. 빈 폴더에서 F를 처음부터 다시 만드는 실행과 전수 시야 검사는 돌리지 않았다.
