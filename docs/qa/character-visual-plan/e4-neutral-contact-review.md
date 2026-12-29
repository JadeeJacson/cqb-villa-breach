# E4 · 独立中性布娃娃真实姿态回放与美术验收

C2 的被动中性人偶展台先前通过了物理骨稳定、复位等离线检查，但不能证明**真实蒙皮表面与地面自然接触**。本轮没有修改模拟或角色，只增加可重建的实际姿态记录和离线美术审查。

## 实际数据与重放

- 原中性CC0 mannequin源裁剪SHA256：08d3dcb5fba5f1c498cfb42e75b2b68af9c5d78d8c3715a6bea69ef84ba44b57；按原C2项目和已锁定的MIT构建器重新准备。11个原仓库Git blob逐字节核验。
- Godot 4.7.2 ed1daf0bf / Jolt 实际运行原独立中性释放场。利用原骨架 PhysicalBoneSimulator3D 的 [modification_processed 信号](https://docs.godotengine.org/en/4.7/classes/class_skeletonmodifier3d.html) 记录最后修改姿态；不从普通 process 误读被覆盖的非当前姿态。60Hz共241个实际tick（0..240），两次独立记录的姿态和静态数据逐值一致；第二次只增加固定源SHA。髋观察点Y 1.023468→0.140773米，与既有独立结果一致。零Godot ERROR/WARNING。
- 原实际导入的1网格、2材质面、8,546顶点记录、13,744三角形及53个命名skin bind。离线从原顶点/权重、当前世界骨骼变换和原 inverse bind 矩阵重建实际每顶点位置，保留原姿态和材质。每3个真实tick采样（20Hz）、81帧，无人工动作替代；坐标转换和源面绕序明确，原录制数据可复算。重新从同一个捕获JSON生成NPZ字节一致。
- Blender 4.3.2 Cycles CPU 12 samples、640×480逐帧真实网格重放，编码视频640×540加文字标识、20fps/81帧/4.05秒。每一帧哈希、视频哈希均已记录；无音频或补帧。地面维持原高度0，没有向上移动网格掩盖缺陷。不是Godot原生画面或GPU开销。

## 可见问题：美术质量验收失败

| 实际样点 | 测量到的最低蒙皮Y | 低于地面1 cm的顶点记录 |
|---|---:|---:|
| 0.50s（tick30，20Hz样点最大穿插） | -11.12 cm | 5,715 |
| 4.00s（tick240，静止观察） | -7.20 cm | 1,240 |

这些是录制的原模型蒙皮CPU重放顶点值，不是碰撞几何的穿透深度或所有连续时刻；肉眼也能看到局部被地板遮掉。之前的15物理骨稳定性/复位测试不覆盖此缺陷；**不能把已有合同通过当作视觉合格**。本轮保留原始数据与原模型、不改碰撞/动力学，不因展示而隐藏瑕疵，不接入正式角色。需要独立视觉品质再验收才有资格讨论后续艺术方案。

## 可复现入口

已用原C1/C2命令准备并导入独立中性人偶项目（详见本目录README C2）。新增只读姿态捕获模板由既有 prepare_ragdoll.py 自动带入生成项目。使用新输出路径：

    godot --headless --path artifacts/character_ragdoll_visual_lab/project --fixed-fps 60 --script res://capture_neutral_pose.gd -- <absolute-capture.json>
    python tools/character_visual_lab/bake_neutral_replay.py --capture <capture.json> --out <replay.npz>
    blender -b -t 8 --python tools/character_visual_lab/render_neutral_replay.py -- --replay <replay.npz> --out <frames> --start 0 --end 81 --samples 12
    python tools/character_visual_lab/encode_neutral_replay.py --frames <frames> --report <replay.json> --out <replay.mp4>

Python依赖NumPy/Pillow、编码FFmpeg；输出另行保存，不在仓库提交大二进制。原始C2 studio、构建器、profile及正式游戏完全不改。见[e4-evidence.json](e4-evidence.json)。
