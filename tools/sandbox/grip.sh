#!/bin/bash
# 用法：grip.sh <tag> [ads=0]  → /data/rec/grip/<tag>_{view,left,below,front,top,back}.png + contact.png（拼图）
T=${1:-a}; A=${2:-0}
cd /data/proj; mkdir -p /data/rec/grip
DUMP=0 TAG=$T ADS=$A timeout 300 /data/tools/xrun.sh /data/tools/Godot_v4.7.2-stable_linux.x86_64 --path /data/proj --rendering-driver vulkan --resolution 640x360 res://tests/rec/grip_probe.tscn >/tmp/grip_$T.log 2>&1
cd /data/rec/grip && magick montage ${T}_view.png ${T}_left.png ${T}_below.png ${T}_front.png ${T}_top.png ${T}_back.png -tile 3x2 -geometry +2+2 ${T}_sheet.png
