## 已保存结果：B1 可见内容 Stage 2 / PR #19

在同一阶段PR继续完成7个室内区域及室外下沉入口的第二轮可见细节；实现检查点49353a9、9fd8c59已远端保存，最终修正与证据见本节对应提交。分支`feat/villa-b1-visual-stage1-20261016`，PR19仍Draft、未自动合并；目标为原M1分支。

- 8扇门补双面木门框；实体门洞净宽与门叶高度不变。11件家具共享同一材质，补细微墙面颗粒、木纹、布面及地砖层次；墙/地采用世界三平面映射，已修正首轮拉伸斑纹。
- 补休息室公告板纸张、档案室时钟、设备间管夹/阀门、开关、房间/方向牌及下沉入口排水格栅。房间、门位、原家具实心碰撞包络与JSON依赖hash不变；未新增落地障碍物或世界灯。浅表装饰无额外碰撞，不当新掩体，开放家具空隙仍不开放通行/穿射。
- 实际环境摄影共11张：7室内、室外入口/排水口、酒窖及档案室低眼高。已逐张检查；同像素重拍文件用SHA256比对确认一致。960×540、75°FOV、2048阴影atlas；同源Builder+B1切片家具，隐藏其他楼层/灯、无角色/HUD。不是概念图、不是默认Forward+/GPU性能验收；楼梯开口的隐藏上层不作正常整图漏光证据。低眼高是相机观察，不等于真实角色蹲行测试。
- 最终美术/包络/门框/材质/墙面四角/排水支撑契约 **97/0**。材质共享首轮90/5、门洞中标牌96/1红日志保留；改实际代码/安装位置，未降低断言。标牌移到实体西墙z=-12.10。
- 本轮CQB **510/0，30次真实家具绕行**；Python **8/0**；实际dev场景最终import退出0，无SCRIPT ERROR/ERROR。
- 美术变化后的两入口活跃自动整局：内梯 **28/0**、外梯 **25/0**，均处理3名威胁、取账本并上层撤离；最大水平单步.0607/.0608m，原.18m断言不变。探针与旧版相同，断言计数受已开门的分支影响，没有删除失败断言。精确瞄准自动控制不是人工平衡/压力验收，也未证明投降上铐整局。退出仍有 **7/6 ObjectDB** 警告，未修复。

本轮交付是全区覆盖的程序化可见内容第二版，不是整栋别墅或B1最终精细资产成品。剩余：精细模型/门叶美术、声音、真实角色站蹲与贴近观感、正常Forward+全角度漏光、人工两入口整局/上铐体验、目标Windows GPU性能。正式M1入口/F5/主菜单不变。

结果图及原图ZIP保存到Notion制作进度，避免仅留本地。源与图片指纹见`visual-stage2-sha256.json`，日志`detail-*.log`。恢复先读本节及`STAGE2-RESUME.md`，不覆盖部分恢复工作区之外的文件。

### 复现

```bash
# engine: Godot_v4.7.2-stable_linux.x86_64
python3 -m unittest discover -s tests/villa_b1 -p 'test_*.py' -v
godot --headless --path . res://tests/villa_b1/verify_basement_art.tscn
godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_b1/verify_basement_encounter.tscn
B1_LIVE_ENTRY=inside godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_b1/verify_basement_live_mission.tscn
B1_LIVE_ENTRY=outside godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_b1/verify_basement_live_mission.tscn
B1_ART_OUTPUT=/absolute/output godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 960x540 res://scenes/dev/capture_basement_art.tscn
# optional B1_ART_VIEWS=wine,archive narrows photography only, never regression scope
```
