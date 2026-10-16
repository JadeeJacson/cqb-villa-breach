# 二层七区家具与可见内容 Stage1 / PR21

## 当前成果

用户要求后续按整栋自主顺序推进，不逐批询问；仍由同一代理顺序工作，不启用子代理。阶段成果保存Draft PR，不自动合并。本阶段PR21：feat/villa-upper-furniture-stage1-20261016 → feat/villa-west-visible-stage1-20261016（基于PR20 64c1df446f33edb4bf5af3d8abb0b030c3ab24c7）。检查点2ff8097、1469001均已保存远端。

二层西走廊、次卧、公共浴室、主卧、衣帽间、主卫、起居室，20件实尺寸家具。164个盒/圆柱物理构件，逐件与可见模型的尺寸/变换对应；倒角轮廓仍是保守盒碰撞，不宣称逐三角形命中。桌腿、桌面之间真实留空，不再用全高度实心代理。倒角、柜门缝/把手、床架床品、床品缝线、浴缸、龙头、镜架支撑、浴柜门与拉手、两套毛巾架、书本、墙饰、卫浴砖缝。镜面是金属材质着色，不是实时平面反射；细小书本/缝线/墙饰不作为硬掩体。

保留原蓝图、碰撞地板高度3.4m、北卧室已有导入资产、原主菜单与正式游戏入口。附加7扇二层门框和默认开启姿态的仅导航门叶；不是任意动态门态重规划。原7盏二层补光源数不增，改为真实阴影并安装实际天花支撑灯具，新增阴影成本未经目标GPU验收。

## 实测门禁

- 最终家具、全世界碰撞交叠、地面/房间支撑、原锚点站立净空、门框、7门两侧0..100度扫掠、灯具及墙饰安装、墙饰前方不被家具遮挡、桌下真实空隙：255/0。
- 14条路线双向共28次真实生产Player连续通行；含正门→主卧、后门→北卧室、西院→露台、侧门→公卫四条跨层主线；不在过程中重设角色位置，原水平单步.18m门槛保持。
- 独立预览与5个房间检查键8/0；Python规格6/0；倒角网格8/0（44三角形、闭合、顺时针、非退化）。
- 旧西翼回归151/0、16次连续通行；B1美术97/0；旧西翼全部源指纹匹配。并未把这些旧阶段成绩算成新二层成绩。
- 退出ObjectDB警告间歇出现0或2个；最后255/0日志仍有2个。未宣称泄漏修复。Compatibility软件端VSync警告保留。

## 失败与实际图像审阅

保留全部红绿日志：重复部件名导致查找失败，改为稳定唯一名称；早期收缩薄盒为负导致ERROR，改为等比内缩；2幅墙饰朝向/位置错误；追加站立检查在Player创建前调用，11项失败，修正初始化顺序；复查次卧反向画面发现墙画被衣柜遮住，移到床头实墙并追加前方空隙检查。镜架首版支撑杆伸到镜面前，缩到镜框底部后复拍。未降低尺寸、开门角度或通行阈值。

首张次卧图暴露继承一层墙顶与二层地面共在3.4m的闪烁露白。增加3mm可见地面饰层，物理地板仍3.4m；卫浴砖缝随饰层放到3.404m。修复后复拍并实际查看，无原白条。

8张960×540实际Godot环境截图均逐张审阅：次卧正反、公卫、主卧、衣帽间、主卫、起居室、走廊。Compatibility/llvmpipe、75FOV、2048阴影atlas、无角色/HUD；按实际世界包围盒裁掉其他楼层以降低软件渲染开销，不用于证明整图漏光或正式实战。两卫浴镜架和次卧墙画在各自最后修正后局部复拍；源与最终图片指纹分开保存，不能据此声称8张均来自一次完全相同的引擎进程。主卫镜头只展示浴缸/部分柜体，卫生间共用模型另在公卫看图；没有完成每件家具全角度摄影。

## 运行与下一阶段

工程/data/cqb-runtime，引擎/data/engine/Godot_v4.7.2-stable_linux.x86_64（4.7.2 ed1daf0bf）。F6独立scenes/dev/villa_upper_m1.tscn；F1次卧/F2公卫/F3主卧/F4衣帽间/F5起居室，F6灯/F7质量，WASD/鼠标/F门/T手电。检查键是开发用传送，不计作连续路线。Esc指向原res://scenes/main.tscn，但当前沙箱为逐文件恢复的局部工作副本，缺少该正式主场景；因此未验收Esc/F5，不凭当前本地缺失去改远端正式入口。import1的该缺失错误保留。

```bash
python3 -m unittest discover -s tests/villa_upper -p 'test_*.py' -v
godot --headless --path . -s res://tests/villa_upper/verify_furniture_mesh.gd
godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_upper/verify_upper_furniture.tscn
godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_upper/verify_upper_preview.tscn
DISPLAY=:99 XDG_RUNTIME_DIR=/data/xdg LP_NUM_THREADS=2 UPPER_ART_OUTPUT=/absolute/output godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 960x540 res://scenes/dev/capture_villa_upper.tscn
```

本阶段是二层程序化可见模型首版，不等于整栋最终精细美术。尚未验收人工站蹲贴近、完整活跃AI任务、所有动态门态、默认Forward+全角度漏光、目标Windows GPU帧时间、声音和整体正式入口集成。后续已直接推进外立面/屋面收边、院落和露台；依然限定原有实际支撑平台，不扩张蓝图、不造假窗洞。

本地git status包含早期恢复的B1等内容，不作为本阶段远端差异。仅上传本阶段显式文件，源/图指纹见source-image-sha256.json，实际图ZIP另存Notion，避免只留沙箱。
