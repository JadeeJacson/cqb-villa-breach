extends RefCounted
## Shared authored objective text/rules, independent of geometry or live actors.
## Production director and optional training briefing consume the same data.
const O=preload("res://scripts/world/objectives.gd")
static func describe(row: Dictionary) -> Dictionary:
    var out:=row.duplicate(true)
    out.span_note="整栋别墅 · B1 / 1F / 2F"
    if int(out.op)==O.SWEEP:
        out["villa_extraction"]=true
        out.brief_head="制服整栋嫌犯、扶起人质，返回前院绿色撤离圈"
        out.rule="制服全部嫌犯 + 扶起人质 + 前院撤离"
        out.story=["书房桌、二层主卧柜面、地下休息室桌面各有一份物证，选收（进结算与解锁）。", "B1、1F、2F 均有嫌犯；搭档协助，不会自动清楼。"]
    elif int(out.op)==O.RESCUE:
        out.brief_head="扶起二层浴室与地下档案室的人质（保留背铐），护送到前院绿色撤离圈"
        out.story=["解救后跟紧他们；8m外会停下等你。"]
    elif int(out.op)==O.HOLD:
        out.brief_head="守住一层客厅黄色区域，增援从外围进入"
    elif int(out.op)==O.RAID:
        out.brief_head="引信结束前拆除二层起居室装置；物证选收"
        out.story=["物证位于书房、主卧和地下休息室（选收）；装置在二层起居室。"]
    return out
