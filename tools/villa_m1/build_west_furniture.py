"""West1 furnished additive preview; never rewrite structural/B1 specs."""
import hashlib,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def build():
    props=[]
    def add(id,room,center,size,kind):props.append(dict(id=id,room=room,center=center,size=size,kind=kind,material='VL_Walnut',surf='wood',pen_mat='wood'))
    add('WestStudy_desk','west.study',[-5,.4,-10.35],[1.8,.8,.8],'desk')
    add('WestStudy_chair','west.study',[-5,.47,-9.45],[.60,.94,.60],'chair')
    add('WestStudy_bookcase','west.study',[-7.10,1.08,-10.57],[1.45,2.16,.50],'books')
    add('WestStudy_cabinet','west.study',[-2.65,.48,-10.1],[.55,.96,1.10],'cabinet')
    for i,x in enumerate([-5.6,-3.65,-1.7]):add(f'WestStore_shelf_{i}','west.storage',[x,1,-13.48],[1.7,2,.65],'shelf')
    add('WestStore_shelf_south','west.storage',[-4.7,.9,-11.5],[2.0,1.8,.65],'shelf')
    add('WestHall_console_table','west.hall',[-.35,.4,-6.1],[.4,.8,1.1],'console')
    paths=['data/levels/villa_full_m1.json','data/levels/villa_basement_m1.json']
    return dict(version=1,stage='m1_west_visible_1',base_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in paths},props=props,
        scope=['west.study','west.storage','west.hall'],door_portals=['m1.hall_study','m1.hall_storage','m1.study_yard','m1.storage_yard','m1.hall_courtyard','m1.living_hall'])
if __name__=='__main__':(ROOT/'data/levels/villa_west_furniture_m1.json').write_text(json.dumps(build(),indent=2)+'\n')
