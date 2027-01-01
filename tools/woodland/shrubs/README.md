# 관목 제작 도구

`art/shared/shrubs/`의 그물과 식재 장부를 만든다. 무엇이 어디에 있는지는 [자산 안내](../../../art/shared/shrubs/README.md)에 있다. 저장소 최상위에서 Godot 4.7.2로 돌린다.

|파일|하는 일|
|---|---|
|`forms.gd`|아홉 종의 수형. 줄기(Shoot)를 뿌리목에서 여럿 내고 잎, 꽃, 열매, 눈을 낱장(Mark)으로 얹는다|
|`build.gd`|수형을 그물 153개로 굳히고 키, 폭, 줄기 수, 삼각형을 `measure.json`에 적는다|
|`spots.json`|옛 자리. `a`–`o`는 걷어 낸 `young` 1,067곳의 [x, z], `d_wall`과 `d_pool`은 D 폭포의 옛 후보 25곳|
|`plant.gd`|맵을 열어 자리를 고르고 `art/shared/shrubs/plant/<맵>.json`과 [제작용 집계](counts.json)를 적는다|

## 그물 다시 만들기

```sh
godot --headless --path . --script tools/woodland/shrubs/build.gd                  # 전부
godot --headless --path . --script tools/woodland/shrubs/build.gd -- guksu,tan     # 몇 종만
```

씨가 고정돼 있어 `forms.gd`가 같으면 같은 그물이 나온다. 그물의 약속(부위, 차례, 붙은 자리)은 `forms.gd` 머리에 있고 `shrub.gdshader`가 그대로 읽는다. `KEEP`과 `GROW`는 두 파일이 같아야 한다.

## 다시 심기

```sh
godot --headless --path . --fixed-fps 60 --script tools/woodland/shrubs/plant.gd -- d           # D를 새로 심는다
godot --headless --path . --fixed-fps 60 --script tools/woodland/shrubs/plant.gd -- jkl --check # 지금 장부만 다시 묻는다
```

`--check`는 장부를 고치지 않는다. 규칙에 어긋난 그루를 까닭과 함께 적고, 하나라도 있으면 1로 끝난다. 지형, 길, 물, 나무, 돌을 바꾼 맵은 `--check`부터 돌린다. 어긋난 그루가 몇뿐이면 장부에서 그 행만 옮기고, 많으면 그 맵을 새로 심는다.

**자리를 고르는 차례**

1. 옛 자리마다 군락 하나다. 첫 그루는 옛 자리에서 3.4 m 안, 곁의 그루는 첫 그루에 가지가 닿을 만한 거리다. 한 군락은 2–4그루, K는 1–3, L은 1–2그루다.
2. 종은 물가, 숲 그늘, 바위와 비탈, 트인 볕에서 고른다. 표는 `TASTE`, 철마다의 가감은 `FAVOUR`다. 20 m 남짓한 구획마다 같은 종이 이어진다.
3. 포기의 실제 키와 폭으로 `src/geo/land.gd`의 `bars(…, "rock", [폭, 키])`를 묻는다. 비탈 50도, 길가 0.6 m, 물, 싸움터, 물건 곁, 벼랑 끝, 벽 앞뒤, 단서의 시선, 앞길의 시선, 카메라가 드는 자리를 비운다.
4. 나무 밑동에서 1 m 남짓, 돌에서 돌의 반 폭만큼 떨어진다. D는 물가 판정(`Yeoul`의 `_at_bank`)도 묻는다. 다 심은 뒤 먼저 서 있던 붉은 열매 덤불(`berry`)에 붙은 그루는 옆으로 비킨다.
5. 못 놓으면 그 자리를 버리고 `counts.json`의 `skipped`와 `refused`에 남긴다.

불이 지난 K와 L에도 장부에는 산 종만 적는다. 맵을 열 때 `thicket.gd`가 땅과 나무가 함께 읽는 불탄 지도(`art/shared/season/dusk/burn.gd`)를 읽어 탄 자리의 그루를 `tan`으로 바꿔 세운다. 불탄 자리를 고쳐도 다시 심지 않는다.

**D 폭포**는 손으로 짠 `WALL`과 `POOL`을 먼저 심는다. `WALL`은 폭포 벽 `d_w1`을 따라 잰 자리 u와 벽에서 나온 거리로 적는다. 벽 밑에 붙이는 그림이라 '벽 앞' 규칙은 빼고, 대신 물이 떨어지는 u 10–22와 오르는 길 u 40, 56, 78의 양옆 4.6 m를 비운다. `land.gd`는 폭포 앞 마당 `d_p5`를 통째로 길로 치므로, 마당 안에서는 그려진 길에서 2.3 m 떨어졌는지를 본다.

## 종이나 맵을 더할 때

1. `forms.gd`의 `KINDS`에 이름과 씨를 넣고 같은 이름 앞에 `_`를 붙인 함수를 쓴다. 줄기는 `_crown()`으로 뿌리목에서 둘 이상 낸다.
2. `looks.json`의 `kinds`와 `seasons`에 옷을 적고 `build.gd -- <종>`을 돌린다.
3. `plant.gd`의 `TASTE`에 배율과 좋아하는 자리를 더한다.
4. 새 맵은 `looks.json`의 `maps`에 철을 적고 `spots.json`에 군락이 설 만한 [x, z]를 넣은 뒤 심는다.
