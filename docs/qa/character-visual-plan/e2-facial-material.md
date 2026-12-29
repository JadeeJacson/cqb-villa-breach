# E2 · 普通人物眼部高光与头发透明材质筛选

E1近景发现原人物眼部粗糙度0.7，虹膜显得有些发灰；源头发有22.77%部分透明像素，不应不经图像比较直接切成不透明或 alpha mask。本轮只改一个现有材质参数进行实际视觉对照，保持原漫反射与源模型。

- 眼部两候选：roughness 0.24/0.40，原值0.7，不改眼部形体、贴图和透明模式。真实原始 rest pose 在两种固定机位照明下重新导入 Blender，0.24对比中虹膜颜色和小高光更清楚，0.40略弱；选择0.24作为独立普通容貌的可选艺术档，不作为正式角色默认。只改 Human.low-poly 的 roughness；全GLB 12,537,912 B（较源少16字节，仅JSON序列化差异），全部12,471,856字节原BIN不变，所有非材质记录与其他材质完全不动。
- 头发两候选：roughness0.85（源0.7）与 alpha mask cutoff0.20（源BLEND）。MATTE只稍改变宽高光，未明显改善原头发质感；MASK近看出现更硬的前额和侧发纹理边缘、局部发丝断隙，拒绝。**保留原头发材质和透明设置**，不通过参数凑数。未来若想明显改善，应选更合适且许可明确的普通发型结构资产，不以滤镜冒称写实。
- 实际Blender4.3.2 Cycles CPU 640×640、48 samples、seed22，原始与四候选两视图，共10幅真实GLB渲染。眼0.24两固定视图的眼部区域8bit RGB RMS 5.4817/4.5193，眼0.4为2.9587/2.9754；差异量，不是评估分数。没有实机GPU/完整游戏或全角度透明测试。

选中候选 SHA256 34e68c1b8eeec84b95ccdc2126434c92517c006fa5fe09791a4ec02da95dd521，同源重新构建字节一致。原E1美术展台追加F5独立静态普通人像近景，F1原始/F2眼部候选，F3返回人物/手臂，不改实际游戏。真实 Godot 4.7.2 独立眼部导入、材质回退、固定休息姿势合同11/11，E1回归58/58，零引擎ERROR/WARNING。初次测试把glTF BLEND硬编码为Godot TRANSPARENCY_ALPHA，实际导入的枚举不等；正确按原始与候选实际枚举一致性验证，并保留了完全相同的glTF源BLEND记录。原正式角色和资源不改，候选均可回退。

    python tools/character_visual_lab/dressed/facial_material_study.py --source artifacts/character_dressed_lab/human-motion-conservative.glb --profile eye_24 --output artifacts/character_dressed_lab/human-motion-facial-art.glb
    godot --path . res://scenes/labs/skin_surface_studio.tscn
    godot --headless --path . --script res://tests/facial_material_contract.gd

实物离线固定机位复核：blender -b --python tools/character_visual_lab/dressed/render_facial_material.py -- --asset <GLB> --out <目录>。E1细皮肤与E2眼部目前是各自独立对照，不伪称已合并或正式替换。详见 [E2结构化证据](e2-evidence.json)。
