只输出测量的诊断，不是验收套件；exit0不是布娃娃通过。独立验证工程运行Godot --headless --fixed-fps 60 --script res://tests/ragdoll/diagnostics/contact_control.gd。free_bones从未创建关节，不能用JOINT_TYPE_NONE清除已建关节替代。比较相同胶囊/盒、质量、阻尼、CCD的PhysicalBone与RigidBody瞬时穿入和服务器/节点同步；完整布娃娃仍以verify_ragdoll.tscn为准。

long_rest.gd为12秒独立观察：DIAG_FREE_ANGLES=0保持默认角限位，=1仅诊断去角限位。默认character_ragdoll.gd仍4秒，退出0不是验收通过，diagnostic_12s_forced仍未自然停稳。
