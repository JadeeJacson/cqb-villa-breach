# 人物小像：第一次微笑少做六次形变采样

在「近看面部」后首次启动「轻轻一笑」时，需要为这张中性脸生成一个原生表情目标。原算法为了让光照法线和切线跟随变形，在每个受影响顶点的左、右、上、下、前、后再分别算一次完整的表情函数。第二次本来就会复用缓存，不应拿第二次去和第一次比。

新的计算复用同一次得到的横向、纵向和深度权重，直接求出这两个局部形变场的梯度。取逆转置变换法线，按形变梯度更新切线，再投影到新法平面。无表情区域直接返回单位变换。既没有预建整张模型，也没有增加启动时的动画缓存。

## 结果与范围

- 相同云端 CPU、官方 Godot 4.7.2、真实两块皮肤/嘴唇表面，共 4,603 个顶点。每版五轮交错，轮内先预热 4 次，再取 31 次独立重建的中位数；五轮中位数再取中位数。**7.607 → 5.369 毫秒，构建耗时约少 29%**。这是首用构建的隔离 CPU 基准，不是输入端到端延迟、全局 FPS 或 Windows 性能。
- 父版和当前版 Godot 原生 GLB 解码比较：全部原表情位置、两块表面的微笑目标位置逐项相同，原眨眼目标的位置/法线/切线逐项相同，贴图字节相同。对独立中心差分参考场，原生目标所有法线角度差 <0.010°、所有切线角度差 <0.019°，切线手性不变；35/35 专项包含启动时不预建微笑网格、初次/缓存、眨眼、取消和原生导出。
- 既有独立 GLB 检查 39/39，检查拓扑、绑定、变形边界、原眨眼保留，以及 76 个吻合的材质接缝位置。未加载整套角色展厅或游戏；没有修改角色资源、外观设计、嘴角幅度、节奏或动画输入。

```sh
# 不需全身模型；测试只使用项目内随附的中性头部及其原纹理。
godot --headless --audio-driver Dummy --path . --script res://tests/visuals/test_smile_field_build.gd -- --bench
# 要验证 GLB，先创建输出目录，再导出后用独立解码器检查：
mkdir -p /tmp/neutral-face-check
godot --headless --audio-driver Dummy --path . --script res://tests/visuals/test_smile_field_build.gd -- /tmp/neutral-face-check
python3 tools/art/check_portrait_smile_export.py /tmp/neutral-face-check/neutral.glb /tmp/neutral-face-check/smile.glb
```
