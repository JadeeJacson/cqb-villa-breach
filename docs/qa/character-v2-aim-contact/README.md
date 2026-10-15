# 人物 V2：贴肩与瞄具小片（进行中）

基准 main `e1126c5ed4a8e19700b791001054384ea48afa23`。固定 Blender4.5.4 / Godot4.7.2 / MPFB2.0.18 固定上游重建。仅独立人物实验场；地图、生产角色与主入口不改。

原版实际重建输入新增瞄准门禁：97整数/半帧采样全部失败，最大瞳孔轴线误差约119mm、肩后垫接触跨度0。原版旧通过次数不用于本轮新门禁。测试读取 evaluated mesh 的真实枪托后垫与右肩前表面；legacy-baseline 仅允许旧源显式没有瞄具标签的诊断，不是最终验收模式。

当前提交仅保存失败反证与测试入口；姿态实现、碰撞门禁、原生Rig复测、Godot实际图像与负例均待本片完成，禁止按此提交合并 main。

命令：
```sh
blender -b --python-exit-code 1 --python art_sources/characters/v2/tools/test_aim_contact.py -- --legacy-baseline --report /tmp/aim-baseline.json
```
本门禁不代替逐图目检。主游戏verify/ops/UI/Buddy全量、Windows/RTX4060、音频、转换/脚接触/事件、LFS二进制链仍未验收。原版生成输出指纹在报告中；不宣称与旧.blend逐字节相同。私有仓库CLI克隆失败，使用MCP取得固定文件并核对Git blob；不推本地合成历史。
