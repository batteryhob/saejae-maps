#!/usr/bin/env bash
# Assemble uniformly scaled views without repainting or tonemapping the source pixels.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/throttle.sh"
folder=$(realpath "${1:?Supply the views directory produced by render.sh}")
season=${2:-summer}
case "$season" in
    spring) ko=봄 ;;
    summer) ko=여름 ;;
    autumn) ko=가을 ;;
    winter) ko=겨울 ;;
    *) exit 2 ;;
esac
sans=${ROCK_SANS:-/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc}
bold=${ROCK_BOLD:-/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc}
title=${ROCK_TITLE:-/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
base='#1a2e3e'
soft='#dcd8cd'
ink='#203747'
fern='#437359'
magick -size 1952x218 xc:"$base" -font "$title" -pointsize 73 -fill '#fff8e6' \
   -annotate +58+114 '새재의 돌' -font "$sans" -pointsize 30 -fill '#e3b478' \
   -annotate +63+173 "너럭여울   /   $ko" -pointsize 30 -fill '#d7e3e5' \
   -annotate +456+79 '장식석 네 유형의 형태와 배치 기준' \
   -annotate +456+128 '각 무리의 폭을 같게 맞춘 뒤 평면에 권장 깊이만큼 묻었다.' \
   -font "$bold" -pointsize 28 -fill '#e3b478' \
   -annotate +621+188 '변주  0' -annotate +1121+188 '변주  1' -annotate +1621+188 '변주  2' "$work/header.png"
function stone_row {
    local group=$1 label=$2 loc=$3 amount=$4 count=$5 span=$6
    magick -size 416x512 xc:'#f4f1e7' -font "$sans" -pointsize 28 -fill "$fern" \
      -annotate +56+83 "$label" -font "$title" -pointsize 57 -fill "$ink" \
      -annotate +54+171 "$loc" -font "$sans" -pointsize 28 \
      -annotate +56+232 "$amount" -annotate +56+326 '변주별 구성' -pointsize 32 -font "$bold" \
      -annotate +56+375 "$count" -fill "$fern" -font "$sans" -pointsize 29 \
      -annotate +56+457 "권장 폭  $span m" "$folder/$season-$group.png" +append \
      -background "$soft" -splice 0x3 "$work/$group.png"
}
stone_row tor '01   /   tor' '풍화암단' '등성이와 바위 어깨' '3 · 4 · 5 덩이' '2.2~5.8'
stone_row talus '02   /   talus' '너덜' '벼랑 아래 마른 사면' '6 · 9 · 13 조각' '1.3~3.2'
stone_row bedrock '03   /   bedrock' '너럭바위' '폭포 아래 물가 한쪽' '2 · 3 · 4 판' '2.0~4.8'
stone_row gravel '04   /   gravel' '자갈밭' '완만한 여울의 물굽이' '11 · 16 · 21 알' '0.65~1.65'
magick -size 1952x116 xc:"$base" -font "$sans" -pointsize 28 -fill '#d7e3e5' \
   -annotate +54+70 '구성 수와 권장 폭은 미술 설계값이다. 실제 배치량은 맵별로 집계한다.' \
   -fill '#e3b478' -annotate +1422+70 'GODOT   /   12개 모델 독립 렌더' "$work/footer.png"
magick "$work"/{header,tor,talus,bedrock,gravel,footer}.png -append \
    -sampling-factor 4:4:4 -quality 93 "$folder/rocks-$season.jpg"
