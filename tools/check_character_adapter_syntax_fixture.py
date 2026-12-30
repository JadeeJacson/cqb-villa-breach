from pathlib import Path
import re,shutil,subprocess,json,argparse
p=argparse.ArgumentParser(description='Syntax fixture with STAND-IN dependencies; NOT production compile')
p.add_argument('--source',required=True);p.add_argument('--output',required=True);p.add_argument('--godot',required=True);args=p.parse_args()
root=Path(args.source);work=Path(args.output);work.mkdir(parents=True,exist_ok=True)
(work/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Adapter parser fixture (dependencies are stand-ins)"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
real=['scripts/characters/locomotion/gameplay_rig.gd','scripts/characters/locomotion/character_perf.gd','scripts/characters/locomotion/character_update_budget.gd','scripts/characters/locomotion/character_ground_cache.gd','scripts/characters/hold/pose_solver.gd','scripts/characters/actions/death_handoff.gd']
for name in real:
 p=work/name;p.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(root/name,p)
p=work/'tests/character_runtime_perf/production_checks.gd';p.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(root/'tests/character_runtime_perf/production_checks.gd',p)
s=(root/real[0]).read_text(encoding="utf-8")
universal='''extends Node3D
const MOTIONS={}
const RELEASE_TIME:=.45
static func yaw_of(_v:Basis) -> float:return 0.0
static func resolve_direction(_a:Vector2,_b:bool,_c:bool) -> String:return "idle"
static func lower_right_elbow(_sk:Skeleton3D) -> void:pass
static func lean_from_waist(_sk:Skeleton3D,_r:float) -> void:pass
static func natural_stand(_sk:Skeleton3D,_w:float) -> void:pass
static func weapon_carry(_sk:Skeleton3D,_s:Transform3D,_r:float,_v:float,_p:float,_e:float,_b:Vector3) -> void:pass
static func orient_head(_sk:Skeleton3D,_d:Vector3) -> void:pass
static func aim_head_toward_weapon(_sk:Skeleton3D,_w:float) -> void:pass
static func toss_released_weapon(_a:RigidBody3D,_b:Basis,_c:RandomNumberGenerator) -> void:pass
'''
for name in re.findall(r'preload\("res://([^"\n]+)"\)',s):
 if name in real:continue
 p=work/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(universal)
base='''class_name HumanoidRig
extends Node3D
var joints:Dictionary={}
var recoil:=0.0
var flinch:=0.0
var flinch_roll:=0.0
var aim_pitch:=0.0
var aim_yaw:=0.0
var aim_weight:=0.0
var crouch:=0.0
var lean:=0.0
var tremble:=0.0
var step_serial:=0
func build(_m:Dictionary) -> void:pass
func joint(name:String) -> Node3D:return joints.get(name)
func pose_name() -> String:return "relaxed"
'''
(work/'humanoid_rig.gd').write_text(base)
for name in ['Buddy','Hostage','Enemy']:(work/(name.lower()+'.gd')).write_text('class_name '+name+'\nextends CharacterBody3D\n'+('enum State { PATROL, COMBAT }\nvar state:=State.PATROL\n' if name=='Enemy' else ''))
(work/'effects.gd').write_text('class_name Effects\nextends RefCounted\nconst PROP_LIFE:=9.0\nstatic func death_blood(_p:Vector3) -> void:pass\nstatic func drop_prop(_s:Node3D) -> RigidBody3D:return null\n')
(work/'check.gd').write_text('extends SceneTree\nconst Rig=preload("res://scripts/characters/locomotion/gameplay_rig.gd")\nconst ProductionChecks=preload("res://tests/character_runtime_perf/production_checks.gd")\nfunc _initialize() -> void:\n    print("ADAPTER_PARSER_FIXTURE_DONE stand_in_dependencies=true full_game_compile=false")\n    quit()\n')
exe=args.godot
failed=False
for stage,args in [('import',['--editor','--import','--quit']),('check',['--script','res://check.gd'])]:
 r=subprocess.run([exe,'--headless','--path',str(work)]+args,capture_output=True,text=True, encoding="utf-8",timeout=90)
 log=r.stdout+r.stderr;(work/(stage+'.log')).write_text(log)
 print(stage,'rc',r.returncode,'errors',len(re.findall(r'SCRIPT ERROR|Parse Error|Compile Error|ERROR:',log)))
 print('\n'.join(log.splitlines()[-12:]))

 if r.returncode!=0 or re.search(r"SCRIPT ERROR|Parse Error|Compile Error|ERROR:",log):failed=True
raise SystemExit(1 if failed else 0)
