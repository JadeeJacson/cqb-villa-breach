#!/bin/bash
# 在 Amazon Linux 2023 沙箱里搭“无 root 软件渲染”栈：Xvfb + lavapipe(Vulkan) → 让 Godot 4.7 能无头出图（仅用于构图/穿模检查）。
# 产物：/data/tools/xroot（解包的 RPM）、/data/tools/ov/up/xkbcomp、/data/tools/xrun.sh。需要 pip：rpmfile zstandard。
# 用法：bash tools/sandbox/setup_render.sh && /data/tools/xrun.sh /data/tools/Godot_v4.7.2-stable_linux.x86_64 --path <proj> --rendering-driver vulkan --resolution 640x360 res://xxx.tscn
set -u
mkdir -p /data/tools/rpms /data/tools/xroot /data/tools/ov/up /data/tools/ov/work
pip3 install -q rpmfile zstandard 2>&1 | tail -1 || true
cd /data/tools/rpms
PK="libXdmcp libXfont2 libXxf86vm libglvnd libglvnd-glx libglvnd-egl libglvnd-gles libunwind libwayland-client libwayland-server libwayland-egl libwayland-cursor libxkbfile mesa-libGL mesa-libEGL mesa-libgbm mesa-vulkan-drivers vulkan-loader xkbcomp xkeyboard-config xorg-x11-server-Xvfb xorg-x11-server-common xorg-x11-xauth zlib-ng-compat llvm-libs libdrm expat libffi libzstd libxcb libxshmfence libX11 libX11-xcb libxcb libxcb-dri3 libxcb-present libxcb-sync libxcb-randr libxcb-xfixes libxcb-shm lm_sensors-libs libXcursor libXrender libXfixes libXinerama libXrandr libXi libXext libXtst libXdamage"
for p in $PK; do timeout 60 dnf repoquery --latest-limit=1 --location $p 2>/dev/null | grep '^http'; done | sort -u > urls.txt
for u in $(cat urls.txt); do [ -f "$(basename $u)" ] || curl -sSf -O "$u" || echo "fail $u"; done
python3 - <<'PY'
import rpmfile, glob, os
root = '/data/tools/xroot'
for f in sorted(glob.glob('/data/tools/rpms/*.rpm')):
    with rpmfile.open(f) as r:
        for m in r.getmembers():
            p = root + '/' + m.name.lstrip('./')
            if m.isdir:
                os.makedirs(p, exist_ok=True); continue
            os.makedirs(os.path.dirname(p), exist_ok=True)
            if os.path.lexists(p): os.remove(p)
            ln = getattr(m, 'linkname', None)
            if ln:          # 符号链接必须真建链接（踩过坑：写成文本文件 → "file too short"）
                os.symlink(ln, p); continue
            open(p, 'wb').write(r.extractfile(m).read())
            os.chmod(p, (m.mode & 0o7777) or 0o644)
PY
# rpmfile 解包时符号链接会变成“内容=目标名”的小文本文件（报 "file too short"）→ 统一修成真链接
cd /data/tools/xroot && find . -type f -size -300c | while read f; do t=$(head -c 300 "$f"); case "$t" in *[[:space:]]*|"") continue;; esac; if [ -e "$(dirname "$f")/$t" ] && [ "$(dirname "$f")/$t" != "$f" ]; then rm "$f"; ln -s "$t" "$f"; fi; done; cd /data/tools
# Vulkan ICD 的库路径要写绝对路径（RPM 里是 /usr/lib64/...，沙箱没有）
sed -i 's#"library_path": *"[^"]*libvulkan_lvp.so"#"library_path": "/data/tools/xroot/usr/lib64/libvulkan_lvp.so"#' /data/tools/xroot/usr/share/vulkan/icd.d/lvp_icd.x86_64.json
cp /data/tools/xroot/usr/bin/xkbcomp /data/tools/ov/up/xkbcomp
cat > /data/tools/xrun.sh <<'XR'
#!/bin/bash
# 用法：xrun.sh <命令...> —— 在用户命名空间里起 Xvfb(:99)(lavapipe 软件 Vulkan) 再跑命令
export LD_LIBRARY_PATH=/data/tools/xroot/usr/lib64:$LD_LIBRARY_PATH
export VK_ICD_FILENAMES=/data/tools/xroot/usr/share/vulkan/icd.d/lvp_icd.x86_64.json
export DISPLAY=:99
XKB=/usr/share/X11/xkb; [ -d $XKB ] || XKB=/data/tools/xroot/usr/share/X11/xkb
export XKB
exec unshare -rm bash -c '
mount -t overlay overlay -o lowerdir=/usr/bin,upperdir=/data/tools/ov/up,workdir=/data/tools/ov/work /usr/bin || exit 90
mkdir -p /tmp/.X11-unix; chmod 1777 /tmp/.X11-unix
/data/tools/xroot/usr/bin/Xvfb :99 -screen 0 1280x720x24 -xkbdir $XKB -nolisten tcp -extension GLX >/tmp/xvfb.log 2>&1 &
XP=$!
sleep 2
"$@"
RC=$?
kill $XP 2>/dev/null
exit $RC
' bash "$@"
XR
chmod +x /data/tools/xrun.sh
LD_LIBRARY_PATH=/data/tools/xroot/usr/lib64 ldd /data/tools/Godot_v4.7.2-stable_linux.x86_64 | grep "not found" || echo "ldd ok"
echo setup done > /tmp/setup_render.done
