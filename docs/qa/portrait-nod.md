# 人物小像：轻轻点头

在 **主菜单 → 内容与实验室 → 人物 → 人物小像**，按 **J** 或点击右上角「轻轻点头」。角色用 0.28 秒低头，停留 0.12 秒，再用 0.40 秒慢慢抬回原位。全身和肖像机位都能使用；暂停身体后仍能主动点头。不会在开场、切换视角或手持按键时自动循环。

![同机位的实际人物在自然站姿和点头最低点的对照](portrait-nod-preview.jpg)

展厅专用的 SkeletonModifier3D 在已有身体动画之后逐帧叠加三处局部旋转：neck02 3°、neck03 4°、head 6°。下降方向由真实模型眼睛相对头骨的位置确定，与摄影机朝向无关。只动这三处，不替换已有动作库、材质或人物文件。衣领、手腕、脚和相机不需要人为补偿。手动侧看、微笑、眨眼仍可用；启用减少动效时不会自动播放。

## 验收

- 同一专项在原展厅运行，3 项早期检查有 2 项失败：原来没有此按钮和动作。新版官方 Godot 4.7.2 常规专项 **26/26**，带实际蒙皮导出 **31/31**，检查了真实按钮、按键、全身/脸部机位、动画时序、回到原位和旧查看器隔离。按 J 不移动相机，也不解除身体暂停。
- 独立读取 Godot 的原生 GLB，**35/35**：瞳孔中心平均向下 **26.35 mm**，嘴唇中心向下 **26.83 mm**。五种刚性面部表面各自拟合约 13° 的真实转动，颈部蒙皮随权重渐变。返回时，六种原始脸部材质的整个 GLB 与起点逐字节相同。这个独立检查还发现早期草案把导入骨架坐标当成观察坐标而做成了抬头，已修正。
- 现有 12 套美术、菜单与编译回归 **469/469**，另跑原生机位操作 **34/34** 和自然手势 **49/49**。均无引擎错误。未改统一回归入口。
- 上图从两帧真实人物与衣着的原生蒙皮导出，在同一机位和照明下经 Blender Cycles CPU 渲染。未在 Windows 或实时显卡上验证画面或帧率；图不是游戏截图。

## 复查

```sh
mkdir -p /tmp/nod
godot --headless --path . res://tests/visuals/test_portrait_nod.tscn -- /tmp/nod
python tools/art/check_portrait_nod_export.py /tmp/nod
blender -b --python-exit-code 1 --python tools/art/render_portrait_nod.py -- /tmp/nod /tmp/nod
python tools/art/compose_portrait_nod.py /tmp/nod /tmp/nod/plate.jpg
```

依据：[Godot SkeletonModifier3D 官方文档](https://docs.godotengine.org/en/stable/classes/class_skeletonmodifier3d.html)。修饰器在动画之后运行；在其完成信号中采样，避免读到已经恢复的基础姿态。返回[人物小像导览](portrait-exhibit.md)。
