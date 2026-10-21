#!/bin/bash
# 用法：hurt.sh <tag> [ONLY=逗号分隔状态名]  → /data/rec/hurt/<tag>_*.png ，并拼 <tag>_sheet.png（需先跑 setup_render.sh）
cd /data/proj
mkdir -p /data/rec/hurt
TAG=$1 ONLY=$2 timeout 170 /data/tools/xrun.sh /data/tools/Godot_v4.7.2-stable_linux.x86_64 --path /data/proj --rendering-driver vulkan --resolution 640x360 res://tests/rec/hurt_shots.tscn >/tmp/hurt_$1.log 2>&1
cd /data/rec/hurt
montage $1_[a-z]_*.png -tile 3x -geometry 640x360+2+2 $1_sheet.png 2>/dev/null
echo done > /tmp/hurt_$1.done
