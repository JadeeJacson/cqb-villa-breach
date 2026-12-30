class_name ActorKit
extends RefCounted
## 角色共用常数与零件（2026-11-03 P4-3 S1 起步）：四类角色（Player / Enemy /
## Buddy / Hostage）没有共同基类，「所有角色都一样」的事实此前靠各文件抄一份
## 维持——本文件是这类事实的单一存放处，各角色以别名引用，不再各自写死。
## 纪律同 ai_common：搬家不改数值。

## 角色重力（单位/秒²，游戏手感值、不是物理 9.8）：原先 5 个文件各写一份 18.0。
const GRAVITY := 18.0
