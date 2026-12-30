#!/usr/bin/env python3
"""Reproducibility/provenance checks. Requires the pinned procedural-city checkout."""
import argparse, hashlib, importlib.util, json, pathlib, sys
p=argparse.ArgumentParser();p.add_argument('--city-repo',type=pathlib.Path,required=True);a=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[2]
module_path=pathlib.Path(__file__).with_name('generate_context.py')
spec=importlib.util.spec_from_file_location('villa_export',module_path)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
expected=json.loads((root/'data/levels/villa_city_context.json').read_text(encoding="utf-8"))
checks=0
def check(value, message):
    global checks
    checks+=1
    if not value:raise AssertionError(message)
for path, sha in expected['source']['files'].items():
    check(hashlib.sha256((a.city_repo/path).read_bytes()).hexdigest()==sha,'Source drift: '+path)
first=m.generate(a.city_repo);second=m.generate(a.city_repo)
check(first==second,'Generation is nondeterministic')
check(first==expected,'Committed export differs from pinned generator')
check(m.generate(a.city_repo,m.SEED+1)['buildings']!=first['buildings'],'Seed does not affect skyline')
check(len({b['id'] for b in first['buildings']})==len(first['buildings']),'Duplicate building ID')
check(len([b for b in first['buildings'] if b['layer']=='street'])==10,'Street-edge count')
check(len({b['id'].split('_')[1] for b in first['buildings'] if b['id'].startswith('tower_')})==15,'Tower count')
for row in first['buildings']:
    check(row['top']>row['bottom'],'Invalid height')
    check(min(x*x+z*z for x,z in row['ring'])>30*30,'Building intrudes into playable villa')
provenance=json.loads((root/'docs/qa/villa-context/asset-provenance.json').read_text(encoding="utf-8"))
# Keep provenance format intentionally transparent; report all glTF file hashes.
for path in (root/'assets/environment/villa_context').glob('*.gltf'):
    text=path.read_text(encoding="utf-8");data=json.loads(text)
    check(hashlib.sha256(path.read_bytes()).hexdigest()==provenance[path.name]['sha256'],'Reused source asset drift: '+path.name)
    check('data:' in text,'Expected self-contained source glTF')
    check(bool(data.get('meshes')),'Missing source meshes')
    print('[EXPORT ASSET]',path.name,hashlib.sha256(path.read_bytes()).hexdigest())
print('[EXPORT COMPLETE] checks=%d failures=0 building_parts=%d'%(checks,len(first['buildings'])))
