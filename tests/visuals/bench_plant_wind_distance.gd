extends Node3D
## Isolated CPU callbacks on five real decorative plant types. No real-time
## renderer, frame timing, physics, map or gameplay.
const Plant:=preload("res://scripts/props/prop_plant.gd")
func _ready()->void:run.call_deferred()
func run()->void:
    var cam:=Camera3D.new();add_child(cam);cam.current=true
    var factories:=[Plant.plant_monstera,Plant.plant_snake,Plant.plant_broadleaf,Plant.plant_hanging,Plant.plant_dead]
    var items:Array[Node]=[]
    var leaves:=0
    for factory:Callable in factories:
        var plant:Node3D=factory.call({"amp":.05});add_child(plant)
        var fx:=Plant.plant_fx(plant);fx.set_process(false);fx._seed=222
        items.append(fx);leaves+=fx.pivots.size()
    var near_times:Array[int]=[];var far_times:Array[int]=[]
    for i in 7:
        for distance:float in ([3.0,20.0] if i%2==0 else [20.0,3.0]):
            cam.global_position=Vector3(0,0,distance)
            for fx in items:fx._process(.5)  # settle once before timing, including far restore
            var started:=Time.get_ticks_usec()
            for step in 500:
                for fx in items:fx._process(1.0/60.0)
            var cost:=Time.get_ticks_usec()-started
            if distance<10:near_times.append(cost)
            else:far_times.append(cost)
    near_times.sort();far_times.sort()
    print("[PLANT-WIND-CPU] plants=5 leaves=",leaves," calls_per_trial=2500",
        " near_usec=",near_times," far_usec=",far_times,
        " near_median=",near_times[3]," far_median=",far_times[3])
    AudioManager.request_quit(0)
