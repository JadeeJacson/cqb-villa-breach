"""Build a trimmed immutable recipe subset, no foreign autoloads or physics imported.
Supply the two upstream catalog JSON files downloaded at the pinned revision.
"""
import sys,json
from pathlib import Path
root=Path(__file__).resolve().parents[2]
a=json.load(open(sys.argv[1]));b=json.load(open(sys.argv[2]));k={**a['kinds'],**b['kinds']}
selected=['pallet_rack','pallet_boxes','crate_big','forklift','shipping_container','workbench','barrel_steel','hand_truck','tool_cabinet','desk','chair_office','filing_cabinet','monitor','sofa','water_cooler']
def box(size,pos,mat):return dict(box=size,pos=pos,mat=mat)
k['loaded_pallet']=dict(size=[2.5,2.2,.92],parts=[box([2.5,.15,.92],[0,.075,0],'wood_light')]+[box([.81,.66,.9],[x,y,0],'cardboard') for x in [-.83,0,.83] for y in [.49,1.16,1.83]])
k['column']=dict(size=[.42,6.6,.42],parts=[box([.42,6.6,.42],[0,3.3,0],'concrete'),box([.5,.8,.5],[0,.4,0],'cable_yellow')])
k['security_bollard']=dict(size=[.45,1.3,.45],parts=[dict(cyl=[.225,1.3],pos=[0,.65,0],mat='cable_yellow')])
selected+=['loaded_pallet','column','security_bollard']
# Only listed base geometry is imported. No doors/drawers scripts/interaction or
# automatic bullet-proof tags; primary surfaces are explicit in the host builder.
out=dict(version=1,source='JadeeJacson/asset-library',revision='e61c82914f739c2e0833f6f9e248d89e26468c10',mode='trimmed_recipe_geometry',modified=['loaded_pallet','column','security_bollard'],kinds={x:k[x] for x in selected})
(root/'data/art/depot_reset_recipes.json').write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n')
print(len(selected),'recipes; dynamic source tiers intentionally not imported')
