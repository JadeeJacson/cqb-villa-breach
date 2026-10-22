#!/bin/bash
# 用法：act.sh <tag> <ACT> <PS> [SIDE]  → /data/rec/act/<tag>_*.png ，并拼 /data/rec/act/<tag>_sheet.png
cd /data/proj
TAG=$1 ACT=$2 PS=$3 SIDE=$4 timeout 170 /data/tools/xrun.sh /data/tools/Godot_v4.7.2-stable_linux.x86_64 --path /data/proj --rendering-driver vulkan --resolution 480x270 res://tests/rec/action_shots.tscn >/tmp/act_$1.log 2>&1
cd /data/rec/act
montage $1_[0-9][0-9].png -tile 4x -geometry 480x270+2+2 $1_sheet.png 2>/dev/null
[ -n "$4" ] && montage $1_s[0-9][0-9].png -tile 4x -geometry 480x270+2+2 $1_sheet_s.png 2>/dev/null
echo done > /tmp/act_$1.done
