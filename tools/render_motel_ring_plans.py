import json,pathlib,html,math
R=pathlib.Path(__file__).resolve().parents[1];L=json.loads((R/'data/levels/motel_ring/motel.level.json').read_text(encoding="utf-8"));G=json.loads((R/'data/levels/motel_ring/motel.geometry.json').read_text(encoding="utf-8"));S=json.loads((R/'data/levels/motel_ring/motel.site.json').read_text(encoding="utf-8"))
T=json.loads((R/'data/levels/motel_ring/motel.tactical.json').read_text(encoding="utf-8"))
folder=R/'docs/maps/motel-ring';folder.mkdir(exist_ok=True)
def plan(fid):
 scale=16
 def X(x):return 44+(x+21)*scale
 def Z(z):return 62+(z+18)*scale
 out=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 760 760" role="img" aria-labelledby="title desc">',f'<title id="title">{fid} 围合旅馆结构平面</title><desc id="desc">米制设计蓝图，非游戏截图。蓝色内环，灰蓝色外廊，米色客房，橙色楼梯，两层中央庭院留空。</desc>','<defs><pattern id="dots" width="16" height="16" patternUnits="userSpaceOnUse"><circle cx="1" cy="1" r=".65" fill="#e7e5e1"/></pattern></defs>','<rect width="760" height="760" fill="#fff"/>','<rect x="30" y="38" width="700" height="680" fill="url(#dots)"/>', '<g font-family="Noto Sans CJK SC,Arial,sans-serif" fill="#2c2c2b">']
 def rect(b,fill,stroke='none',sw=.5):
  x0,x1,z0,z1=b;out.append(f'<rect x="{X(x0):.2f}" y="{Z(z0):.2f}" width="{(x1-x0)*scale:.2f}" height="{(z1-z0)*scale:.2f}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"/>')
 def text(x,z,t,size=14,color='#2c2c2b',rot=0):
  xx,zz=X(x),Z(z);out.append(f'<text x="{xx:.2f}" y="{zz:.2f}" font-size="{size}" text-anchor="middle" dominant-baseline="middle" fill="{color}"'+(f' transform="rotate({rot},{xx},{zz})"' if rot else '')+'>'+html.escape(t)+'</text>')
 keys={r['id']:str((100 if fid=='f1' else 200)+i+1) for i,r in enumerate([r for r in L['rooms'] if r['floor']==fid and r['purpose']=='guest_room'])}
 for r in L['rooms']:
  if r['floor']!=fid:continue
  p=r['purpose'];ident=r['id'];fill='#eef3f5' if '.out.' in ident else '#dceffc' if '.in.' in ident else '#f7e7d4' if p=='stairwell' else '#f6f0e5' if p in ['guest_room','guest_alcove'] else '#f0efed' if p=='bathroom' else '#eef4e9' if p=='courtyard' else '#faf9f6'
  rect(r['bounds'],fill,'#dedbd5')
 if fid=='f2':rect([-8,8,-5,5],'#f6f8f2','#d9e2d1');text(0,-.5,'中庭上空',20,'#637958');text(0,1,'二层不铺楼板',14,'#637958')
 for box in T['boxes']:
  if box['floor']!=fid:continue
  lo,hi=box['min'],box['max'];base=0 if fid=='f1' else 3.3
  if lo[1]-base>2.0:
   rect([lo[0],hi[0],lo[2],hi[2]],'none','#526f69',1.5)
  else:rect([lo[0],hi[0],lo[2],hi[2]],'#526f69')
 for w in G['walls']:
  if w['floor']==fid and w['min'][1]< (0 if fid=='f1' else 3.3)+2 and w['part']!='lintel':
   rect([w['min'][0],w['max'][0],w['min'][2],w['max'][2]],'#73716b' if w['part']=='rail' else '#353b3e')
 for w in G['windows']:
  if w['floor']==fid:rect([w['min'][0],w['max'][0],w['min'][2],w['max'][2]],'#2783de', '#2783de',2)
 for d in G['doors']:
  if next(r for r in L['rooms'] if r['id']==d['rooms'][0])['floor']!=fid:continue
  hx,_,hz=d['hinge'];w=d['width'];along=d['along'];side=d['swing_side'];xx,zz=X(hx),Z(hz)
  if d['axis']=='z':dx,dz=along*w,side*w
  else:dx,dz=side*w,along*w
  # Swept quadrant is a plan cue, not a 3D open-door clearance result.
  if d['axis']=='z':p1=(X(hx+dx),Z(hz));p2=(X(hx),Z(hz+dz))
  else:p1=(X(hx),Z(hz+dz));p2=(X(hx+dx),Z(hz))
  sweep=1 if (p1[0]-xx)*(p2[1]-zz)-(p1[1]-zz)*(p2[0]-xx)>0 else 0
  out.append(f'<path d="M {p1[0]:.2f},{p1[1]:.2f} A {w*scale:.2f},{w*scale:.2f} 0 0 {sweep} {p2[0]:.2f},{p2[1]:.2f} L {xx:.2f},{zz:.2f}" fill="none" stroke="#b78647" stroke-width="1"/>')
 for st in G['stairs']:
  x0,x1,z0,z1=st['run'];rect(st['run'],'#f4d4ac','#a77435',1)
  for i in range(st['steps']+1):
   if st['ascend'].endswith('z'):
    z=z0+(z1-z0)*i/st['steps'];out.append(f'<path d="M {X(x0)},{Z(z)} H {X(x1)}" stroke="#bd8f58" stroke-width=".7"/>')
   else:
    x=x0+(x1-x0)*i/st['steps'];out.append(f'<path d="M {X(x)},{Z(z0)} V {Z(z1)}" stroke="#bd8f58" stroke-width=".7"/>')
 for r in L['rooms']:
  if r['floor']!=fid:continue
  b=r['bounds'];cx=(b[0]+b[1])/2;cz=(b[2]+b[3])/2;p=r['purpose'];ident=r['id']
  if p=='guest_room':text(cx,cz,keys[ident],16)
  elif p=='bathroom':text(cx,cz,'卫',12,'#7d7a75')
  elif p=='guest_alcove':continue
  elif p=='stairwell':
   if 'stair.w' in ident:text(-11.65,-2.8,'主楼梯',14,rot=90)
   else:text(11.6,-8.5,'东北疏散梯',14)
  elif '.out.' in ident:text(cx,cz,{'n':'北外廊','s':'南外廊','w':'西外廊','e':'东外廊'}[ident[-1]],14,'#5b6e78',90 if ident[-1] in 'we' else 0)
  elif '.in.' in ident:text(cx,-3.4 if ident[-1] in 'we' else cz,{'n':'北内廊','s':'南内廊','w':'西内廊','e':'东内廊'}[ident[-1]],14,'#286391',90 if ident[-1] in 'we' else 0)
  elif 'cross' in ident:text(cx,cz,'门厅',14,rot=90)
  elif p=='courtyard':text(cx+1.8,cz-.5,'开放中庭',20,'#637958');text(cx,cz+.65,'16 × 10 m',14,'#637958')
  elif 'apron' in ident:text(cx,cz-.5,'前场 / 起点 / 撤离候选',16)
  else:
   labels={'linen':'布草','lounge.e':'公共休息','breakfast':'早餐厅','lobby':'前台门厅','office':'办公室','laundry':'洗衣后勤','staff':'值班茶水'}
   label=next((v for k,v in labels.items() if ident.endswith(k)),r['label']);text(cx,cz,label,14)
 # Dimensions, north and scale; outside the actual geometry.
 for z,lab in [(-17,'36.8 m')]:
  out.append(f'<path d="M {X(-18.4)},{Z(z)} H {X(18.4)} M {X(-18.4)},{Z(z)-4} v 8 M {X(18.4)},{Z(z)-4} v 8" stroke="#9e9b95"/>');text(0,z-.8,lab,14,'#73716b')
 text(20,-14.5,'N',16);out.append(f'<path d="M {X(20)},{Z(-12.7)} V {Z(-14)} l -4,7 m 4,-7 l 4,7" fill="none" stroke="#353b3e" stroke-width="1.5"/>')
 out.append(f'<path d="M {X(-18.4)},{Z(23)} h 80" stroke="#353b3e" stroke-width="3"/>');text(-15.9,22.2,'5 m',14)
 text(8,22.6,'结构与遮挡投影 · 家具详见引擎',14,'#7d7a75')
 out.append('</g></svg>');return '\n'.join(out)
for f in ['f1','f2']:(folder/f'{f}.svg').write_text(plan(f))
first=plan('f1');second=plan('f2')
h='''<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>夜栖旅馆｜双环围合重置</title><style>
*{box-sizing:border-box}body{margin:0;background:#f9f8f7;color:#2c2c2b;font:16px/1.6 system-ui,"Noto Sans CJK SC",sans-serif}main{max-width:1200px;margin:auto;padding:24px}header{display:flex;justify-content:space-between;gap:24px;align-items:start}h1{font-size:30px;line-height:1.3;margin:0 0 8px}p{margin:8px 0}.eyebrow{color:#73716b;letter-spacing:.08em;font-size:14px;margin-bottom:8px}.status{font-size:14px;color:#8a531f;background:#fbebde;border:1px solid #ddba99;padding:8px 12px;flex-shrink:0}.zoom .plan{overflow:auto}.zoom .plan svg{min-width:760px}nav{display:flex;gap:8px;margin:20px 0 12px}button{font:inherit;background:white;border:1px solid #ccc8c1;border-radius:6px;min-height:44px;padding:8px 20px;color:inherit;cursor:pointer}button[aria-selected=true]{background:#2783de;color:#fff;border-color:#2783de}button:focus-visible{outline:3px solid #ca8035;outline-offset:3px}.layout>div,aside{min-width:0}.layout{display:grid;grid-template-columns:minmax(0,1fr) 280px;gap:24px;align-items:start}.plan{background:white;border:1px solid #e6e5e3;border-radius:8px;overflow:hidden}.plan svg{display:block;width:100%;height:auto}.hidden{display:none!important}aside section{padding:16px;background:#fff;border:1px solid #e6e5e3;border-radius:8px;margin-bottom:12px}h2{font-size:19px;margin:0 0 10px}ul{padding-left:20px;margin:8px 0}li{margin:8px 0}.legend{display:grid;grid-template-columns:1fr 1fr;gap:8px;font-size:14px}.key{display:inline-block;width:14px;height:14px;border:1px solid #b6b4af;vertical-align:middle;margin-right:6px}.small{font-size:14px;color:#66645f}.notice{border-left:3px solid #d5803b;padding-left:12px}footer{margin-top:20px;font-size:14px;color:#73716b}a{color:#216cba} @media(max-width:700px){main{padding:16px}h1{font-size:26px}header{display:block}.status{display:inline-block;margin-top:8px}.layout{grid-template-columns:1fr}aside{display:grid;gap:12px}aside section{margin:0}nav{flex-wrap:wrap}.plan{border-radius:4px}.plan svg{min-width:0} } @media(prefers-reduced-motion:reduce){*{scroll-behavior:auto}}
</style><main><header><div><div class="eyebrow">MOTEL / COURTYARD RING · 01</div><h1>夜栖旅馆 · 双环围合重置</h1><p>内环负责住客交通，外廊提供换位与后勤连接。先让建筑成立，再验证交战体验。</p></div><div class="status">收尾版 / 可进入正式任务</div></header><nav role="tablist" aria-label="选择楼层"><button id="t1" role="tab" aria-controls="f1" aria-selected="true" onclick="show(1)">1F · 前台与公共区</button><button id="t2" role="tab" aria-controls="f2" aria-selected="false" onclick="show(2)">2F · 客房与双楼梯</button><button type="button" id="zoom" aria-pressed="false" onclick="zoomPlan()">放大平面图</button></nav><div class="layout"><div><div class="plan" id="f1" role="tabpanel" aria-labelledby="t1">'''+first+'''</div><div class="plan hidden" id="f2" role="tabpanel" aria-labelledby="t2">'''+second+'''</div></div><aside><section><h2>空间基准</h2><p><b>两层 · 16 间客房</b><br>围合外包络 36.8 × 30.8 m<br>庭院 16 × 10 m<br>双环中线宽 2.4 m</p><p class="small">房间编号为本图识别标识。实际语义 ID 稳定；尺寸以 JSON 数据为准。</p></section><section><h2>读图</h2><div class="legend"><span><i class="key" style="background:#dceffc"></i>内环</span><span><i class="key" style="background:#eef3f5"></i>开放外廊</span><span><i class="key" style="background:#f6f0e5"></i>客房</span><span><i class="key" style="background:#f7e7d4"></i>楼梯</span></div><p class="small">蓝线为窗，棕线为门扇扫掠示意；深绿实体为风屏、园墙与棚柱，深绿轮廓为遮棚上方投影。家具未在此叠画。</p></section><section><h2>关键取舍</h2><ul><li>矩形围合，不做难以布置的正圆。</li><li>公共节点串联双环，客房不普遍穿堂。</li><li>两处楼梯，不加跨院天桥。</li></ul></section><section><h2>交付与验收边界</h2><p class="notice">正式角色、四玩法、家具与实体遮挡已接入。长距离护送、任务胜负链与增援已用真实物理验证；最终记录见仓库收尾报告。</p><p class="small">图纸用于空间识别，不替代真人战斗平衡、美术或目标机器性能验收。</p></section></aside></div><footer>图纸由可编辑源与实际生成结构绘制，非 AI 效果图、非 Godot 截图，也不是施工/消防合规图。<a href="https://github.com/JadeeJacson/cqb-villa-breach/pull/68">查看工作分支 PR #68</a></footer></main><script>function zoomPlan(){let b=document.getElementById('zoom'),z=b.getAttribute('aria-pressed')!=='true';b.setAttribute('aria-pressed',String(z));b.textContent=z?'适应页面':'放大平面图';document.body.classList.toggle('zoom',z)}function show(n){for(let i of [1,2]){document.getElementById('f'+i).classList.toggle('hidden',i!==n);document.getElementById('t'+i).setAttribute('aria-selected',String(i===n))}}document.querySelector('nav').addEventListener('keydown',e=>{if(e.key==='ArrowLeft'||e.key==='ArrowRight'){let n=document.getElementById('t1').getAttribute('aria-selected')==='true'?2:1;show(n);document.getElementById('t'+n).focus();e.preventDefault()}})</script></html>'''
(folder/'index.html').write_text(h)
print('Wrote two SVG floor plans and self-contained review HTML')
