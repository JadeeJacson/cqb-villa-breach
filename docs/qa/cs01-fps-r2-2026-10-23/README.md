# CS01 FPS revision 2 QA

后照门真实删除，CS01 专属 hip +8cm / ADS +7cm 前移，手臂整体跟随。模型保持米制尺度，FOV 与共享骨骼不变。97/0 专项；已有共享回归日志见本目录。

人工逐张检查 hip、ADS、charge：构图收小 / 后照门无残留 / 拉机柄手部仍可达。Linux llvmpipe 只作可视验证，不证明 GPU 性能；完整关卡尚未验收。

并行范围：#58 修改 AK 视图、共享导演及姿态管线；本轮增量不触碰上述文件。当前 #70 仍为 stacked Draft，不合 main。
