# R1严格物理机制检查点（失败保留，未采用候选）

生产`character_ragdoll.gd`保持SHA256 `1673977a1ad9d181d55afb6e042022a3895a74968b754c435d5ad453db47e640`。所有试验在隔离工程运行、finally还原；未改全局物理、原2cm/4秒/速度/持续时间门槛，也未缩小形状。严格基线389/10，不能用受控23套7985/0代替。

- 接触确认后低速原生阻尼：389/10，失败；没有证明能自然稳定。
- 旋转+平移预测世界碰撞，零恢复系数原生冲量、有效惯量分母：389/10；站立峰值约5.07cm→2.81cm仍越2cm，墙侧反而约4.05cm，全部自然稳定仍红。撤回；不是最终非穿透算法。
- 局部6DOF angular ERP .5→.1：389/10，步行峰值约4.55cm更差，全部自然稳定仍红。撤回；非根因修复。
- 精确Godot4.7.2源码`physical_bone_3d.cpp`（commit ed1daf0bf001b61586d9930840f2f1394092c079，文件blob f88e7d32e3b1215fcd73b842a6a106a78a9bfb8d）中SixDOFJointData::_set的angular_limit_upper/lower先执行Math::deg_to_rad(real_t(p_value))。本项目写入度数正确；不能错误地再转换一遍。源码 https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/scene/3d/physics/physical_bone_3d.cpp 。
- 精确引擎GodotStep3D::_solve_island源码说明joint priority会在普通接触解完后仅重复高priority关节，不是对子布娃娃接触+关节一起增加迭代。未将此误称局部完整求解器优化，也未盲加priority。源码同commit的modules/godot_physics_3d/godot_step_3d.cpp。

此前damping、无外部couple、无self guard、linear restitution的失败见R2报告。多假设已证伪，按REPLAN先推进独立R3/R4/R5/R6，严格R1仍为高优先级已知失败，不宣称找到完整根因。下一次更改需要独立重力/关节/接触能量或求解次序证据，以及原严格5例和受控23套回归。
