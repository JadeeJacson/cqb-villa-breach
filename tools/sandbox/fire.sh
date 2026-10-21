#!/bin/bash
# 用法：fire.sh <tag> [ADS] [SIDE]  → /data/rec/fire/<tag>_*.png ，并拼 <tag>_sheet.png（需先跑 setup_render.sh）
cd /data/proj
mkdir -p /data/rec/fire
TAG=$1 ADS=${2:-0} SIDE=$3 SUPP=${SUPP:-} timeout 170 /data/tools/xrun.sh /data/tools/Godot_v4.7.2-stable_linux.x86_64 --path /data/proj --rendering-driver vulkan --resolution 480x270 res://tests/rec/fire_shots.tscn >/tmp/fire_$1.log 2>&1
cd /data/rec/fire
montage $1_[0-9][0-9].png -tile 4x -geometry 480x270+2+2 $1_sheet.png 2>/dev/null
[ -n "$3" ] && montage $1_s[0-9][0-9].png -tile 4x -geometry 480x270+2+2 $1_sheet_s.png 2>/dev/null
echo done > /tmp/fire_$1.done
