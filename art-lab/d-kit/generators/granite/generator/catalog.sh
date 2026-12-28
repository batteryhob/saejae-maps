#!/usr/bin/env bash
# Compare the existing single stones with the new composite shapes.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/throttle.sh"
folder=$(realpath "${1:?Supply views-all from render.sh with the catalog option}")
sans=${ROCK_SANS:-/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc}
bold=${ROCK_BOLD:-/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc}
title=${ROCK_TITLE:-/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
base='#1a2e3e'
soft='#dcd8cd'
ink='#203747'
fern='#35705a'
chalk='#f4f1e7'
gold='#e3b478'
cool='#d7e3e5'
magick -size 2184x166 xc:"$base" -font "$title" -pointsize 70 -fill '#fff8e6' \
   -annotate +54+104 '새재의 돌' -font "$sans" -pointsize 31 -fill "$gold" \
   -annotate +425+97 '너럭여울   /   여름' -fill "$cool" -annotate +1500+97 '장식석 7유형   ·   21모델   /   Godot 독립 렌더' "$work/header.png"
function specimen {
    local group=$1 label=$2 desc=$3
    magick -size 1080x83 xc:"$chalk" -font "$bold" -pointsize 36 -fill "$ink" \
      -annotate +40+54 "$label" -font "$sans" -pointsize 28 -fill "$fern" \
      -annotate +318+53 "$desc" \( "$folder/summer-$group.png" -resize 1080x360 \) -append "$work/$group.png"
}
specimen slab '판석    slab' '한 장씩 드러난 낮은 돌'
specimen bedrock '너럭    bedrock' '2 · 3 · 4판       물굽이를 따라 이어지는 바위턱'
specimen stream '물돌    stream' '가장자리가 둥근 큰 돌'
specimen gravel '자갈밭    gravel' '11 · 16 · 21알       틈 사이로 물과 모래가 보이는 무리'
specimen shard '각석    shard' '기울어진 모서리가 뚜렷한 돌'
specimen talus '너덜    talus' '6 · 9 · 13조각       사면을 따라 흩어진 파편'
specimen tor '풍화암단    tor' '3 · 4 · 5덩이       같은 방향으로 갈라진 큰 바위'
magick -size 1080x443 xc:"$base" -fill "$gold" -font "$title" -pointsize 44 -annotate +56+97 '돌 사이의 빈 공간' \
   -fill '#f9f4e3' -font "$sans" -pointsize 31 \
   -annotate +57+180 '자갈은 21알을 모아도 아래 땅이 약 71% 보인다.' \
   -annotate +57+236 '풍화암단은 큰 덩이 셋이 약 82%를 덮는다.' \
   -fill "$cool" -pointsize 26 \
   -annotate +57+326 '각 모델의 바닥 경계 안에서 수직으로 내려다본 면적을 비교했다.' \
   -annotate +57+373 '조각 수는 형태 설계값이며 실제 맵의 배치량은 별도로 집계한다.' "$work/note.png"
magick -size 1080x93 xc:'#324b60' -font "$bold" -pointsize 33 -fill '#fff8e6' \
   -annotate +42+59 '기존    /    돌 하나의 윤곽' "$work/solo.png"
magick -size 1080x93 xc:'#215749' -font "$bold" -pointsize 33 -fill '#fff8e6' \
   -annotate +42+59 '추가    /    여럿이 만드는 윤곽' "$work/groups.png"
magick "$work"/{solo,slab,stream,shard,note}.png -append "$work/left.png"
magick "$work"/{groups,bedrock,gravel,talus,tor}.png -append "$work/right.png"
magick "$work/left.png" -size 24x1865 xc:"$base" "$work/right.png" +append "$work/grid.png"
magick -size 2184x116 xc:"$base" -font "$sans" -pointsize 28 -fill "$cool" \
    -annotate +54+70 '각 모델을 같은 폭으로 맞춰 평면에 놓았다. 셋씩 왼쪽부터 변주 0, 1, 2다.' \
    -fill "$gold" -annotate +1603+70 '전 모델에 한 가지 공통 재질을 적용했다.' "$work/footer.png"
magick "$work"/{header,grid,footer}.png -append -sampling-factor 4:4:4 -quality 92 "$folder/catalog.jpg"
