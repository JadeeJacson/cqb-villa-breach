# R1 严格布娃娃联合诊断（仍失败）

官方 Godot4.7.2 ed1daf0bf；PR81恢复基线，原物理生产源码 SHA256 `f0016e9426eacc5f7ceb74d650255311b8ad267389ce982eddafbaee8ff67d16` 未改。

## 重新跑的原始门槛

严格 verify_ragdoll **389/10、exit1**。五个样本均超2cm穿插且4秒未自然稳定：standing .05072263m、crouch .02177984m、walking .02655375m、wall .02442207m、stairs .02800816m。强制timeout不改写natural，未删/放宽任何断言。

## 新联合采样

新增独立 `diagnose_constraint_energy.gd/.tscn`，保留原389项断言；增加直接物理状态线/角速度、动能、接触点/法向/冲量、父子锚点间隙和角度限制误差。contact report设置可能改变求解顺序/轨迹，故不称完全非侵入采样。

首轮角度参考错误地采用 A^-1B；查验**同版本官方引擎源码**后改成 B^-1A 与XYZ Euler，首轮日志保留但角度部分无效，不能拿它判定唯一根因。修正版仍389/10。后期低总能量下少数低惯量肢段残余角速度仍高于原门槛；关节角误差和接触相互作用尚未建立唯一因果。

精确源码确认：PhysicalBone将degree属性转radian；实际关节B^-1A；PhysicalBone速度是直接状态实时同步，不是陈旧getter；六自由度默认angular-limit maxforce300而非0；GodotPhysics线性motor/spring未实现。因此不以改单位、假force0、加spring或陈旧速度解释失败。

## 独立机制对照：原生铰链

只在隔离副本将四个hinge由6DOF改成原生hinge，保持同一捕获关节帧与弯曲范围、碰撞体/质量/接触/阻尼/测试门槛不变。理论目的是减少Euler锁轴与接触冲突。实际严格 **389/12**，wall/stairs额外出现锚点间隙失败；故否决，**未接入生产**。完整diff、源副本和日志保存，不以standing穿插局部减少掩盖退步。

下一步应在独立单链+地面反例分离旋转穿透与静态关节泵能，验证接触法向冲量/角冲量因果后再改生产；不继续盲扫ERP/阻尼，不将presentation保持叫自然sleep。当前R1仍阻塞整模块验收。
