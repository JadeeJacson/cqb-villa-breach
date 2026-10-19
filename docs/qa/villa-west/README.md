# M1 一层西翼：家具与可见内容 Stage1 / PR20

## 当前交付

恢复后继续同一人的顺序制作，不启动子代理。远端PR19仍c880246、M1仍4f62689，未覆盖后续成果。新阶段PR20基于PR19：`feat/villa-west-visible-stage1-20261016` → `feat/villa-b1-visual-stage1-20261016`；未自动合并。首检查点cd0ebeb已远端保存。

范围仅一层书房、西翼走廊、储藏室的家具与可见内容首轮。独立附加Builder组合实际M1+B1，不改原结构JSON、B1代码、正式主菜单/F5入口，不将全屋说成精修完成。

### 实际建造

- 书房：1.8×0.8m桌、0.6×0.6m椅、1.45×0.5m书柜、0.55×1.1m矮柜。家具安排在现有楼梯占地以北，保留原房门、室外门与B1梯口；不是把书房当空房间重新规划。
- 储藏室：北侧3组1.7×0.65m储架、南侧2×0.65m储架，带箱体/标签。实测西院门85–100°扫掠打到第一组，局部把北架整排向东调整，不改房间或门。
- 走廊：0.4×1.1m窄玄关台。总9件真实尺寸实心简化碰撞，在导航烘焙前生成；全部模型构件不超物理包络，保守实心碰撞不允许按可见桌下/书架缝隙推断通行/穿射。
- 沿用实际VL_Walnut材质，补书籍、桌面文件、公告板、房间/方向标牌、踢脚线、6扇门双面框。浅表装饰不新增碰撞或硬掩体。仅处理西翼灰盒外壳，不替换已导入客厅/服务翼资产。
- 3盏原有西翼补光调整为带真实阴影的实用光源，并装实体天花下可见灯具。源数不增，新增3盏阴影预算未经目标GPU性能验收。
- 6个WestNavOpenLeaf源：仅导航layer128/mask0，尺寸姿态逐个对照真实生产Door由portal.start侧默认推开100°后的状态。不参与角色/射线，不代表任意动态门态重规划。

### 实测与失败记录

- 恢复：官方Godot4.7.2 ed1daf0bf，项目导入退出0；B1关键契约97/0。上阶段9项源指纹逐一匹配，B1实现未改。
- 家具首次实际门禁93/4：三个支撑射线命中自身盒边缘，改为只排除被检家具自身RID来检查真实地面；储架被外门扫中则移动实际家具。红日志保留，不降尺寸/开门角/运动门槛。
- 修正后93/0；补交叠、房间边界、书房→梯顶连续通行142/0；补墙面支撑145/0；最终补门框净空 **151/0，16次真实Player行走**。覆盖6条一层进路、B1内梯下行、书房到梯口连接，均双向；连续路线只在每条初始设置位置，不在过程中搬角色。原水平单步上限.18m保持。
- Python **6/0**，规格重生成完全一致、依赖hash、真实占地、梯洞避让、唯一家具与连接保留。
- 实际F6场景构建与检查快捷键 **7/0**；最终导入退出0，无SCRIPT ERROR/ERROR。检查键的传送是开发预览功能，不当作任务/连续通行成绩。
- 最终家具测试仍有 **2个ObjectDB退出泄漏警告**（较早轮14/8），未修复。软件图形端VSync不支持警告保留，不能称无警告。

### 实际图像审阅

最终5张960×540 Godot Compatibility/llvmpipe环境摄影：书房正反、储藏室、走廊、书房与地下梯连接。75°FOV/2048shadow atlas，无角色、无敌人/HUD，不是概念图或完整实战证据。按世界包围盒隐藏其他区域来减软件渲染开销，保留相邻实际墙；梯口图恢复真实B1可见层及其光源，不能用其他摄影隐藏处评价全图漏光。

已逐张审阅。首摄影裁剪误把隐藏的旧实心占位视觉重新打开，模型看成黑块；修正为保留原可见状态后重拍，未改实际家具模型来掩盖错误。梯口首角度只看到护栏/隔离黑区，最终改从实际梯顶向下观察并保留B1。

### 未验收与下一批

本批是西翼家具/可见内容首版，不是最终精细美术或整栋任务完成。没有新增敌人、人质、正式任务与声音；未做人工站蹲贴近体验、全门态动态导航、长时交火、默认Forward+全角度漏光或Windows目标GPU性能。二层其余灰盒和外院表现仍待逐房完成。

下一批顺序：二层西走廊、次卧和公共浴室，同样先实尺寸可碰撞家具，再检门与路线、补表现、拍图、阶段PR；不扩张蓝图或覆盖已导入的北卧室/起居翼资产。

## 恢复与运行

本轮系统重启后/data仍在，但Xvfb与libXcursor等系统包丢失，不能只因uptime重置就断言项目文件丢失。引擎在`/data/engine/Godot_v4.7.2-stable_linux.x86_64`，工程`/data/cqb-runtime`，先确认存在/版本，再导入。

图形依赖恢复：xorg-x11-server-Xvfb、libXcursor、libXrandr、libXi、libXinerama、libXrender、mesa-libGL、mesa-dri-drivers、libxkbcommon、libXfixes、alsa-lib；Xvfb :99 1280x720x24，DISPLAY=:99，XDG_RUNTIME_DIR=/data/xdg，LP_NUM_THREADS=2。依赖安装只属于沙箱环境，不修改项目依赖资产。

独立预览 `scenes/dev/villa_west_m1.tscn` F6：F1书房/F2储藏室/F3西走廊/F4地下分流厅/F5地下目标房；F6灯/F7质量，WASD/鼠标/F门/T手电。无任务，无敌人；开发检查键不是完整任务。

```bash
python3 -m unittest discover -s tests/villa_west -p 'test_*.py' -v
godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_west/verify_west_furniture.tscn
godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_west/verify_west_preview.tscn
WEST_ART_OUTPUT=/absolute/output godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 960x540 res://scenes/dev/capture_villa_west.tscn
```

可用WEST_ART_VIEWS筛选摄影，不缩减回归。源/图指纹见source-image-sha256.json，所有早期错误与最终通过日志在本目录。原图/ZIP保存于Notion新西翼制作进度，不仅保存在沙箱。
