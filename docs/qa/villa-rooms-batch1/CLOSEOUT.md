# 首批独立卧室收尾与交接

本次收尾仅针对 PR #9 首批卧室，不扩第二房、不接公共别墅、不自行合并。依赖 PR #3 基线 `8084d8e6596fd15f93524d29eb1a5b8cf2bcfea6`；收尾开始远端再次确认 PR #3 与本分支 HEAD 均未被其他人更新。以下为新运行结果，不沿用其他 agent 数字。

## 1. 生命周期问题的结论

- 旧最终 Balanced 的 11 ObjectDB 警告保留。新 verbose 诊断再次复现 3 个泄漏，类型为 AudioStreamWAV / AudioStreamPlaybackWAV，见 closure/diagnostic-balanced.log。
- 第一次 QA 停音后加 SceneTreeTimer(0.25) 仍出现 7 个泄漏；31 条脚本断言全过也不能判“退出干净”。原测试版本、日志和结果保留，见 closure/attempt1-*、closure/closure-01-balanced.log。
- `--fixed-fps 60` 禁用实时同步，SceneTreeTimer 跟随模拟 delta，不能证明音频混音线程获得0.25秒实际时间。最终仅在自有 verify_batch1.gd 的测试结束调用现有 `AudioManager.stop_all()`，释放测试场景，并用 Time.get_ticks_usec 单调时钟等待至少250ms，每帧 OS.delay_msec(2) 让出执行时间，再退出。没有关闭诊断、清空音频库、替换生产脚本或修改音频驱动行为。
- 六次独立 verbose 进程：Balanced/Low 交替，各三次 **31 passed / 0 failed / exit0**；实际等待0.25042～0.25210秒，ERROR/WARNING、Leaked instance、Orphan StringName均0。完整八条双角色定向路线每次都重新执行，不只是生命周期空场景测试。见 closure/attempt2/results.json 与六份原日志。
- 仅结论为**本夹具正常退出稳定复测通过**，不是生产音频系统修复、音频输出听感验收、全游戏生命周期保证。

## 2. 输入、资产与源

- 新增实际独立预览输入夹具，实例化真实 north_bedroom.tscn，向 viewport 推送 F6/F7/Esc 和生产手电动作。验证 Balanced→Low→Balanced、三灯阴影flag、关灯和扩散面发光同步、生产手电、仅释放鼠标、不改输入绑定、退出清理。
- headless 输入14/0、exit0，verbose无 ERROR/WARNING 或泄漏。原生窗口补验结果见下。
- 静态资产 audit 再跑exit0：16资源、15张嵌入图、27,582三角、20个静态Box（含预览平台，不含生产门Box）；模型/贴图/灯光/碰撞/门及路线没有在收尾阶段改动。原round3六张原图与隔离12图仍适用，但**不是本轮新拍图**。
- 本轮再次打开源：Blender4.5.3 LTS，129对象、126网格、15/15贴图packed、未打包0，exit0；源SHA256仍为 `8d8e613dfadacdf99ab29021e5484d3459f900820a8f5b5cace57805973ac0a7`。
- 在空目录只复制远端运输分片/还原脚本，实际还原原始blend和49张PNG，与已交付原字节逐一相同。40个恢复基线文件SHA256再次核验未变。证据见 closure/clean-restore.json。
- 沙箱工具二进制仍在，但本轮系统显示依赖和 libGL 搜索路径缺失。首轮Blender源检查exit127原日志保留；使用已安装自带mesa库的 LD_LIBRARY_PATH 后新轮exit0。原生窗口初次未启动：xvfb-run不存在；实际重装显示依赖，日志/退出码保留。不是假称环境从未变化。

## 3. 原生窗口补验

- 首次原生启动因 xvfb-run 缺失而未启动引擎；依赖重装后首个原生运行受90秒包装器超时限制，exit124。日志虽随后写出14/0，仍不把该轮算成功；保留 closure/preview-input-native-round2-1.log 和 preview-native-results.json。
- 明确指定当前沙箱可用的 lvp_icd 软件Vulkan驱动，避免自动枚举并不存在的PowerVR/DRM设备；新轮每次允许240秒，原生窗口连续三次 **14/0、exit0，ObjectDB/Leaked instance/ERROR均0**，无超时。Forward+ / Vulkan / llvmpipe，不是兼容渲染器偷换结果。见 closure/preview-native-round3-results.json。
- 三份 verbose 日志各有 **15条 RGB8→RGBA8 图像格式回退 WARNING**。这是当前软件驱动对已交付15张内嵌RGB贴图的运行时格式转换提示；模型/贴图未因此改写。**原生窗口日志不称完全无WARNING**，没有过滤或关闭其输出，也不代表其他显卡兼容性已认证。
- 本测试实际加载生产Player/Buddy和完整独立预览，向viewport投递事件，不是直接调用F6/F7处理函数。它是自动化原生输入，不是人类全游戏游玩；没有在本轮另拍六张新截图。

## 4. 可复现命令

Godot 4.7.2.stable.official.ed1daf0bf；Blender4.5.3 LTS / exporter4.5.48；原生渲染Forward+ / Vulkan / llvmpipe软件驱动。所有脚本保留生产玩法原字节，实际工程为省略菜单/UI二进制的工程外最小夹具，不是完整clone或完整游戏。

```bash
python tests/villa_rooms/prepare_fixture.py /data/bedroom-fixture
python tests/villa_rooms/verify_shutdown.py \
  --godot /data/tooling/Godot_v4.7.2-stable_linux.x86_64 \
  --project /data/bedroom-fixture --output /tmp/bedroom-shutdown-new-run

/data/tooling/Godot_v4.7.2-stable_linux.x86_64 --headless --verbose \
  --path /data/bedroom-fixture --fixed-fps 60 tests/villa_rooms/verify_preview_input.tscn

VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json \
xvfb-run -a /data/tooling/Godot_v4.7.2-stable_linux.x86_64 --verbose \
  --path /data/bedroom-fixture --audio-driver Dummy --resolution 640x360 \
  tests/villa_rooms/verify_preview_input.tscn

python tests/villa_rooms/audit_assets.py
LD_LIBRARY_PATH=/data/tooling/blender-4.5.3-linux-x64/lib/mesa \
/data/tooling/blender-4.5.3-linux-x64/blender --background \
  art_sources/villa_rooms/batch1/north_bedroom.generated.blend \
  --python tests/villa_rooms/audit_source.py -- /tmp/bedroom-source-audit-new.json
```

verify_shutdown.py 每次写入新目录，拒绝覆盖旧轮次；不仅检查exit0和31/0，还在进程结束后检查 verbose 诊断。原生结果与静态/源命令的退出码、日志SHA256和实际命令统一见 closure/index.json。

## 5. 冻结归属与公共集成接口

- 独占目录维持 README 的八个前缀。收尾仅变更 tests/villa_rooms 与本QA文档/日志；生成器、模型、材质、运行builder及数据规格未动。旧Blender重建候选、其他agent角色/灯光成果未触碰。
- 房间：X[0,6]、Z[-10.6,-5]，地面Y3.4、顶Y6.5；门洞南墙X[4.6,5.8]、Y[3.4,5.6]，生产门铰链(4.6,3.4,-5)。这是用户已批准的新设计，邻接UpperGallery目前未实际贯通。
- 场景agent需要先协调 UpperNorth 门洞、墙/楼板/天花归属去重，再接入自己的导航区域并重烘焙。不可直接实例化当前standalone builder：它会配置独立world nav栅格/Environment，且含未装修staging平台；公共集成不应带入这些对象。
- 可复用RoomModels、碰撞表、门位/门叶、本房局部材质与三灯局部质量行为；新灯不得擅自加入公共allowlist。主入口、菜单/任务链、人物输入绑定均不属于本批。

## 6. 明确留给集成/后续阶段的事项

**非本独立房间阻塞，但不得称已验收：**公共门洞/楼层接缝/全楼灯光，完整小队命令树/敌人战斗布点，主菜单/Esc菜单/任务恢复链，完整工程导入/全游戏回归，Windows/4060或硬件性能、发行包。原生输入测试不是人物武器美术验收，headless音频清理不是有声输出验收。

当前美术限制不隐藏：点阴影硬边、Low吊灯壳体偏黑、窗外无真实景观、简化玻璃反射、门外平台未装修。三灯隔离是隐藏非shell家具后的建筑遮挡测试，不认证完整灯罩自遮挡/间接光或全楼无串光。首间独立闭环到此冻结，保持Draft等待协调，不用新增房间掩盖限制。

防重置备份为本批独占内容，不是整仓：包含真实可编辑源、原始/处理贴图、运行资产、所有原图与失败/成功日志、新QA工具及本记录；每文件SHA256随包。远端保留blend/PNG无损文本运输分片和校验还原工具。
