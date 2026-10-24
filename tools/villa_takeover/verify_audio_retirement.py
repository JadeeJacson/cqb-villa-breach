from pathlib import Path
import tempfile,os,subprocess,time,json,hashlib
root=Path(os.environ.get('VILLA_REPO',Path(__file__).resolve().parents[2]));base=Path(os.environ.get('VILLA_QA_OUT','/data/cqb-leak-fix'));base.mkdir(parents=True,exist_ok=True);out=Path(tempfile.mkdtemp(prefix='verified-',dir=base));g=os.environ.get('GODOT','godot')
source={p:hashlib.sha256((root/p).read_bytes()).hexdigest() for p in ['scripts/core/audio_manager.gd','scripts/main.gd','tests/villa_exterior/verify_exterior_furniture.gd','tests/villa_upper/verify_upper_furniture.gd']};(out/'source-sha256.json').write_text(json.dumps(source,indent=2));print('UNIQUE_OUTPUT',out,flush=True)
cases=[('cleanup','tests/audio_lifecycle/verify_audio_cleanup.tscn','[AUDIO-CLEANUP] checks=18 failed=0',0,{})]
cases += [(f'quick-{i:02d}','tests/audio_lifecycle/probe_quick_exit.tscn','cycles=12 drained=true pending=0',0,{}) for i in range(1,11)]
cases += [(f'quit-{m}','tests/audio_lifecycle/verify_quit_paths.tscn',f'mode={m} drained=true pending=0',7 if m=='exit-code' else 0,{'AUDIO_QUIT_MODE':m}) for m in ['menu','window','paused','exit-code']]
cases += [('actual-main-menu','tests/audio_lifecycle/verify_main_menu_quit.tscn','[MAIN-MENU-QUIT] initialized=true drained=true pending=0',0,{})]
cases += [('exterior','tests/villa_exterior/verify_exterior_furniture.tscn','[EXTERIOR-FURNITURE] walks=92 checks=508 failed=0',0,{}),('upper','tests/villa_upper/verify_upper_furniture.tscn','[UPPER-FURNITURE] walks=28 checks=256 failed=0',0,{})]
records=[]
for name,scene,marker,code,extra in cases:
 env=os.environ.copy();env.update(extra);start=time.monotonic();log=out/(name+'.log')
 with log.open('x') as f:
  p=subprocess.run([g,'--headless','--verbose','--path',str(root),'res://'+scene],stdout=f,stderr=subprocess.STDOUT,env=env,timeout=900)
 text=log.read_text(encoding="utf-8");bad=[s for s in text.splitlines() if any(x in s for x in ['ERROR:','SCRIPT ERROR','[FAIL]','leaked at exit','Leaked instance:','timed out'])]
 unchanged=all(hashlib.sha256((root/p).read_bytes()).hexdigest()==h for p,h in source.items());ok=p.returncode==code and marker in text and not bad and unchanged
 rec=dict(name=name,exit=p.returncode,expected_exit=code,marker_found=marker in text,seconds=round(time.monotonic()-start,2),source_unchanged=unchanged,bad_lines=bad,passed=ok);records.append(rec);(out/'results.json').write_text(json.dumps(records,indent=2));print(json.dumps(rec),flush=True)
print('DONE',out,'passed',sum(x['passed'] for x in records),'total',len(records),flush=True)

raise SystemExit(0 if all(x["passed"] for x in records) and len(records)==18 else 1)
