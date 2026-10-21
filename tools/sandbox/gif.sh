#!/bin/bash
# 用法：gif.sh <fire|hurt|action> [fps=30] [宽=480]  → /data/rec/<mode>.gif （需先跑 setup_render.sh）
# 逐帧由 tests/rec/anim_frames.gd 录成 PNG，ffmpeg 两遍调色板合成 GIF。录制帧率≠游戏实时帧率。
M=$1; FPS=${2:-30}; W=${3:-480}
cd /data/proj; rm -rf /data/rec/$M; mkdir -p /data/rec/$M
MODE=$M FPS=$FPS timeout 900 /data/tools/xrun.sh /data/tools/Godot_v4.7.2-stable_linux.x86_64 --path /data/proj --rendering-driver vulkan --resolution 640x360 res://tests/rec/anim_frames.tscn >/tmp/gif_$M.log 2>&1
ffmpeg -y -loglevel error -framerate $FPS -i /data/rec/$M/f_%04d.png -vf "scale=$W:-1:flags=lanczos,palettegen=max_colors=160:stats_mode=diff" /tmp/pal_$M.png
ffmpeg -y -loglevel error -framerate $FPS -i /data/rec/$M/f_%04d.png -i /tmp/pal_$M.png -lavfi "scale=$W:-1:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" /data/rec/$M.gif
echo done > /tmp/gif_$M.done
