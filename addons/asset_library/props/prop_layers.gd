class_name PropLayers
extends RefCounted
## 碰撞层约定（与 CQB 一致）。场景 / 游戏层可以改这里的常量，组件不写死数字。
const STATIC := 1      # 静态结构 / 家具 / 可推物件（可推物件也在 1，玩家无需额外配置就会被挡住）
const PLAYER := 2
const DOOR := 4
const ACTOR := 8       # 敌人 / 人质
const PICKUP := 16     # 可拾取物 / 投掷物 / 物证

const PUSH_MASK := STATIC | DOOR  # 可推物件只和结构、门板碰撞；对玩家的反应走 PropInteract.push_from_slide
