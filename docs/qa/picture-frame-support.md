# 桌面相框：把背板留在照片背面

旧款相框的支脚以固定角度摆放，不与铰接点或台面配合：在 16×21 厘米款上，支脚顶端从照片正面穿出一条灰带，底端穿入桌面约 17.1 毫米；11×14 厘米搁板款底端也穿入约 14.1 毫米。

![左为原版，右为修复；上排看正面，下排看支脚。原生 Godot 几何导出，固定光照的 Blender Cycles CPU 比较，不是游戏截图。](picture-frame-preview.jpg)

- 保留相框向后倾斜的角度，并让金属背板最低边落在台面。单独从背板铰点和台面落点求出支脚姿态，底边水平切齐。两个规格测得的支脚最低点与台面相差不到 0.001 毫米，顶端在背板内，不再穿过玻璃或照片。
- 原照片和玻璃的开口尺寸、角点 UV、材质及相对位置不变。外圈改为带内壁的斜边金属边框，高出玻璃 3.2 毫米。省掉平面多余细分和支脚不可见的端盖：成品仍是 40 个三角面，五个网格而非四个；原搁板摆设仍是 232 个三角面。这不是帧率基准。
- 验证范围是官方 Godot 4.7.2 的独立道具工程，使用开发分支父提交的实际相框、搁板、几何和材质工厂。专项 35/35（含原生 GLB 导出），8 个相关已有专项 455/455。未做完整游戏、实时 GPU 或 Windows 验收。

复查：使用同一专项分别对父版本、当前版本的道具导出 parent.glb 和 current.glb。父版因缺陷而有断言失败，仍能输出参考模型。

```sh
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_picture_frame_support.gd -- /tmp/current.glb
blender -b -noaudio --python-exit-code 1 --python tools/art/render_picture_frame_support.py -- /tmp /tmp/frame-review
```
