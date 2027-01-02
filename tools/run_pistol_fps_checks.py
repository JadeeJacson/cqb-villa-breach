"""Run only affected FPS suites. Logs must live outside the checkout.
Godot errors fail even if a script subsequently prints a zero-failure summary.
No fake engine results; the fixture's inventory/ballistics boundary is documented.
"""
import argparse, pathlib, re, subprocess, json
p=argparse.ArgumentParser()
p.add_argument('--godot',required=True)
p.add_argument('--output',required=True)
a=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[1]
out=pathlib.Path(a.output).resolve()
if out==root or root in out.parents:
    p.error('--output must be outside the repository')
out.mkdir(parents=True,exist_ok=True)
suites=[('pose',['res://tests/verify_fps_pose.tscn'],r'\[FPS-POSE\] checks=(\d+) failed=(\d+)'),
('director',['res://tests/verify_fps_director.tscn'],r'\[FPS-DIRECTOR\] checks=(\d+) failed=(\d+)'),
('pistol',['-s','res://tests/verify_fps_pistol.gd'],r'\[PISTOL\] checks=(\d+) failed=(\d+)'),
('g17',['-s','res://tests/verify_fps_g17.gd'],r'\[G17\] checks=(\d+) failed=(\d+)'),
('framing',['-s','res://tests/verify_fps_framing.gd'],r'\[FPS-FRAMING\] checks=(\d+) failed=(\d+)'),
('arms',['-s','res://tests/verify_fps_arms.gd'],r'\[FPS-ARMS\] checks=(\d+) failed=(\d+)'),
('refiner',['res://tests/verify_fps_refiner.tscn'],r'\[FPS-REFINER\] checks=(\d+) failed=(\d+)'),
('reload-base',['-s','res://tests/verify_fps_reload.gd'],r'FPS_RELOAD_DONE (\{[^\n]+\})'),
('reload-v4',['-s','res://tests/verify_fps_reload_v4.gd'],r'FPS_RELOAD_DONE (\{[^\n]+\})')]
results=[]
for name,args,pattern in suites:
    try:
        r=subprocess.run([a.godot,'--headless','--path',str(root),*args],capture_output=True,text=True, encoding="utf-8",timeout=180)
        text=(r.stdout+r.stderr).replace("\r\n","\n")
        (out/(name+'.log')).write_text(text, encoding="utf-8")
        m=re.search(pattern,text)
        summary=(json.loads(m[1]) if name.startswith('reload') else {'checks':int(m[1]),'failed':int(m[2])}) if m else {}
        errors=bool(re.search(r'(SCRIPT ERROR:|^ERROR:)',text,re.M))
        ok=r.returncode==0 and bool(summary) and summary['failed']==0 and not errors
        results.append({'suite':name,'ok':ok,'exit_code':r.returncode,'summary':summary,'engine_errors':errors})
    except subprocess.TimeoutExpired:
        results.append({'suite':name,'ok':False,'reason':'timeout'})
(out/'summary.json').write_text(json.dumps(results,indent=2)+'\n', encoding="utf-8")
for r in results:print(json.dumps(r))
raise SystemExit(0 if all(r['ok'] for r in results) else 1)
