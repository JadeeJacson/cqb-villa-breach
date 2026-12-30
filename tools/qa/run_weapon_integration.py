"""Full-checkout verification: preserves exit codes, complete logs and strict markers."""
import argparse, hashlib, json, os, pathlib, re, subprocess
p=argparse.ArgumentParser();p.add_argument('--output',type=pathlib.Path,required=True);a=p.parse_args();a.output.mkdir(parents=True,exist_ok=True)
root=pathlib.Path.cwd();g=os.environ['GODOT'];b=os.environ['BLENDER'];rows=[]
report={'source_sha':subprocess.check_output(['git','rev-parse','HEAD'],text=True, encoding="utf-8").strip(),'run_id':os.getenv('GITHUB_RUN_ID'),'scope':'Full repository checkout; Linux headless correctness, NOT target GPU or Windows performance','suites':rows,'passed':False}
def record(): (a.output/'summary.json').write_text(json.dumps(report,indent=2))
def run(name,cmd,limit=180,pattern=None,minimum=0,engine=True):
    log=a.output/(name+'.log');code=124
    with log.open('wb') as out:
        try: code=subprocess.run(cmd,stdout=out,stderr=subprocess.STDOUT,timeout=limit,env={**os.environ,'XDG_DATA_HOME':str(a.output/'user'),'GODOT_SILENCE_ROOT_WARNING':'1'}).returncode
        except subprocess.TimeoutExpired: pass
    raw=log.read_bytes();text=re.sub(r'\x1b\[[0-9;]*m','',raw.decode(errors='replace'))
    problems=[]
    if code:problems.append('exit='+str(code))
    if engine and re.search(r'SCRIPT ERROR|Parse Error|Compile Error|(?:^|\n)ERROR:',text):problems.append('engine_error')
    if pattern:
        if pattern.startswith('json:'):
            prefix=pattern[5:]
            hits=[line[len(prefix):] for line in text.splitlines() if line.startswith(prefix) and line[len(prefix):].startswith('{')]
            if len(hits)!=1:problems.append('completion_marker')
            else:
                try:
                    result=json.loads(hits[0])
                    if type(result['checks']) is not int or result['checks']<minimum or result['failures']!=[]:problems.append('assertion_count_or_failure')
                except (ValueError,KeyError,TypeError):problems.append('invalid_json_report')
        else:
            hits=re.findall(pattern,text)
            if len(hits)!=1:problems.append('completion_marker')
            elif int(hits[0][0])<minimum or int(hits[0][1])!=0:problems.append('assertion_count_or_failure')
    rows.append({'suite':name,'passed':not problems,'problems':problems,'exit_code':code,'log':log.name,'sha256':hashlib.sha256(raw).hexdigest()});record()
    return not problems
is_cs=(root/'scripts/fps/cs01/fps_cs01_view.gd').exists()
run('engine-version',[g,'--version'],engine=False)
if is_cs:
    if not run('cs01-build',[b,'-b','-t','4','--factory-startup','--python','art_sources/weapons/realism_v1/tools/build_cs01.py'],300,engine=False):raise SystemExit(1)
else:
    if not run('br01-build',[b,'-b','-t','4','--factory-startup','--python','art_sources/weapons/realism_v1/tools/build_br01.py'],300,engine=False):raise SystemExit(1)
if not run('cold-import',[g,'--headless','--editor','--import','--quit'],600):raise SystemExit(1)
if is_cs:
    run('cs01-asset',[g,'--headless','--script','res://tests/test_cs01_asset.gd'],120,'json:CS01_GODOT_CHECKS ',68)
    run('cs01-fps',[g,'--headless','res://tests/cs01/verify_cs01_fps.tscn'],120,r'\[CS01-FPS\] checks=(\d+) failed=(\d+)',97)
    run('cs01-stock',[g,'--headless','--script','res://tests/cs01/verify_cs01_stock.gd'],120,r'\[CS01-STOCK\] checks=(\d+) failed=(\d+)',72)
else:
    run('br01-asset',[g,'--headless','--script','res://tests/verify_br01_candidate.gd'],120,'json:',43)
# Existing runner enforces its own thresholds, failure lines, timeouts and engine errors.
run('production-regression',['python3','tests/run_regression.py','--godot',g,'--no-import','--suites','compile','foundation','fps_state','fps_pose','fps_director','fps_hand_action','fps_fx','fps_hurt','fps_gdq','m870_action_machine','--output',str(a.output/'regression')],1200,engine=False)
report['passed']=all(x['passed'] for x in rows);record();raise SystemExit(0 if report['passed'] else 1)
