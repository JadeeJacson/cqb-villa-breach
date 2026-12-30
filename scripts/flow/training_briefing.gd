extends RefCounted
## Read-only preparation text. No scene construction, score or selection writes.
const Missions=preload("res://scripts/world/missions.gd")
const Scenarios=preload("res://scripts/world/scenarios.gd")
const Villa=preload("res://scripts/world/villa_mission_brief.gd")
static func describe(mission: int, requested_op: int, difficulty: String, variant: String, interact: String) -> Dictionary:
    var row := Scenarios.lookup(mission,requested_op)
    if Missions.uses_furnished_villa(mission):row=Villa.describe(row)
    var lines: Array[String]=[
        "当前行动：%s · %s · %s" % [row.name,difficulty,variant],
        "目标："+String(row.brief_head),
        "完成条件："+String(row.rule)]
    if int(row.op)!=requested_op:
        lines.append("该地图未排入所选玩法；正式任务按上面的清剿规则执行，不会把它称作原玩法。")
    match int(row.op):
        1:lines.append("按住 %s 扶起背铐人质；保留背铐，陪同抵达绿色撤离圈，不能只扶起就离开。" % interact)
        2:lines.append("人在指定黄色区域内才累计驻守时间；离圈不会继续读表，增援仍需应对。")
        3:lines.append("按住 %s 拆除装置就算完成；物证选收，不挡收工。正式局里拆弹时会有嫌犯守着。" % interact)
        _:lines.append("先识别嫌犯与人质；举手者可上铐，人质死亡会失败。")
    lines.append("训练不计生涯；本页只是行动准备，不是该玩法通关教学。装备与当前选择保持不变。")
    return {"body":"\n".join(lines),"row":row,"effective_op":int(row.op),"requested_op":requested_op}
