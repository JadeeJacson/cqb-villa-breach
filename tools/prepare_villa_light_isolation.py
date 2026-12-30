#!/usr/bin/env python3
"""Build a small, genuine-asset Godot diagnostic project, not gameplay stubs."""
from pathlib import Path
import argparse,shutil,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
FILES=['tests/light_isolation/upper_wall.gd','tests/light_isolation/upper_wall.tscn','tests/light_isolation/verify_policy.gd','scripts/world/villa_light_policy.gd','data/levels/villa_living_wing.json','data/levels/villa_service_runtime.json','assets/environment/villa_living/shell.gltf','assets/environment/villa_living/material_plaster.gltf']
def main():
 p=argparse.ArgumentParser();p.add_argument('--output',type=Path,required=True);a=p.parse_args();dst=a.output.resolve()
 if dst==ROOT or ROOT.is_relative_to(dst) or dst.is_relative_to(ROOT):raise ValueError('Use a separate directory outside the repository')
 missing=[f for f in FILES if not (ROOT/f).is_file()]
 if missing:raise FileNotFoundError(str(missing))
 dst.mkdir(parents=True,exist_ok=True);report={}
 for f in FILES:
  target=dst/f;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(ROOT/f,target);report[f]=hashlib.sha256(target.read_bytes()).hexdigest()
 shutil.copyfile(ROOT/'tests/light_isolation/project.godot',dst/'project.godot')
 (dst/'diagnostic-inputs.json').write_text(json.dumps(report,indent=2)+'\n')
 print('Prepared real-asset isolated Godot diagnostic project:',dst)
if __name__=='__main__':main()
