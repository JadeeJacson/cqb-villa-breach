from pathlib import Path
import hashlib,json
ROOT=Path(__file__).resolve().parents[2]
def build():
 p=[]
 def add(id,room,kind,x,z,size,y=0,yaw=0):p.append(dict(id=id,room=room,kind=kind,position=[x,y,z],size=size,yaw=yaw))
 add('CourtyardBench','exterior.courtyard','bench',-5.8,-5.58,[1.65,.82,.56])
 add('CourtyardPlanter','exterior.courtyard','planter',-4.1,-5.55,[.55,.90,.55])
 add('WestPlanter','exterior.west','planter',-10.42,-4.4,[.65,1.10,.65])
 add('RearWestPlanter','exterior.rear_west','planter',-6.4,-15.65,[.65,.90,.45])
 add('RearPlanter','exterior.rear','planter',5.45,-15.58,[.65,.90,.55])
 add('FrontPlanter','exterior.front','planter',-3.42,9.55,[.60,1.00,.6])
 add('SidePlanter','exterior.side','planter',10.55,-3.55,[.55,.90,.55])
 add('TerraceBench','upper.terrace','bench',1.5,7.3,[1.65,.82,.56],3.4)
 add('TerraceTable','upper.terrace','table',1.6,5.7,[.85,.65,.60],3.4)
 add('TerracePlanter','upper.terrace','planter',5.4,7.35,[.65,1.0,.65],3.4)
 paths=['data/levels/villa_full_m1.json','data/levels/villa_basement_m1.json','data/levels/villa_upper_furniture_m1.json','assets/environment/villa_living/garden.gltf']
 return dict(version=1,stage='m1_exterior_furniture_1',base_sha256={x:hashlib.sha256((ROOT/x).read_bytes()).hexdigest() for x in paths},props=p)
if __name__=='__main__':(ROOT/'data/levels/villa_exterior_furniture_m1.json').write_text(json.dumps(build(),indent=2)+'\n')
