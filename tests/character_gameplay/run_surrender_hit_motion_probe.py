#!/usr/bin/env python3
"""Native minimal reproduction of Enemy's stationary hit-stun path.

Extracts exact _update_state and _hold bodies from the provided Enemy source.
The fixture supplies enum/state/nav and no-op state ticks, and _move delegates
only the real inactive-navigation _hold branch. No real rig, shooting, scoring
or full Enemy fixture is claimed by this narrowed dispatcher/physics probe.
"""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile
import json

TEST = r'''
extends Node3D
var checks:=0
var failed:=0
const Fixture=preload("res://enemy_motion_fixture.gd")
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;push_error("FAIL "+label)
func make_actor(mode:int,mask:int,y:float)->CharacterBody3D:
    var body:=Fixture.new();add_child(body)
    body.state=mode;body.collision_mask=mask;body.position=Vector3(0,y,0)
    body._nav=NavigationAgent3D.new();body.add_child(body._nav)
    var shape:=CollisionShape3D.new();var cap:=CapsuleShape3D.new()
    cap.height=1.7;cap.radius=.3;shape.shape=cap;shape.position.y=.85;body.add_child(shape)
    body.set_physics_process(false)
    return body
func _ready()->void:call_deferred("run")
func run()->void:
    var ground:=StaticBody3D.new();ground.collision_layer=1
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20)
    shape.shape=box;shape.position.y=-.1;ground.add_child(shape);add_child(ground)
    await get_tree().physics_frame
    for height:float in [0.0,3.6]:
        var captive=make_actor(Fixture.State.SURRENDER,0,height)
        for shot in 8:
            captive._stun_timer=.22
            captive._nav.velocity=Vector3(1,0,-1)
            for frame in 16:
                captive._stun_timer=maxf(0.0,captive._stun_timer-1.0/60.0)
                captive._update_state(1.0/60.0)
                await get_tree().physics_frame
            print("[SURRENDER-HIT-SAMPLE] floor=%.3f shot=%d y=%.6f vy=%.6f"%[height,shot+1,captive.position.y,captive.velocity.y])
            check(absf(captive.position.y-height)<.00001,"repeated surrendered hit keeps height %s shot %s"%[height,shot])
            check(captive.velocity.is_zero_approx(),"surrendered stun clears accumulated fall velocity")
            check(captive._nav.velocity.is_zero_approx(),"surrendered stun clears navigation wish")
            check(captive.state==Fixture.State.SURRENDER and captive.collision_mask==0,"protection state and nonblocking mask preserved")
        captive.velocity=Vector3(.5,-4,.2);captive._stun_timer=.22
        var before:Vector3=captive.position
        captive._update_state(1.0/60.0)
        check(captive.position.is_equal_approx(before) and captive.velocity.is_zero_approx(),"stale velocity cleared without root displacement")
        captive.queue_free()
    var active=make_actor(Fixture.State.COMBAT,1,2.0)
    active._stun_timer=.22
    active._update_state(1.0/60.0)
    check(active.position.y<2.0 and active.velocity.y<0.0,"active stunned body still integrates gravity")
    active.state=Fixture.State.SURRENDER;active._stun_timer=.22;active.collision_mask=0
    var entry:Vector3=active.position
    active._update_state(1.0/60.0)
    check(active.position.is_equal_approx(entry) and active.velocity.is_zero_approx(),"combat-to-surrender cancels residual fall")
    var idle=make_actor(Fixture.State.SURRENDER,0,0.0)
    idle._stun_timer=0.0;idle._update_state(1.0/60.0)
    check(idle.surrender_ticks==1,"normal surrender state tick still runs without hit stun")
    print("[SURRENDER-HIT-MOTION] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
'''

def extract(source,name):
    match=re.search(r"(?m)^func "+re.escape(name)+r"\(",source)
    if not match:raise ValueError("Missing function "+name)
    tail=source[match.start():]
    end=re.search(r"(?m)^(?:func |static func |var |const |class_name |enum )",tail[1:])
    return (tail[:end.start()+1] if end else tail).rstrip()+"\n"

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',required=True)
    parser.add_argument('--source',type=Path,default=Path(__file__).resolve().parents[2]/'scripts/ai/enemy.gd')
    parser.add_argument('--out',required=True,type=Path)
    args=parser.parse_args()
    version=subprocess.check_output([args.godot,'--version'],text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable'):parser.error('Expected Godot 4.7.2 stable')
    args.out.mkdir(parents=True,exist_ok=True)
    project=args.out/'fixture';project.mkdir(exist_ok=True)
    source=args.source.read_text(encoding="utf-8")
    fixture='extends CharacterBody3D\n'
    fixture+='enum State { PATROL, SUSPICIOUS, ALERT, COMBAT, SEARCH, SURRENDER, ARRESTED, DEAD, HESITATE }\n'
    fixture+='const GRAVITY:=18.0\nvar state:=State.SURRENDER\nvar _stun_timer:=0.0\nvar _nav:NavigationAgent3D\nvar surrender_ticks:=0\n'
    fixture+=extract(source,'_update_state')+'\n'+extract(source,'_hold')
    fixture+='\nfunc _move(_speed:float,delta:float)->void:_hold(delta)\n'
    for name in ['patrol','suspicious','alert','combat','search','hesitate']:
        fixture+=f'func _tick_{name}(_delta:float)->void:pass\n'
    fixture+='func _tick_surrender(_delta:float)->void:surrender_ticks+=1\n'
    (project/'enemy_motion_fixture.gd').write_text(fixture)
    (project/'probe.gd').write_text(TEST)
    (project/'probe.tscn').write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://probe.gd" id="1"]\n[node name="Probe" type="Node3D"]\nscript = ExtResource("1")\n')
    (project/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Surrender motion minimal reproduction"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    log=args.out/'probe.log'
    with log.open('wb') as stream:
        try:code=subprocess.run([args.godot,'--headless','--fixed-fps','60','--path',str(project.resolve()),'res://probe.tscn'],stdout=stream,stderr=subprocess.STDOUT,timeout=30).returncode
        except subprocess.TimeoutExpired:code=124
    text=log.read_text(errors='replace')
    markers=re.findall(r'\[SURRENDER-HIT-MOTION\] checks=(\d+) failed=(\d+)',text)
    good=code==0 and len(markers)==1 and markers[0]==('69','0') and not re.search(r'SCRIPT ERROR|Parse Error|Compile Error|(?:^|\n)ERROR:',text)
    result={'engine':version,'source':str(args.source),'exit_code':code,'markers':markers,'passed':good,'scope':'exact Enemy dispatch/hold bodies, narrowed inactive-nav native physics harness'}
    (args.out/'summary.json').write_text(json.dumps(result,indent=2));print(json.dumps(result))
    return 0 if good else 1
if __name__=='__main__':raise SystemExit(main())
