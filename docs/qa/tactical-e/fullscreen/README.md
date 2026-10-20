# 夜视画面修订：全屏 / 淡灰绿

根据制作人后续要求，取代上一轮圆形镜框和偏饱和绿色：

- 删除圆形视野遮罩和外围衰减，NVG覆盖完整视口。
- NVG开启时不再叠加普通视野暗角；关闭后保留原来的普通视野效果。
- 色调从RGB比例 `(0.32, 1.0, 0.49)` 改为 `(0.74, 1.0, 0.82)`，更接近淡灰绿，不通过降低增益把画面压暗。
- 保留真实独立世界测光、低照增益、强光压制、闪光恢复、颗粒设置、去色带、枪/世界一致后处理和独立HUD。未改AI/伤害/导航等玩法。

## 本轮实测

官方Godot `4.7.2.stable.official.ed1daf0bf`。

- E专项89项：20/22/28/19，零失败、错误、警告。
- 默认Forward+实际Vulkan/llvmpipe渲染：**29项、9张1280×720图**，零失败、错误、警告；实际图逐张检查。
- 扩大夹具背景墙以让边缘处有真实场景，而不是把原来墙外的黑背景误当镜框。
- 新增真实合成器均匀灰场像素断言：四角与中心无夜视遮罩/暗角衰减；绿/红比例限制在1.1–1.5且蓝通道不少于绿通道75%，验证淡灰绿；关夜视后普通暗角仍工作。该灰场只是测试输入，不是生产测光伪造。
- 原始像素采样输出见 `render/render.log` 的 `[NVG-FULLSCREEN]`。
- 本轮只改显示，不重跑整别墅/历史套件，不把上一轮626等计数当本轮新结果；历史完整E验收见 `../final/README.md`。
- Windows/目标GPU性能/真人听感仍未测。

## 复现与备份

```bash
python3 tools/run_tactical_e.py --godot /absolute/path/Godot_v4.7.2-stable_linux.x86_64 --output /absolute/out/fullscreen-targeted
python3 tools/run_tactical_e_render.py --godot /absolute/path/Godot_v4.7.2-stable_linux.x86_64 --output /absolute/out/fullscreen-render --renderer forward_plus
```

`review.zip.base64`为明确编码的ZIP文本，内含实际暗室、强光、恢复三张原生尺寸有损JPEG，SHA见`review-manifest.json`；不是原PNG。可用Python标准库base64解码后以zipfile打开；原始PNG指纹在render/summary.json，完整九图可重跑。工程和全部临时图/日志留在/data，源码、QA与复核副本推送远端防重置。
