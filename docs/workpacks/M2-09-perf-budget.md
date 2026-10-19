# [WP M2-09] 性能预算实测（RTX 4060 笔记本）

- **目标**：拿到整栋别墅在目标设备上的真实帧时间与资源数据，定出每房间预算，给后续包设上限。
- **环境**：🟩 **只能本地**（Windows + RTX 4060 笔记本，插电、高性能模式）。沙箱数据一律不算。
- **依赖**：M2-02/03/04 至少各一批 asset 合入；M2-06 灯光初版。
- **拥有文件**：`tests/villa_m2/perf_flythrough.gd/.tscn`、`docs/qa/m2-09/**`、`docs/workpacks/BUDGETS.md`（新，预算表）。

## 1. 飞行路线脚本 `perf_flythrough.gd`
- 构建整图（`M2_DRESS=1`、灯光 `lived_in`）、bake 导航，取 M1 的 4 条跨层任务主线 + 每条路线的导航路径点，相机以 1.4 m/s、眼高 1.62 沿路径移动（门全开），每帧记录：
  - `Performance.TIME_PROCESS`、`TIME_PHYSICS_PROCESS`、`RenderingServer.get_frame_setup_time_cpu()`、`viewport.get_render_info(…DRAW_CALLS / PRIMITIVES / OBJECTS)`、`RenderingServer.get_video_adapter_name()`、`Performance.RENDER_VIDEO_MEM_USED`
  - GPU 帧时间：`RenderingServer.viewport_set_measure_render_time(vp, true)` + `viewport_get_measured_render_time_gpu(vp)`
- 输出 CSV：`frame, t, route, room, cpu_ms, gpu_ms, draw_calls, primitives, objects, vram_mb`；结束时打印 p50 / p95 / p99 / max，以及按房间分组的 p95。
- 先预热 300 帧（着色器编译），不计入统计。

## 2. 测量矩阵
| 维度 | 取值 |
| --- | --- |
| 分辨率 | 1920×1080 原生（主）、2560×1440（若笔记本屏是 2.5K） |
| 画质 | `villa_light_policy` low / high |
| 垂直同步 | 关（测极限）+ 开（测稳定 60） |
| 渲染 | Forward+（Vulkan） |

每组跑 3 次取中位；记录驱动版本、CPU、电源模式、室温（可选）。

## 3. 预算表（实测后填 `BUDGETS.md`）
目标：1080p high、vsync 关时 **p99 GPU ≤ 14 ms、CPU ≤ 10 ms**（给 AI/武器留余量）。按实测结果为每房间写：draw calls、三角面、可见灯/阴影灯、贴图显存上限。超标房间开 issue 指向对应 M2 包。

## 4. 验收
- CSV + 汇总表 + 截图（最差 5 帧所在位置的画面）入 `docs/qa/m2-09/`。
- 写明"已知最差位置"及原因推测（过绘制/阴影/透明玻璃等）。
