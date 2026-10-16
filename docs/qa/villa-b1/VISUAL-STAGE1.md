# B1 visible stage 1

## 最新阶段：B1 可见内容 stage 1（2026-10-16）

本阶段在 `feat/villa-b1-visual-stage1-20261016` 上工作，基于 M1 分支 `4f62689` 建立独立阶段 PR，目标合回 `feat/villa-m1-full-structure-20261016`；不是另行分工，不自动合并。先保存实现与证据，再更新截图与最终回归。

已接入实际 B1 builder 与 CQB encounter：11件原家具占位的程序化可见构件、酒瓶、档案抽屉/拉手/索引、桌面纸张、沙发坐垫、货箱、洗衣机滚筒/面板；墙裙/踢脚线、60cm砖缝、房间牌及服务管；原7盏B1光源增加可见灯具并区分冷暖，不增加世界光源数。没有改房间、门位、碰撞尺寸、导航代理或任务规则，B1及切片JSON/hash原样保留。

新增 `villa_basement_dressing.gd`，基本构件在整图B1预览中应用；5件CQB专属家具仅在切片加入，导航烘焙前完成。显示上的开放货架/桌下空间仍保留原保守整块碰撞，不宣称已经细化为逐构件射线或可破坏结构。

新增真实引擎环境摄影入口 `scenes/dev/capture_basement_art.tscn`，同一套实际builder/家具代码、站立眼高位置、75°FOV。为隔离软件渲染成本仅隐藏非B1楼层与其灯；无玩家/敌人/HUD，因此是环境展示图，不是完整任务实战截图。Compatibility/llvmpipe、960×540、2048阴影atlas，关闭不支持的SSAO/glow；不代表默认Forward+或目标机性能。压缩纹理仅为软件观测按同像素解压，不保存或替换资产。

尺寸契约首轮45/1：档案柜抽屉外沿约1mm误差；直接将抽屉/拉手内收，未放宽断言，第二轮45/0。首轮图还发现整块柜体遮住抽屉、设备外壳遮住滚筒，已局部退让可见外壳，不动碰撞。保留红日志。静态照片与结构验证不代替活跃AI、声音、漏光或性能验收。

下一步：检查并发布修正后的逐房图片；保存最终CQB通行回归与图像指纹；再做门框细节、墙面材质层次和站/蹲视线。当前仍为阶段程序化美术，不是全层精修完成。


复现：
```bash
godot --headless --path . res://tests/villa_b1/verify_basement_art.tscn
B1_ART_OUTPUT=/data/b1-art godot --rendering-method gl_compatibility --path . res://scenes/dev/capture_basement_art.tscn
```
