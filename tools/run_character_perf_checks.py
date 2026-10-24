#!/usr/bin/env python3
"""Native component tests in an isolated project; never claims full-game import."""
import argparse, pathlib, shutil, subprocess, tempfile, re, json, hashlib

def main():
    p=argparse.ArgumentParser();p.add_argument('--godot',required=True);p.add_argument('--output',required=True);p.add_argument('--source',default=str(pathlib.Path(__file__).resolve().parents[1]));p.add_argument('--solver-only',action='store_true');p.add_argument('--benchmark',action='store_true');a=p.parse_args()
    root=pathlib.Path(a.source);out=pathlib.Path(a.output).resolve();out.mkdir(parents=True,exist_ok=True)
    version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable'):raise SystemExit('Requires Godot 4.7.2.stable, got '+version)
    modules=['scripts/characters/hold/pose_solver.gd','tests/fixtures/character_pose_solver_reference.gd']
    if not a.solver_only:modules+=['scripts/characters/locomotion/character_perf.gd','scripts/characters/locomotion/character_update_budget.gd','scripts/characters/locomotion/character_ground_cache.gd','scripts/characters/actions/death_handoff.gd']
    manifest={}
    with tempfile.TemporaryDirectory(prefix='character-perf-',dir=out) as tmp:
        work=pathlib.Path(tmp)
        for name in modules:
            source=root/name;data=source.read_text(encoding="utf-8");manifest[name]=hashlib.sha256(source.read_bytes()).hexdigest()
            if 'pose_solver' in name:
                # Count explicit native full-skeleton barriers, not elapsed headless FPS.
                data=data.replace('extends RefCounted','extends RefCounted\nstatic var _qa_flushes:=0',1)
                data=re.sub(r'(?m)^(\s*)sk\.force_update_all_bone_transforms\(\)',r'\1_qa_flushes+=1\n\1sk.force_update_all_bone_transforms()',data)
            dst=work/name;dst.parent.mkdir(parents=True,exist_ok=True);dst.write_text(data)
        for name in ['tests/character_runtime_perf/solver_checks.gd']+([] if a.solver_only else ['tests/character_runtime_perf/component_checks.gd'])+(['tests/character_runtime_perf/solver_benchmark.gd'] if a.benchmark else []):
            dst=work/name;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(root/name,dst)
            manifest[name]=hashlib.sha256((root/name).read_bytes()).hexdigest()
        (work/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Character native component QA"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        scripts=['solver_checks']+([] if a.solver_only else ['component_checks'])+(['solver_benchmark'] if a.benchmark else [])
        results=[]
        for script in scripts:
            if script=='solver_benchmark':
                # Benchmark pristine source in a fresh engine process. Barrier-counter
                # increments must not bias timing (reference has more barriers).
                for name in modules:
                    if 'pose_solver' in name:shutil.copyfile(root/name,work/name)
            try:
                r=subprocess.run([a.godot,'--headless','--path',str(work),'--script','res://tests/character_runtime_perf/'+script+'.gd'],capture_output=True,text=True, encoding="utf-8",timeout=120)
                text=r.stdout+r.stderr;rc=r.returncode
            except subprocess.TimeoutExpired as e:
                text=str(e);rc=124
            (out/(script+'.log')).write_text(text)
            bad=bool(re.search(r'SCRIPT ERROR|Parse Error|Compile Error|ERROR:',text))
            marker='CHARACTER_'+script.upper()+'_DONE'
            matches=re.findall(r'^'+marker+r' checks=(\d+) failures=(\d+)(?: scope=synthetic_CPU_only)?$',text,re.M)
            minimum={'solver_checks':1337,'component_checks':967,'solver_benchmark':1}[script]
            ok=rc==0 and not bad and len(matches)==1 and int(matches[0][0])>=minimum and int(matches[0][1])==0
            results.append({'test':script,'exit':rc,'passed':ok})
            print(script, 'PASS' if ok else 'FAIL', 'log='+str(out/(script+'.log')))
        (out/'result.json').write_text(json.dumps({'engine':version,'scope':'isolated native components; NOT production import/game/FPS acceptance','inputs_sha256':manifest,'results':results},indent=2))
        return 0 if all(x['passed'] for x in results) else 1
if __name__=='__main__':raise SystemExit(main())
