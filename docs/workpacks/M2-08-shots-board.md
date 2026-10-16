# [WP M2-08] 出图看板与前后对比

- **目标**：任何包都能用一条命令出"同机位"的图并自动拼成对比板，作为呈现验收（第三道验收）的固定证据。
- **环境**：🟦（软件渲染）+ 🟩（本地 Forward+ 正式画质，同脚本）
- **依赖**：M1 已有 `tests/villa_m1/shot_villa_full.gd`（16 机位、环境变量 `M1_SHOT_DIR / M1_SHOT_ONLY / M1_SHOT_OMNI / M1_SHOT_SUN_SHADOW`）。
- **拥有文件**：`tests/villa_m2/shots.gd/.tscn`（新，取代 m1 脚本，m1 脚本保留不删）、`data/levels/villa_m2/cameras.json`、`tools/villa_m2/contact_sheet.py`、`docs/qa/villa-m2/shots/README.md`。

## 1. 机位数据 `cameras.json`
- 固定机位：搬入 M1 的 16 个（id 不变）。
- **自动机位**：对每个房间、每个门洞生成"门口第一视角"：位置 = 门洞中点向本房间外侧退 0.6 m，高度 = 楼层 + 1.62，看向房间中心 + 1.2 m。id：`auto.<room>.<portal>`。再加"对角"机位：房间 bounds 一角向内 0.4 m、高 1.7，看向对角。
- 立面机位（给 M2-05）：四个方向距外墙 14 m、高 3 m 正视。

## 2. 脚本参数（环境变量）
`M2_SHOT_DIR`、`M2_SHOT_SET=fixed|auto|facade|all`、`M2_SHOT_ROOMS=upper.master,west.study`、`M2_SHOT_STATE=lived_in|dark`（调用 M2-06 lighting_rig，若未合入则用临时环境）、`M2_DRESS=1`、`M2_SHOT_RES=960x540`。
每张图同时写 `<id>.json`：相机位姿、构建参数、git 分支名（从环境变量 `WP_BRANCH` 读）、渲染方式。

## 3. 对比板 `tools/villa_m2/contact_sheet.py`
```
python3 tools/villa_m2/contact_sheet.py --before /data/shots_before --after /data/shots_after --out /data/board.png
```
用 Pillow：同名图左右并排，标题写 id 和"before/after"，每行 2 对、自动分页（每页 ≤ 8 对）。单独 `--single DIR` 模式出一组的总览。

## 4. 沙箱出图注意
见 [ENV.md](ENV.md)：Xvfb + gl_compatibility；首两帧编译 20–50 s；默认关点光。PNG 推不进 MCP——在 QA README 列出文件名与观察结论，并在对话中附图给制作人。本地 agent 正常 git 提交 PNG（单张 ≤ 1 MB，用 960x540 或 JPEG 85）。

## 5. 验收
| # | 方法 | 通过标准 |
| --- | --- | --- |
| 1 | `M2_SHOT_SET=all` 跑整图 | 输出数 = 固定 16 + 自动（每门洞 1 + 每房间 1）+ 立面 4；无黑图（平均亮度 > 0.02 检查） |
| 2 | contact_sheet 前后对比 | 生成成功，分页正确 |
| 3 | 同一提交重复出图 | 像素差 < 1%（确定性：关闭 TAA/随机） |
