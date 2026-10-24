# P18 · 正式回放控制（2026-10-24）

在同一 PR #56 分支追加，不改默认回放开关，不改 main，不强推。

## 本片实际交付
- 正式死亡回放接入真实采样时间的前/后逐帧、0.25/0.5/1/2/4 倍速、从头播放、场景局部键盘快捷键。
- 独立自由观察视角：Tab 切换；在回放画面按住右键拖动，WASD/QE 移动，Shift 加速。拖动时间轴不拉回录制机位，返回跟随时恢复最新录制机位。
- 记录实际相机 FOV（含 ADS），4B 对象无关 payload；旧空 payload 明确回退 75°，不改 v1 文件 schema/精度/预算。不从实时相机补读历史数据。
- 静态 MultiMesh 原来被降为普通 Node3D，本片保留静态 MultiMesh 及几何层/阴影；不冒充动态附件或特效支持。
- 关闭恢复原暂停和鼠标模式、清理指针/播放状态；解码失败隐藏动态木偶并显示错误，重开前不继续假播放。

## 有效验收
官方 `4.7.2.stable.official.ed1daf0bf`。最终同源码两次新进程、独立用户目录 `accepted1/`、`accepted2/`：
- controls 87/0：真实 production live_replay/player/camera/visual_track，原生节点/Viewport/信号/按键分发；只有 EventBus 声明与 Ui 控件工厂为明确 fixture。
- 既有核心 10153/0、精度39/0、采集契约289/0，全部 exit0、0引擎错误/0警告。
- Python 证据门禁13通过。新增 .uid 来自最终引擎导入；既有生产 UID 未写入/重置。
- 记录相机 payload 经既有文件保存/读取原样往返；**仍依赖会话内视觉原型，不是独立可移植生产回放文件**。
- 87 包括真实输入队列分发、合法采样间隙/隐藏锚点/64位时间戳、FOV拒绝原子性、自由相机、源 actor/camera 释放后的播放、暂停与关闭恢复等，不是87种完整玩法。

## 探索失败完整保留
`initial` 是测试局部类型推断错误；`green1` 错用 --script 导致 autoload 未创建；改为真实 scene 后 `green2` 揪出新增代码的 `%g` 非法格式，随后已修。
`green3/green4/final1` 唯一失败是测试在输入队列处理前提前断言；不是生产快捷键吞键证据。改为显式 flush + 两帧后，`green5` 通过。
`unhandled-check` 对照也通过，因此保留原 `_unhandled_input` 路径，撤销不必要的 `_input` 改动。最终 accepted 两次基于这一最小改动。以上探索失败没有记为验收通过，没有伪造旧代码红绿。

## 边界与未完成
- 当前连接读取目录成功，但精确签名 raw 下载终端返回404；直接 MCP 文本源可取。没有取得完整运行资源闭包，本片不是全游戏 compile/UI/verify/ops/buddy 或真实别墅255项重跑。
- 原生 headless + 合成场景；UI工厂/字体非正式 UI，鼠标隐藏在 headless 下会归一为可见，测试比较引擎实际保存的原模式。没有渲染验收/Windows/4060/真实音频或盲测。
- 未重测生产性能，不宣称达到0.3ms。独立生产文件、全拓扑、音频/特效、完整战术/模式训练和人物目标画面仍未结。
- 本轮实际调用 GitHub update_pull_request_branch(expectedHeadSha=0f7d8ff...) 被明确拒绝：merge conflict between base and head；最新PR仍 Draft/dirty。不能将PR旧 base SHA 当成实时main，未覆盖其他人物/枪械/地图成果。

重现：`python tests/replay_live/run_controls_isolated.py --godot <官方4.7.2> --output <源码外的新目录>`。
普通 revert 本片可回退，历史 P17 serializer 不受影响。
