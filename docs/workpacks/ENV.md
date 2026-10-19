# 环境与命令（两类 agent 通用）

## A. Notion AI 沙箱 agent（Linux，无 GPU，无 git 远端，约每小时重置）

**仓库读写只走 GitHub MCP**（`get_file_contents` / `push_files` / `create_branch` / `create_pull_request` / `update_pull_request`）。沙箱里没有 `.git`。

### 拉取代码到 /data/repo
1. 用 GitHub MCP `get_file_contents` 逐目录列出需要的目录（`scripts/world`、`data/levels`、`tests/villa_m1`、`assets/environment/...` 等，带 `ref=<你的基线分支>`）。
2. 列目录结果里有 `download_url`。运行 `python3 tools/agent/fetch_from_listing.py`（本仓库里有；第一次可从 GitHub 页面复制到 `/data/tools/`），它会扫描已保存的工具结果，把列出的文件全部 curl 到 `/data/repo`。
3. 只拉你需要的目录 + 它们 preload 的依赖。缺文件时 Godot 会报 `Failed to load resource`，按报错补拉。

### 推送
```
python3 tools/agent/mkpush.py <branch> "<commit msg>" <相对路径...>   # 生成 /data/push.json
```
然后 MCP `push_files`，参数用 `arguments_file_path=/data/push.json`。只能推文本文件；PNG 等二进制无法通过 MCP 推，写进 QA README 里说明并在会话里附图。

### Godot
```
cd /data && curl -sfLO https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip && unzip -o Godot_v4.7.2-stable_linux.x86_64.zip
G=/data/Godot_v4.7.2-stable_linux.x86_64
cd /data/repo && $G --headless --path . --import          # 首次必须先导入
$G --headless --path . res://tests/villa_m1/verify_villa_full.tscn   # 退出码 = 失败数
```
环境变量：`M1_ROUTE_FILTER=id1,id2`（只跑部分路线）、`M1_PATH_ONLY=1`（只查路径不跑角色）。全量约 10–20 分钟。

### 真实渲染出图（无 GPU 也能出）
```
sudo -n dnf install -y xorg-x11-server-Xvfb mesa-dri-drivers mesa-libGL mesa-libEGL libXcursor libXinerama libXrandr libXi
(Xvfb :99 -screen 0 1600x900x24 >/dev/null 2>&1 &)
DISPLAY=:99 M1_SHOT_DIR=/data/shots $G --path . --audio-driver Dummy --resolution 960x540 \
  --rendering-method gl_compatibility res://tests/villa_m1/shot_villa_full.tscn
```
- 首 2 帧是着色器编译，llvmpipe 上约 20–50 s，之后约 4–5 s/张。不要误判为卡死。
- 房间点光源多时极慢，出图脚本默认隐藏点光（`M1_SHOT_OMNI=1` 打开）。
- 渲染结果只证明结构/材质/构图，不证明性能和最终光照。

### 必踩的坑
- **不要用 `pkill -f godot` 或 `ps aux | grep godot | xargs kill`**：模式会匹配到你自己的 shell 命令行，把自己杀掉（exit 143）。用 `ps -eo pid,comm | awk 'tolower($2) ~ /godot/ {print $1}'` 取 pid，再单独 `kill <pid>`。
- 长任务放后台：`( cmd > /data/x.log 2>&1 & )`，再轮询日志。
- `/data` 会在重置时保留的不一定可靠——**重要结果当场推送**。

## B. 本地电脑 agent（Windows / Linux / macOS，有 git、有 GPU）

```
git clone https://github.com/JadeeJacson/cqb-villa-breach.git && cd cqb-villa-breach
git checkout feat/villa-m1-full-structure-20261016 && git checkout -b wp/<编号>-<短名>-<日期>
```
- Godot 4.7.2 官方构建，路径放环境变量 `GODOT`（Windows 例：`set GODOT=C:\Tools\Godot_v4.7.2-stable_win64_console.exe`，用 **_console** 版看输出）。
- 测试：`%GODOT% --headless --path . res://tests/villa_m1/verify_villa_full.tscn`；出图：去掉 `--headless`，渲染方式用默认 Forward+。
- Blender：**4.5.4 LTS**（与既有生成器一致）。生成器脚本用 `blender -b -P tools/art/<script>.py`；生成的 `.blend` 命名 `*.generated.blend`，手工编辑源另存，不被脚本覆盖。
- 普通 `git push` + 开 Draft PR；禁止 `--force`。推之前 `git fetch` 并合入基线最新提交。
- 本地 agent 优先承担：RTX 4060 性能测量（M2-09）、Forward+ 正式画质出图、键鼠手感试玩（M4）、Windows 导出（M7）。

## C. 验收结果怎么写（`docs/qa/<wp>/README.md`）
1. 范围与设计原因；2. 在游戏中如何观察（场景路径/启动参数）；3. 命令 + 退出码 + checks/failed；4. 截图清单（文件名 + 看什么）；5. 失败/警告原样保留（`logs/`）；6. 资产来源与授权；7. 未完成项与下一门槛。
