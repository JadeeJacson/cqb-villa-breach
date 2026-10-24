from pathlib import Path
import json,hashlib,pandas as pd
raw=Path('/data/raw/cqb-death-phases/refined.jsonl')
rows=[json.loads(s) for s in raw.read_text(encoding="utf-8").splitlines() if s.strip()]
assert len(rows)==3 and sorted(r['count'] for r in rows)==[8,16,24]
cohorts=[]
for r in rows:
 vals=r['lethal_call_cpu_us'];assert len(vals)==r['count'] and all(v>=0 for v in vals)
 cohorts.append({'count':r['count'],'lethal_total_us':sum(vals),'stages':r['death_stage_cpu']})
# Independent path: pandas explode/groupby from raw file, not derived values.
df=pd.read_json(raw,lines=True);checks=df[['count','lethal_call_cpu_us']].explode('lethal_call_cpu_us').groupby('count')['lethal_call_cpu_us'].agg(['sum','count'])
for c in cohorts: assert int(checks.loc[c['count'],'sum'])==c['lethal_total_us'] and int(checks.loc[c['count'],'count'])==c['count']
r=next(c for c in cohorts if c['count']==24)
e={'provenance':{'raw_sha256':hashlib.sha256(raw.read_bytes()).hexdigest(),'grain':'one controlled diagnostic cohort per row; nested phase CPU counters overlap','rows':len(rows),'scope':'isolated Linux headless production-actor diagnostic copy, not GPU/device/FPS acceptance','profile_disposition':'scope constant expected; nested counters/arrays parsed explicitly rather than numeric-text inferred; no rows excluded'},'cohorts':cohorts,'independent_check':'Python direct sums match pandas explode/groupby raw-data sums/counts for every cohort','delivery':{'disposition':'prose','reason':'Engineering checkpoint records three selected timings, not a performance comparison or trend; nested counters are not additive','cohort':24,'lethal_total_ms':r['lethal_total_us']/1000,'rest_fingerprint_ms':r['stages']['death.configure.rest_fingerprint']['total_us']/1000,'weapon_bake_ms':r['stages']['death.weapon.bake']['total_us']/1000}}
out=Path('/data/cqb-closeout2/evidence/death-phase-profile');(out/'analysis.json').write_text(json.dumps(e,ensure_ascii=False,indent=2));(out/'analysis.py').write_text(Path(__file__).read_text(encoding="utf-8"));(out/'refined.jsonl').write_bytes(raw.read_bytes())
v=e['delivery'];report=f'''# 死亡激活阶段诊断（不是优化交付）

在隔离诊断副本中，对真实Enemy/Hostage/Buddy同步死亡插入局部CPU计时，原有限性、预算和清理合同仍66/0。生产源没有加入这些计时或改变死亡时序。

24角色同批致死调用累计CPU为 **{v['lethal_total_ms']:.3f} ms**；其中静止骨架指纹格式化计时 **{v['rest_fingerprint_ms']:.3f} ms**，武器CPU蒙皮 **{v['weapon_bake_ms']:.3f} ms**。这些是一次受控运行的CPU测量，不是GPU帧时、稳定FPS、优化前后收益或设备认证。

phase counter有父子嵌套，不能把所有阶段相加；weapon bake仅计实际持枪者。原始8/16/24各批、样本数、完整阶段计数见evidence/death-phase-profile/refined.jsonl与analysis.json。Python逐项求和与直接读取原文件的pandas explode/groupby独立复核一致。数据剖析的scope常量符合单一诊断运行；嵌套字段显式解析，不因类型提示删行。

下一候选是指纹的等价缓存/预计算，但必须先证明骨骼rest、骨列表变化的即时失效与负向夹具，保持原字符串及存档/配置合同；尚未实施，不能宣称尖峰已解决。跨尸体排除对和蒙皮也仅定位到成本，未改变碰撞或冻结策略。原始日志、补丁、exit码和失败的设置尝试独立保留。
'''
Path('/data/cqb-closeout2/DEATH-ACTIVATION-PHASES.md').write_text(report)
print(json.dumps(v,ensure_ascii=False))
