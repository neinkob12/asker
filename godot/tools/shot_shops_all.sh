#!/bin/bash
# Bilder jedes Ladens ohne Stadt: tools/shot_shops_all.sh <Ordner> <Art oder Kennung,…> [Blicke] [Teile, höchstens 3]
cd "$(dirname "$0")/.." || exit 1
mkdir -p "$1"
n=${4:-1}
for i in $(seq 1 "$n"); do
	VK_ICD_FILENAMES=${VK_ICD_FILENAMES:-/opt/lavapipe/lvp_icd.json} timeout 900 xvfb-run -a -s "-screen 0 640x400x24" godot --path . --rendering-driver vulkan --resolution 640x400 \
		--script tools/shot_shop_all.gd -- --aus="$1" --teil="$i/$n" --nur="$2" --blicke="${3:-tuer,oben}" > "$1/log$i.txt" 2>&1 &
done
wait
grep -h -A3 "SCRIPT ERROR\|ShopModels" "$1"/log*.txt | sort | uniq -c | sort -rn | head -20
