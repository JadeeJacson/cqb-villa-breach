extends SceneTree
const Display:=preload("res://scripts/props/radio_alarm_display.gd")
func _initialize()->void:
    var items:Array[Node]=[]
    for i in 24:
        var ctl:=Display.new()
        ctl.display=MeshInstance3D.new()
        ctl.add_child(ctl.display)
        items.append(ctl)
    var times:Array[int]=[]
    for iteration in range(23):
        var begin:=Time.get_ticks_usec()
        for m in 6:
            for ctl in items:ctl.apply_minute(iteration*6+m)
        if iteration>=2:times.append(Time.get_ticks_usec()-begin)
    times.sort()
    print("MEDIAN_BATCH_USEC ",times[times.size()/2]," samples=",times.size())
    for ctl in items:ctl.free()
    quit()
