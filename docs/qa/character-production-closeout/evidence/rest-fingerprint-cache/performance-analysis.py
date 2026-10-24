from pathlib import Path
import json,hashlib,pandas as pd
raw=Path('/data/raw/cqb-restcache');out=Path('/data/cqb-closeout2/evidence/rest-fingerprint-cache');rows=[];provenance=[]
for name in ['burst-baseline-a','burst-candidate','burst-baseline-b']:
 f=raw/(name+'.jsonl');records=[json.loads(x) for x in f.read_text(encoding="utf-8").splitlines()];assert len(records)==3
 provenance.append({'file':f.name,'sha256':hashlib.sha256(f.read_bytes()).hexdigest(),'rows':len(records)})
 independent=pd.read_json(f,lines=True)[['count','lethal_call_cpu_us']].explode('lethal_call_cpu_us').groupby('count')['lethal_call_cpu_us'].agg(['sum','count'])
 for r in records:
  assert len(r['lethal_call_cpu_us'])==r['count']
  total=sum(r['lethal_call_cpu_us']);assert int(independent.loc[r['count'],'sum'])==total and int(independent.loc[r['count'],'count'])==r['count']
  rows.append({'run':name,'actors':r['count'],'lethal_cpu_us':total,'lethal_cpu_ms':total/1000,'max_active_observed':r['max_active_observed']})
get=lambda name,n:next(x['lethal_cpu_ms'] for x in rows if x['run']==name and x['actors']==n)
assert all(get('burst-candidate',n)<min(get('burst-baseline-a',n),get('burst-baseline-b',n)) for n in [8,16,24])
finding='本次串行对照中，精确指纹复用的8/16/24角色批次耗时均低于两侧基线，但同步尖峰仍存在'
e={'provenance':provenance,'profile_disposition':'scope constant expected; nested timing arrays parsed explicitly; no rows excluded','independent_check':'direct Python sums agree with pandas raw explode/groupby sum and counts in every cohort','rows':rows,'finding':finding,'comparisons':[{'grain':'one serial run per 8/16/24 actual-role cohort','population':'same production Enemy/Hostage/Buddy fixture; unchanged same-frame death, 12corpse cap and all66contracts','unit':'cumulative CPU milliseconds over lethal calls','derivation':'sum(lethal_call_cpu_us)/1000','finding':finding,'disposition':'chart','reason':'Retain all three cohort sizes and both bracketing baselines; unordered cohort categories use grouped bars'}],'limitations':['one serial A/candidate/B observation per cohort, not statistical confidence','Linux headless CPU only, not GPU/60FPS acceptance','test world, not all environment or full game perf','no additive phase-counter decomposition; timings include existing weapon bake and configuration']}
(out/'performance-evidence.json').write_text(json.dumps(e,ensure_ascii=False,indent=2));(out/'performance-analysis.py').write_text(Path(__file__).read_text(encoding="utf-8"))
spec={'version':1,'form':'categorical-bars','mode':'grouped','title':'精确指纹复用降低本次批次耗时，尖峰仍在','aside':'串行基线A→候选→基线B；Linux CPU毫秒，非GPU或60FPS认证','labels':['8角色','16角色','24角色'],'axis':{'zero':True},'series':[{'label':label,'valueKind':'durationMs','role':role,'data':[get(name,n) for n in [8,16,24]],'derived':True,'derivationReason':'Same-physics-frame lethal_call_cpu_us summed per cohort, divided by1000'} for name,label,role in [('burst-baseline-a','基线A','base'),('burst-candidate','精确缓存候选','subject'),('burst-baseline-b','基线B','aux')]]}
(out/'performance-chart.json').write_text(json.dumps(spec,ensure_ascii=False,indent=2));print(json.dumps({'rows':rows,'validated':True},ensure_ascii=False))
