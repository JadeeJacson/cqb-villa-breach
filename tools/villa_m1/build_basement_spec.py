#!/usr/bin/env python3
"""B1 structural proposal; generated JSON drives runtime, collision and tests.
No production M1 source/asset is overwritten. Run from any working directory.
"""
from pathlib import Path
import hashlib, json, math
ROOT = Path(__file__).resolve().parents[2]
BASE = 'data/levels/villa_full_m1.json'
OUT = 'data/levels/villa_basement_m1.json'
Y = -3.2
T = .22

def box(i, kind, bounds, material='VL_Plaster', surf='concrete'):
    x0,x1,y0,y1,z0,z1 = bounds
    assert x1>x0 and y1>y0 and z1>z0, i
    return dict(id=i,kind=kind,center=[round((x0+x1)/2,5),round((y0+y1)/2,5),round((z0+z1)/2,5)],
                size=[round(x1-x0,5),round(y1-y0,5),round(z1-z0,5)],material=material,surf=surf)

def cut_slab(row, hole, prefix):
    c,s=row['center'],row['size']; x0,x1=c[0]-s[0]/2,c[0]+s[0]/2; z0,z1=c[2]-s[2]/2,c[2]+s[2]/2
    a,b,d,e=hole
    a,b,d,e=max(a,x0),min(b,x1),max(d,z0),min(e,z1)
    assert a<b and d<e, (row['id'],hole)
    out=[]
    for n,(l,r,t,u) in enumerate([(x0,a,z0,z1),(b,x1,z0,z1),(a,b,z0,d),(a,b,e,z1)]):
        if r-l>1e-5 and u-t>1e-5:
            out.append(box(prefix+str(n),'floor',[l,r,c[1]-s[1]/2,c[1]+s[1]/2,t,u],row['material'],row['surf']))
    return out

def generate(base_bytes):
    base=json.loads(base_bytes); original={r['id']:r for r in base['geometry']}
    rooms=[]
    for ident,b,label,purpose in [
        ('arrival',[-9,-3,-9,-5],'梯底分流厅','内梯落脚；侧向观察与分流，楼梯实体不作为有效站位'),
        ('wine',[-3,0,-9,-2],'酒窖','酒架遮挡与沿墙通行；木构件不当作全高硬掩体'),
        ('lounge',[-9,-3,-5,-2],'地下多用途室','相对开阔的起居／工作空间；侧向换位'),
        ('store',[-9,-4.5,-11,-9],'储藏间','连接分流厅与后勤厅，货架不做迷宫'),
        ('utility',[-9,-4.5,-14,-11],'设备／洗衣间','室外下沉入口落脚与后勤空间'),
        ('hall',[-4.5,0,-11,-9],'后勤分流厅','酒窖与储藏间汇合；目标房门不与内梯直对'),
        ('target',[-4.5,0,-14,-11],'档案／贵重物室','单入口任务候选；不固定人质或敌人刷点'),
        ('lightwell',[-10.9,-9,-14,-11.7],'下沉入口平台','室外梯底平台；非室内房间，保留退回路线'),
    ]:
        rooms.append(dict(id='b1.'+ident,floor='b1',bounds=b,label=label,purpose=purpose))
    # One local circulation loop: arrival -> wine -> hall -> store -> arrival.
    # Lounge and target are purposeful terminal rooms, not more blind loops.
    entries=[
        ('arrival_wine','arrival','wine','x',-3,-5.8),
        ('arrival_lounge','arrival','lounge','z',-5,-5.0),
        ('arrival_store','arrival','store','z',-9,-7.9),
        ('store_hall','store','hall','x',-4.5,-10.0),
        ('hall_wine','hall','wine','z',-9,-1.0),
        ('store_utility','store','utility','z',-11,-7.0),
        ('hall_target','hall','target','z',-11,-2.0),
        ('outside_utility','lightwell','utility','x',-9,-13.1),
    ]
    rmap={r['id']:r for r in rooms}; portals=[]; doors=[]; cuts={}
    for ident,a,b,axis,c,m in entries:
        a,b='b1.'+a,'b1.'+b
        ba=rmap[a]['bounds']; side=1 if ((ba[0]+ba[1])/2 if axis=='x' else (ba[2]+ba[3])/2)>c else -1
        st=[c,Y,m] if axis=='x' else [m,Y,c]; en=st.copy(); k=0 if axis=='x' else 2
        st[k]+=side*.7; en[k]-=side*.7
        pid='b1.p.'+ident
        portals.append(dict(id=pid,kind='door',**{'from':a,'to':b},start=st,end=en,width=1.4,height=2.2,bidirectional=True))
        # Choose corner-nearest jamb; opening sign from hinge orientation and destination side.
        bb=rmap[b]['bounds']; lo,hi=(bb[2],bb[3]) if axis=='x' else (bb[0],bb[1])
        near_low=(m-.7)-lo <= hi-(m+.7)
        if axis=='x': hinge,yaw=([c,Y,m-.68],-90) if near_low else ([c,Y,m+.68],90)
        else: hinge,yaw=([m-.68,Y,c],0) if near_low else ([m+.68,Y,c],180)
        # Door local +X direction at rest and desired sweep into destination.
        theta=math.radians(yaw); normal=[math.sin(theta),math.cos(theta)]  # +rotation sends local X toward -Z
        dest=-side
        open_sign=dest/(-math.cos(theta) if axis=='z' else -math.sin(theta))
        doors.append(dict(portal=pid,hinge=hinge,width=1.36,yaw_degrees=yaw,open_sign=int(round(open_sign)),panel_gap=.018,panel_height=2.162))
        cuts.setdefault((axis,c),[]).append((m-.7,m+.7))
    portals += [
      dict(id='b1.p.internal_stair',kind='stairs',**{'from':'west.study','to':'b1.arrival'},start=[-2.8,0,-7],end=[-8.4,Y,-7],width=1.4,height=2.2,bidirectional=True,volume={'min':[-8.6,Y-.1,-7.85],'max':[-2.5,2.2,-6.15]}),
      dict(id='b1.p.external_stair',kind='stairs',**{'from':'exterior.west','to':'b1.lightwell'},start=[-9.95,0,-5.7],end=[-9.95,Y,-13.3],width=1.4,height=2.2,bidirectional=True,volume={'min':[-10.85,Y-.1,-14],'max':[-9.05,2.2,-5.2]})]
    walls=[('west','x',-9,-14,-2),('east','x',0,-14,-2),('north','z',-14,-9,0),('south','z',-2,-9,0),
           ('arrival_wine','x',-3,-9,-2),('arrival_lounge','z',-5,-9,-3),('arrival_store','z',-9,-9,0),
           ('store_hall','x',-4.5,-14,-9),('utility','z',-11,-9,0)]
    geo=[]
    for wid,axis,c,a,b in walls:
        holes=sorted((l,r) for l,r in cuts.get((axis,c),[]) if l>=a-1e-6 and r<=b+1e-6)
        cur=a
        def emit(l,r,bot,top,suffix):
            if r-l<1e-5:return
            bd=[c-T/2,c+T/2,bot,top,l,r] if axis=='x' else [l,r,bot,top,c-T/2,c+T/2]
            geo.append(box('B1Wall_'+wid+suffix,'wall',bd))
        for n,(l,r) in enumerate(holes):
            emit(cur,l,Y,-.24,'_%d'%n);emit(l,r,Y+2.2,-.24,'_head%d'%n);cur=r
        emit(cur,b,Y,-.24,'_end')
    geo.append(box('B1Floor','floor',[-9,0,Y-.24,Y,-14,-2],'VL_Stone','stone'))
    geo.append(box('B1LightwellFloor','floor',[-10.9,-9,Y-.24,Y,-14,-11.7],'VL_Stone','stone'))
    ceiling=box('B1Ceiling','ceiling',[-9,0,-.45,-.24,-14,-2])
    hole=[-8.05,-3.3,-7.85,-6.15]
    geo+=cut_slab(ceiling,hole,'B1Ceiling_')
    for r in geo:
        if r['id'].startswith('B1Ceiling_'):r['kind']='ceiling'
    # The west side of the lightwell; existing basement west wall is its east side.
    geo += [box('B1WellRetainingWest','wall',[-11.0,-10.85,Y,0,-14,-6.7]),
            box('B1WellRetainingNorth','wall',[-10.85,-9,Y,0,-14.15,-14])]
    replacements=[]
    for ident,h in [('Floor_west_study',hole),('Floor_exterior_west',[-10.85,-9.05,-14,-6.7])]:
        replacements.append(dict(id=ident,expected=original[ident],hole=h,rows=cut_slab(original[ident],h,'B1Patch_'+ident+'_')))
    stairs=[dict(id='B1InternalFlight',start=[-3.3,0,-7],end=[-7.8,Y,-7],width=1.4,steps=19,material='VL_Stone',surf='stone'),
            dict(id='B1ExternalFlight',start=[-9.95,0,-6.7],end=[-9.95,Y,-12.3],width=1.4,steps=19,material='VL_Stone',surf='stone')]
    # Guard rails around openings; explicit solids/visuals, not invisible fall walls.
    guards=[[-8.05,-3.3,-7.95,-7.85],[-8.05,-3.3,-6.15,-6.05],[-10.95,-10.85,-14,-6.7],[-9.05,-8.95,-14,-6.7],[-10.85,-9.05,-14.1,-14]]
    for i,(a,b,c,d) in enumerate(guards):geo.append(box('B1Guard%d'%i,'guard',[a,b,0,1.05,c,d],'VL_Walnut','wood'))
    # Deliberately few large proxies. Source ids say blockout: not final authored assets.
    for ident,bd,mat,surf in [
        ('wine_rack_a',[-2.65,-2.1,Y,Y+1.6,-4.8,-2.7],'VL_Walnut','wood'),
        ('wine_rack_b',[-.8,-.25,Y,Y+1.6,-4.8,-2.7],'VL_Walnut','wood'),
        ('store_shelf',[-6.8,-5.8,Y,Y+1.8,-9.55,-9.15],'VL_Walnut','wood'),
        ('utility_machine',[-7.25,-6.2,Y,Y+.95,-13.85,-13.25],'VL_Stone','metal'),
        ('lounge_table',[-6.8,-5.4,Y,Y+.75,-3.6,-2.8],'VL_Walnut','wood'),
        ('target_cabinet',[-.7,-.25,Y,Y+1.8,-13.6,-11.8],'VL_Walnut','wood')]:
        geo.append(box('B1Blockout_'+ident,'fixture',bd,mat,surf))
    anchors=[]
    for name,room,pos,role in [
      ('inside_top','west.study',[-2.8,0,-7],'observation'),('outside_top','exterior.west',[-9.95,0,-5.7],'entry'),
      ('arrival','b1.arrival',[-8.4,Y,-7],'observation'),('wine','b1.wine',[-1.5,Y,-5.5],'observation'),
      ('lounge','b1.lounge',[-7.8,Y,-3.4],'observation'),('store','b1.store',[-6.1,Y,-10.1],'patrol'),
      ('utility','b1.utility',[-6.0,Y,-12.5],'observation'),('hall','b1.hall',[-2,Y,-10.0],'observation'),
      ('target','b1.target',[-2,Y,-12.6],'objective'),('outside_bottom','b1.lightwell',[-9.95,Y,-13.3],'entry')]:
        anchors.append(dict(id='b1.a.'+name,room=room,position=pos,role=role,facing=[0,0,-1],purpose='结构验证端点；非已验收战术站位'))
    pairs=[('internal_descent','inside_top','arrival'),('external_descent','outside_top','outside_bottom'),('arrival_wine','arrival','wine'),
           ('arrival_store','arrival','store'),('store_hall','store','hall'),('hall_wine','hall','wine'),('wine_lounge','wine','lounge'),
           ('outside_utility','outside_bottom','utility'),('utility_store','utility','store'),('hall_target','hall','target'),
           ('inside_to_target','inside_top','target'),('outside_to_target','outside_top','target'),('entry_to_entry','inside_top','outside_top')]
    routes=[dict(id='b1.route.'+i,**{'from':'b1.a.'+a,'to':'b1.a.'+b},purpose='双向物理／导航验证') for i,a,b in pairs]
    for route in routes:
        if route['id'].endswith('entry_to_entry'):
            route['via']=['b1.a.arrival','b1.a.utility','b1.a.outside_bottom']
        elif route['id'].endswith('inside_to_target'):
            route['via']=['b1.a.arrival']
        elif route['id'].endswith('outside_to_target'):
            route['via']=['b1.a.outside_bottom']
    lights=[dict(id='B1Light_'+r['id'].replace('.','_'),position=[(r['bounds'][0]+r['bounds'][1])/2,Y+2.5,(r['bounds'][2]+r['bounds'][3])/2],color=[1,.84,.66],energy=.8,range=3.0,shadow=True) for r in rooms if r['id']!='b1.lightwell']
    return dict(version=1,stage='m1_basement_structure',base_sha256=hashlib.sha256(base_bytes).hexdigest(),
        status='structural_blockout_not_combat_acceptance',floors=[dict(id='b1',elevation=Y,label='地下一层')],rooms=rooms,portals=portals,
        anchors=anchors,routes=routes,doors=doors,stairs=stairs,geometry=geo,replacements=replacements,lighting=lights,
        anchor_updates=[dict(id='m1.west_yard',expected=[-9.5,0,-8.5],position=[-8.55,0,-8.5])],
        design=dict(interior_entry='west.study',entry_change_reason='服务廊道与设备间已有导入资产且设备间仅3×3m；首版在灰盒书房南侧设梯，不拆起居翼／服务翼正式资产。',
                    approximate_interior_area_m2=108,combat_acceptance=False))

def main():
    spec=generate((ROOT/BASE).read_bytes()); p=ROOT/OUT;p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(json.dumps(spec,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print('B1 generated:',len(spec['rooms']),'regions,',len(spec['doors']),'doors,',len(spec['routes']),'routes')
if __name__=='__main__':main()
