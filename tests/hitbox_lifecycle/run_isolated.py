#!/usr/bin/env python3
"""Real Godot Area3D/ray test of the FULL production Hitboxes script.

Uses a synthetic HumanoidRig/pose, no game dependencies. Does not test meshes,
production rig animation, damage, enemy capsules, maps or full game integration.
--source old/hitboxes.gd retains the red-before counterexample.
"""
import argparse,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
RIG='''class_name HumanoidRig
extends Node3D
# Fixture only: no production rig/animations tested.
func joint(bone: String) -> Node3D:
    return get_node_or_null(NodePath(bone)) as Node3D
func point_of(bone: String) -> Vector3:
    return joint(bone).global_position
'''
def assess(code, text):
    errors=len(re.findall(r'SCRIPT ERROR|Parse Error|Compile Error|(?m:^ERROR:)',text))
    matches=re.findall(r'HITBOX-LIFECYCLE checks=(\d+) failed=(\d+)',text)
    checks,failed=map(int,matches[-1]) if matches else (0,0)
    return dict(exit_code=code,engine_errors=errors,checks=checks,failed=failed,
                passed=code==0 and errors==0 and checks==75 and failed==0 and len(matches)==1)
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot',required=True);p.add_argument('--source',type=Path,default=ROOT/'scripts/ai/hitboxes.gd');p.add_argument('--output',required=True,type=Path)
    a=p.parse_args();out=a.output.resolve()
    if out.is_relative_to(ROOT):p.error('Logs/user data must be outside project')
    if out.exists() and any(out.iterdir()):p.error('Use a fresh output directory')
    out.mkdir(parents=True,exist_ok=True)
    env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(out/'user'))
    source=a.source.read_bytes();report=dict(scope='native_physics_isolated_synthetic_rig',source_sha256=hashlib.sha256(source).hexdigest(),passed=False)
    with tempfile.TemporaryDirectory(prefix='cqb-hitbox-') as tmp:
        root=Path(tmp);(root/'scripts/ai').mkdir(parents=True);(root/'tests').mkdir()
        (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB Hitbox Isolation"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        (root/'scripts/ai/hitboxes.gd').write_bytes(source);(root/'scripts/humanoid_rig.gd').write_text(RIG)
        shutil.copyfile(ROOT/'tests/hitbox_lifecycle/verify.gd',root/'tests/verify.gd')
        for step,args in [('import',['--editor','--import','--quit']),('physics',['--script','res://tests/verify.gd'])]:
            try:
                result=subprocess.run([a.godot,'--headless','--path',str(root)]+args,capture_output=True,text=True, encoding="utf-8",timeout=45,env=env)
                code=result.returncode;text=result.stdout+result.stderr
            except subprocess.TimeoutExpired:
                code=124;text='TIMEOUT\n'
            (out/(step+'.log')).write_text(text)
            if step=='import':
                report['import_exit_code']=code
                if code or re.search(r'SCRIPT ERROR|Parse Error|Compile Error|(?m:^ERROR:)',text):
                    report['error']='fixture import failed';break
            else:report.update(assess(code,text))
    (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report));return int(not report['passed'])
if __name__=='__main__':raise SystemExit(main())