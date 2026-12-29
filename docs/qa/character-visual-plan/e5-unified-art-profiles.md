# E5 · 统一独立近观人物美术资产

前面 E1 的低强度皮肤微表面和 E2 的眼部材质分别存在于不同资产，单独展台有多个入口。本轮保留经过实际图像筛选的两项参数，将其组合为一个可实际播放普通动作的近观候选。独立展台只加载一套可见人物；不增加自动LOD或修改正式角色。

## 组合与资源档位

输入固定 E1 skin SHA256 25679bb1a4b0ba12500ee7ab00ba9523164bce50dafcc982c6ec35257ee37971、E2 eyes SHA256 34e68c1b8eeec84b95ccdc2126434c92517c006fa5fe09791a4ec02da95dd521。核对共用 conservative 原始BIN前缀12,471,856字节、原图像/纹理/view、节点/几何/53骨、所有普通动画与原accessor后，在E1中只替换已经筛选的眼部roughness0.24。E1完整12,880,392字节BIN不变，其他材质及非材质GLB记录不变；同源复建字节一致。

- 新近观GLB human-motion-near-art.glb：12,946,836 B，47,214三角形，较D2b原21,235,496 B减少39.03%；SHA256 22148468204ba1d4af04adffb33be41f21bb7dc40ce9c89109d406589937f06c。是文件大小，不是显存或原生FPS。
- D3c独立far几何候选仍12,233,520 B/38,315三角形，不增加近观微表面或眼候选。原始高质量比较档保留。
- D4空手手臂继续提供E1已核验的细皮肤候选（5,557,400 B、10,620三角形），不产生新几何，不改源动作；新增在实际空手动画展台按键切换原始/细皮肤，与当前动作相位一致。

## 实际质量核验

实际Blender CPU四幅固定机位图（48 samples，640×640），近观组合与E2 eye-only的两普通面部机位RGB RMS0.379/0.384，与E1 skin-only在普通idle柔/掠光图0.314/0.210（8bit）。眼部高光和低强度微表面同时存在，原发型与衣着不变；未见新明显材质问题。**差异很小，不将此称为显著写实提升**，近观仍有原发型整体形体和源皮肤局限。

实际Godot 4.7.2新独立组合合同23/23通过：原近规geometry/材质真实导入，原地Walk/.37s与far、original切换后相同相位；空手普通Lift/.62s保留相位和53骨，原/细皮肤可恢复，始终一个骨架。原D阶段本分支两个不同合同单独回归179/179与76/76，零Godot ERROR/WARNING，不作为新功能断言重复统计。原正式项目/GPU没有运行。

## 运行

使用D5完整模型包，准备E1皮肤候选和E2眼部候选（对应E1/E2日志或素材包）。已生成近观候选的增量包可直接恢复到独立artifacts目录，亦可在仓库根目录复建：

    python tools/character_visual_lab/dressed/compose_near_art.py --skin artifacts/character_dressed_lab/human-motion-skin-fine.glb --eyes artifacts/character_dressed_lab/human-motion-facial-art.glb --output artifacts/character_dressed_lab/human-motion-near-art.glb

在原独立全身展台 scenes/labs/dressed_character.tscn，F6–F8选普通动作，F10切换已准备的资源档；near_art是在conservative之后的新候选。独立手臂展台 scenes/labs/dressed_arms_visual.tscn，F3切换原始/E1细皮肤（F1/F2原普通动作）。缺候选则保留原资产，不改正式游戏，也不自动加载至角色。检查：

    godot --headless --path . --script res://tests/unified_art_profiles_contract.gd

详见 [E5证据](e5-evidence.json)。后续原生GPU材质、质量和真实资源开销另验，不用更多微小图像候选替代整体现实感。
