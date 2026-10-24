"""Offline adapter: reuse procedural-city; the game reads only exported data.
Run with Python + numpy + shapely and a checkout of procedural-city at SOURCE_SHA.
No generator code is copied into the game. Existing mission data is not rewritten.
"""
import argparse, hashlib, json, math, pathlib, sys
from types import SimpleNamespace
SOURCE_SHA = 'e0e5b588f82730b696636ecded61b9e8675bf446'
SEED = 20261023

def generate(city_repo, seed=SEED):
    sys.path.insert(0, str(city_repo))
    from shapely.geometry import box
    from citygen.rng import RNG
    from citygen.prims import PrimSink
    from citygen.buildings import Ctx, ctx_tower
    sink = PrimSink(1800, 1800, 250)
    cfg = {'city': {'ground_z': 0.0}, 'landmarks': {'enabled': True}}
    macro = SimpleNamespace(nearest_center=lambda x,y: ({'s':1.0,'h':1.0}, math.hypot(x,y)))
    ctx = Ctx(cfg, RNG(seed), macro, sink)
    tower = {'podium_floors':[2,3], 'podium_floor_h':4.0,
             'tower_height_median':130, 'tower_height_max':210, 'floor_h':4.0}
    # Hand-authored composition, independently seeded building morphology.
    # Data is z-up in source coordinates; emit converts to x,height,-y.
    sites = [(-240,310,64,52),(-155,370,68,56),(-60,320,60,54),(30,410,70,58),
             (120,330,60,56),(230,390,70,58),(330,300,64,54),(-360,200,58,52),
             (-310,-210,64,54),(-180,-330,66,56),(-30,-350,70,58),(140,-320,64,56),
             (300,-240,64,54),(370,20,68,58),(-380,-30,64,54)]
    buildings = []
    for i,(x,z,w,d) in enumerate(sites):
        r=ctx.rng.stream('villa-skyline',i)
        ctx_tower(ctx, SimpleNamespace(zone='cbd'), box(x-w/2,-z-d/2,x+w/2,-z+d/2),r,tower,1400)
        b=ctx.buildings[-1]
        for p in b.parts:
            buildings.append({'id':f'tower_{i}_{len(buildings)}','ring':[[round(x,3),round(-y,3)] for x,y in list(p.poly.exterior.coords)[:-1]],
                              'bottom':round(p.z0,3),'top':round(p.z1,3),'material':p.m,'layer':'skyline'})
        # Use the actual city generator's roof machinery, including stepped footprints.
        for j,e in enumerate(b.extras):
            if e[0]=='prism':
                buildings.append({'id':f'roof_{i}_{j}','ring':[[round(x,3),round(-y,3)] for x,y in list(e[1].exterior.coords)[:-1]],
                                  'bottom':round(e[2],3),'top':round(e[3],3),'material':e[4],'layer':'skyline'})
    # Discontinuous low/midrise residential edge leaves sight corridors to the skyline.
    for i,(x,z,w,d,h) in enumerate([(-49,38,18,18,10),(42,40,20,18,13),(-77,52,20,22,17),(74,56,22,20,20),
                                   (-30,82,23,20,23),(25,91,24,20,28),(-63,-54,22,20,17),(57,-51,23,18,20),
                                   (-105,4,20,23,24),(105,-10,20,23,28)]):
        # Reuse source PrimSink (semantic model + metre coordinates), not its full city scene.
        poly=box(x-w/2,-z-d/2,x+w/2,-z+d/2)
        sink.prism(poly,0,h,['bldg_res','bldg_res_b','bldg_res_c'][i%3],mt='roof_flat',col=False)
        buildings.append({'id':f'residential_{i}','ring':[[x-w/2,z-d/2],[x-w/2,z+d/2],[x+w/2,z+d/2],[x+w/2,z-d/2]],
                          'bottom':0,'top':h,'material':['bldg_res','bldg_res_b','bldg_res_c'][i%3],'layer':'street'})
    palette=json.loads((city_repo/'styles/realistic/palette.json').read_text(encoding="utf-8"))['materials']
    materials={k:palette[k] for k in sorted({b['material'] for b in buildings}|{'asphalt','sidewalk','curb','marking_white','marking_yellow','grass','roof_flat','metal','pole'})}
    source_files=['citygen/rng.py','citygen/buildings.py','citygen/prims.py','citygen/model.py','citygen/geom.py','citygen/zones.py','styles/realistic/palette.json']
    return {'version':1,'seed':seed,'units':'metres','axis':'Y-up,-Z-north','non_playable':True,
            'source':{'repo':'JadeeJacson/procedural-city','sha':SOURCE_SHA,'files':{p:hashlib.sha256((city_repo/p).read_bytes()).hexdigest() for p in source_files}},
            'materials':materials,'buildings':buildings,
            'roads':[{'id':'front_street','center':[0,-.22,19.0],'size':[210,.24,8]},
                     {'id':'east_street','center':[87,-.22,-9],'size':[8,.24,48]},
                     {'id':'west_street','center':[-87,-.22,-9],'size':[8,.24,48]}],
            'sidewalks':[{'center':[0,-.08,13.5],'size':[210,.16,3]}, {'center':[0,-.08,24.5],'size':[210,.16,3]}],
            'lamps':[[-55,0,13],[-26,0,25],[-9,0,13],[16,0,25],[43,0,13],[70,0,25]],
            'asset_instances':[{'kind':'bollard','position':[x,0,12.1]} for x in [-18,-12,-6,2,8,14,20]]+
                              [{'kind':'planter','position':[x,0,12.8]} for x in [-10,6,22]],
            'boundary':{'front_z':10.30,'x_min':-4.05,'x_max':.05,'height':2.5},
            'limits':{'max_new_lights':2,'max_background_triangles':45000,'max_background_batches':50}}

def main():
    p=argparse.ArgumentParser();p.add_argument('--city-repo',type=pathlib.Path,required=True);p.add_argument('--output',type=pathlib.Path,required=True);p.add_argument('--seed',type=int,default=SEED);a=p.parse_args()
    data=generate(a.city_repo,a.seed);a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(data,ensure_ascii=False,sort_keys=True,separators=(',',':'))+'\n')
    print('Exported',len(data['buildings']),'building parts; seed',a.seed)
if __name__=='__main__':main()
