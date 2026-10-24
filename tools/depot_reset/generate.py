"""Hand-authored North Depot. Metres, Y up, north -Z. No global random state.
Grid clearance method adapted from procedural-city/citygen/interiors.py.
"""
from pathlib import Path
import json, math, hashlib, random
ROOT=Path(__file__).resolve().parents[2]
def make():
 rooms=[];portals=[];anchors=[];walls=[];props=[];covers=[]
 def room(i,label,b,purpose):rooms.append(dict(id=i,label=label,bounds=b,floor='ground',purpose=purpose))
 room('yard','装卸前场',[-24,24,10,24],'收发货人车分流及行动起点')
 room('west','西维护巷',[-24,-18,-14,10],'维护侧路，不放战斗出生')
 room('east','东员工通道',[18,24,-14,10],'员工通行及外围绕行')
 room('north','北消防通道',[-24,24,-20,-14],'外围回环，无任务死角')
 room('receiving','01 收货验货',[-18,-4,3,10],'入库暂存、验货')
 room('dispatch','06 出货暂存',[-4,10,3,10],'成品集货、发运')
 room('packing','04 拣选打包',[-18,0,-3,3],'拆托、拣选、打包')
 room('returns','05 退货隔离',[0,10,-3,3],'退货、破损品隔离，非危险品仓')
 room('storage','03 托盘储存',[-18,10,-14,-3],'有横通道的托盘货架')
 room('corridor','员工内廊',[10,13.2,-14,10],'办公与作业人流分隔')
 for i,label,z0,z1,p in [('office','调度办公室',-14,-8,'作业调度及账目'),('records','货物留置间',-8,-2,'待查货物与任务候选'),('break','员工休息室',-2,4,'休息、饮水、更衣'),('utility','维修充电间',4,10,'通风设备及维修，不模拟危险电池')]:room(i,label,[13.2,18,z0,z1],p)
 def portal(i,a,b,c,axis,w,kind='opening',height=2.25,locked=False):
  x,z=c;delta=[0,0,.8] if axis=='x' else [.8,0,0]
  # from/to side determined by room centre, avoiding arbitrary endpoint order.
  ra=next(r for r in rooms if r['id']==a); rb=next(r for r in rooms if r['id']==b)
  ca=[(ra['bounds'][0]+ra['bounds'][1])/2,(ra['bounds'][2]+ra['bounds'][3])/2]
  side=-1 if (ca[1]<z if axis=='x' else ca[0]<x) else 1
  p=dict(id=i,kind=kind,bidirectional=True,width=w,height=height,axis=axis,center=[x,0,z],locked=locked)
  p.update({'from':a,'to':b,'start':[x+delta[0]*side,0,z+delta[2]*side],'end':[x-delta[0]*side,0,z-delta[2]*side]});portals.append(p)
 portal('entry_dock','yard','receiving',[-13,10],'x',3.6,height=4.2)
 portal('entry_staff','yard','corridor',[11.6,10],'x',1.6,'door')
 portal('entry_service','west','storage',[-18,-10.5],'z',1.6,'door')
 portal('receiving_pack','receiving','packing',[-13,3],'x',3.6,height=3.4)
 portal('packing_store','packing','storage',[-13,-3],'x',3.6,height=3.4)
 portal('returns_store','returns','storage',[5.5,-3],'x',3.6,height=3.4)
 portal('returns_dispatch','returns','dispatch',[5.5,3],'x',3.6,height=3.4)
 portal('pack_returns','packing','returns',[0,0],'z',1.6,'door')
 portal('receive_dispatch','receiving','dispatch',[-4,6.5],'z',1.6,'door')
 # Keep this threshold clear of the adjacent south staff-door swing.
 portal('dispatch_corridor','dispatch','corridor',[10,7.4],'z',1.6,'door')
 portal('storage_corridor','storage','corridor',[10,-7.5],'z',1.6,'door')
 for i,z in [('office',-11),('records',-5),('break',1),('utility',5.5)]:portal('corridor_'+i,'corridor',i,[13.2,z],'z',1.6,'door',locked=i=='records')
 # exterior graph joints have no physical partitions
 for i,a,b,c,axis,w in [('yard_west','yard','west',[-21,10],'x',5.8),('yard_east','yard','east',[21,10],'x',5.8),('north_west','west','north',[-21,-14],'x',5.8),('north_east','east','north',[21,-14],'x',5.8)]:portal(i,a,b,c,axis,w,height=4)
 def wall(i,axis,fixed,lo,hi,h=6.6):walls.append(dict(id=i,axis=axis,fixed=fixed,lo=lo,hi=hi,height=h,thickness=.24))
 wall('south','x',10,-18,18);wall('north','x',-14,-18,18);wall('west','z',-18,-14,10);wall('east','z',18,-14,10)
 wall('storage_partition','x',-3,-18,10,3.6);wall('staging_partition','x',3,-18,10,3.6)
 wall('pack_returns','z',0,-3,3,3.6);wall('staging_separator','z',-4,3,10,3.6)
 wall('warehouse_annex','z',10,-14,10,6.6);wall('annex_corridor','z',13.2,-14,10,3.25)
 for z in [-8,-2,4]:wall('annex_'+str(z),'x',z,13.2,18,3.25)
 def prop(k,x,z,r=0,y=0,**kw):
  i='prop_%03d'%len(props);props.append(dict(id=i,kind=k,position=[x,y,z],yaw=r,**kw));return i
 # Six-bay rows, split by broad cross-aisles, no endless grid.
 for z in [-10.8,-5.8]:
  for x in [-14.2,-11.5,-5.7,-3,2.8,5.5]:
   prop('pallet_rack',x,z)
   # deliberate opaque loaded base, not a fake full collision on an empty rack
   prop('loaded_pallet',x,z)
 for x,z in [(-16,5.3),(-9,8),(-6,4.7),(1,8),(7.8,4.8),(-16,-.5),(-7,1.7),(2,-.6),(8,1.5)]:prop('pallet_boxes',x,z)
 for x,z in [(-15,0),(-7,0),(5,0)]:prop('workbench',x,z)
 prop('forklift',-9,5.4,r=math.pi/2)
 prop('shipping_container',-2,17,r=math.pi/2)
 prop('security_bollard',-13.0,13.5);prop('security_bollard',-13.0,18)
 for x,z in [(-20,5),(-20,-2),(20,-4),(3,13.5)]:prop('barrel_steel',x,z)
 for x,z in [(16.8,-13.1)]:prop('desk',x,z)
 prop('chair_office',16.8,-12,r=math.pi)
 prop('filing_cabinet',17,-9.2);prop('monitor',16.8,-13.1,y=.76)
 for z in [-6.8,-3.2]:prop('crate_big',16.5,z)
 prop('tool_cabinet',17,8.8);prop('workbench',15.4,4.8)
 prop('sofa',17.1,1,r=-math.pi/2);prop('water_cooler',14,3)
 # diagonal visual clutter kept out of door arcs, no dynamic physics imported.
 for x,z in [(-16.2,8.6),(-8,8.5),(8,8.5),(14,-6.8)]:prop('hand_truck',x,z)
 for x in [-16,-8,0,8]:
  for z in [-12,-2,8]:prop('column',x,z)
 def anchor(i,room,pos,role='hold',facing=[0,0,1],purpose='候选据守点',**kw):anchors.append(dict(id=i,room=room,position=pos,role=role,facing=facing,purpose=purpose,**kw))
 anchor('player','yard',[-13,0,21],'player_start',purpose='有遮挡的收货入口起点')
 anchor('buddy','yard',[-14.5,0,21],'buddy_start',purpose='玩家身侧起点')
 for i,room,pos in [('dock','yard',[-13,0,11.5]),('staff','yard',[11.6,0,11.5]),('service','west',[-20,0,-10.5])]:anchor('entry_'+i,room,pos,'entry',purpose='可步行选择的入口')
 for i,room,p in [('r1','receiving',[-16.6,0,6.8]),('r2','receiving',[-6,0,7.5]),('d1','dispatch',[1,0,5]),('d2','dispatch',[7,0,8]),('p1','packing',[-14,0,-1.5]),('p2','packing',[-7,0,-1.5]),('p3','packing',[-2,0,1]),('t1','returns',[7,0,-1.7]),('s1','storage',[-16,0,-12.7]),('s2','storage',[-8.5,0,-8]),('s3','storage',[-1,0,-12.5]),('s4','storage',[7.5,0,-8]),('s5','storage',[-8.5,0,-4.1]),('s6','storage',[7.5,0,-4.1]),('o','office',[14,0,-12.7]),('u','utility',[14,0,8.4]),('b','break',[14,0,-.7]),('h','records',[14.6,0,-3.3])]:anchor('enemy_'+i,room,p,purpose='固定候选，默认据守，不加全图追击',behavior='hold')
 for i,r,p in [('records','records',[15,0,-5]),('break','break',[15,0,2.7])]:anchor('hostage_'+i,r,p,'objective',purpose='被扣留员工候选')
 for i,r,p in [('office','office',[15.2,0,-10]),('returns','returns',[3,0,1.7]),('dispatch','dispatch',[2,0,5.5])]:anchor('evidence_'+i,r,p,'objective',purpose='物证接近点，盒子放专用台面')
 next(a for a in anchors if a['id']=='evidence_office')['stand_position']=[16.8,0,-10.2]
 anchor('extract','yard',[-18,0,21],'exit',purpose='返回受控前场撤离')
 routes=[]
 for a in anchors:
  if a['id']!='player':routes.append(dict(id='player_to_'+a['id'],**{'from':'player','to':a['id']}))
 return dict(version=1,map_key='depot',status='blueprint',coordinate_system=dict(unit='metre',up='Y',north='-Z'),profile=dict(radius=.34,height=1.8,nav_radius=.5,nav_height=1.875,cell_size=.125,cell_height=.125,max_climb=.25,max_slope=45),floors=[dict(id='ground',elevation=0)],rooms=rooms,portals=portals,anchors=anchors,routes=routes,walls=walls,props=props,seed=20261023,design=dict(logistics='U-flow',default_entry='dock',simultaneous_threat_directions_target=2,visual_status='prototype_not_final_art',time_target_minutes=[12,20]))

def wall_boxes(d):
 out=[]
 for w in d['walls']:
  axis=w['axis'];f=w['fixed'];cuts=[]
  for p in d['portals']:
   if p['axis']!=axis:continue
   c=p['center'];fixed=c[2] if axis=='x' else c[0];s=c[0] if axis=='x' else c[2]
   if abs(fixed-f)<.01 and w['lo']<=s-p['width']/2 and s+p['width']/2<=w['hi']:cuts.append((s-p['width']/2,s+p['width']/2,p['height']))
  cursor=w['lo']
  def add(a,b,y,h):
   if b-a<.001 or h<.001:return
   size=[b-a,h,w['thickness']] if axis=='x' else [w['thickness'],h,b-a]
   pos=[(a+b)/2,y+h/2,f] if axis=='x' else [f,y+h/2,(a+b)/2]
   out.append(dict(id=w['id']+'_'+str(len(out)),size=size,position=pos,material='wall',surface='concrete'))
  for a,b,h in sorted(cuts):add(cursor,a,0,w['height']);add(a,b,h,w['height']-h);cursor=b
  add(cursor,w['hi'],0,w['height'])
 return out

def stream(seed,*keys):
 # same split-stream principle as procedural-city; stdlib algorithm, not numpy equivalence.
 raw=hashlib.blake2b((str(seed)+'|'+'|'.join(map(str,keys))).encode(),digest_size=8).digest()
 return random.Random(int.from_bytes(raw,'little'))
if __name__=='__main__':
 d=make();d['wall_boxes']=wall_boxes(d);p=ROOT/'data/levels/depot_reset.json';p.parent.mkdir(parents=True,exist_ok=True);p.write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n');print(p.name,len(d['rooms']),'rooms',len(d['portals']),'portals',len(d['props']),'props')
