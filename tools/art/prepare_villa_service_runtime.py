#!/usr/bin/env python3
"""Regenerate isolated runtime spatial data; does not alter authoring models."""
import json,pathlib,hashlib
root=pathlib.Path(__file__).resolve().parents[2];s=json.loads((root/'data/levels/villa_service_wing.json').read_text(encoding="utf-8"))
r={'version':1,'stage':'isolated_preview_integration_checkpoint','authoring_sha256':hashlib.sha256((root/'data/levels/villa_service_wing.json').read_bytes()).hexdigest(),'base_sha256':hashlib.sha256((root/'data/levels/villa_living_wing.json').read_bytes()).hexdigest(),'rooms':[],'portals':[],'anchors':[],'routes':[],'doors':[],'lighting':[]}
labels={'kitchen':'厨房','service_hall':'服务廊道','utility':'设备间','garage':'车库'}
for row in s['rooms']:r['rooms'].append({'id':'service.'+row['id'],'floor':'1f','bounds':row['bounds'],'label':labels[row['id']],'purpose':'独立服务翼预览的空间语义，不是已接入生产任务'})
for key,b in [('front',[-4,0,8,10.3]),('rear',[0,6,-16,-14]),('side',[9,11,-7,-3])]:r['rooms'].append({'id':'exterior.'+key,'floor':'1f','bounds':b,'label':key+'入口外平台','purpose':'分离的入口落脚区，不虚构相通的室外导航'})
def room_id(v,key):return 'exterior.'+key if v=='outside' else v if v.startswith('villa.') else 'service.'+v
for p in s['portals']:
 lo,hi=p['interval'];mid=(lo+hi)/2;f=p['fixed'];a=room_id(p['rooms'][0],p['id']);b=room_id(p['rooms'][1],p['id'])
 # Explicit endpoints on opposite sides; floor-local foot positions.
 positive_first=p['id'] in ['front','dining_kitchen','kitchen_garage','hall_utility','side']
 v=.7 if positive_first else -.7
 start=[mid,0,f+v] if p['axis']=='x' else [f+v,0,mid]
 end=[mid,0,f-v] if p['axis']=='x' else [f-v,0,mid]
 r['portals'].append({'id':'service.'+p['id'],'from':a,'to':b,'start':start,'end':end,'width':hi-lo,'height':p['height'],'kind':'door','bidirectional':True})
 r['doors'].append({'portal':'service.'+p['id'],'hinge':[lo+.02,0,f] if p['axis']=='x' else [f,0,hi-.02], 'width':round(hi-lo-.04,5),'yaw_degrees':0 if p['axis']=='x' else 90,'open_sign':-1 if p['id'] in ['rear','dining_kitchen','kitchen_hall'] else 1,'panel_gap':.018,'panel_height':2.162})
anchors={'front':('exterior.front',[-2,0,9.4]),'rear':('exterior.rear',[1.5,0,-15.5]),'side':('exterior.side',[10.5,0,-6]),'kitchen':('service.kitchen',[1.5,0,-4.6]),'utility':('service.utility',[7.4,0,-8.8]),'bench':('service.garage',[4.4,0,-11.8])}
for k,(room,pos) in anchors.items():r['anchors'].append({'id':'service.'+k,'room':room,'position':pos,'facing':[0,0,-1],'role':'entry' if k in ['front','rear','side'] else 'observation','purpose':'真实通行验证端点；不等同任务触发器'})
for key,a,b in [('front_to_kitchen','front','kitchen'),('rear_to_kitchen','rear','kitchen'),('side_to_kitchen','side','kitchen'),('kitchen_to_utility','kitchen','utility'),('kitchen_to_garage_bench','kitchen','bench')]:r['routes'].append({'id':'service.'+key,'from':'service.'+a,'to':'service.'+b})
for key,x,z,energy,rng in [('Kitchen',3.25,-5,1.5,4.3),('Hall',7.5,-5.85,.9,2.5),('Utility',7.5,-8.5,1,2.7),('Garage',3,-10.5,1.6,5.3)]:r['lighting'].append({'id':'Service'+key,'position':[x,2.98,z],'energy':energy,'range':rng,'color':[1,.88,.72],'shadow':True,'group':'practical'})
(root/'data/levels/villa_service_runtime.json').write_text(json.dumps(r,ensure_ascii=False,indent=2)+'\n')
