"""Independent inspection of the three gallery rig GLBs and their native environment snapshots."""
import argparse
import json
import struct
from pathlib import Path
import numpy as np

def glb(path):
    raw=path.read_bytes()
    if raw[:4]!=b'glTF' or struct.unpack_from("<I",raw,8)[0]!=len(raw):raise ValueError("incomplete GLB")
    size=struct.unpack_from('<I',raw,12)[0];return json.loads(raw[20:20+size]),raw[28+size:]
def facing(quat):
    x,y,z,w=quat;return np.array([-2*(x*z+y*w),-2*(y*z-x*w),-(1-2*x*x-2*y*y)])
def srgb(c):return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def run(root,baseline):
    log=json.loads((root/'studio.json').read_bytes());modes=log['modes'];checks=0
    def ck(cond,label):
        nonlocal checks
        checks+=1
        if not cond:raise AssertionError(label)
    if baseline:ck(modes[0]==json.loads(baseline.read_bytes()),"all pre-feature studio values exactly unchanged at default")
    ck(len(modes)==3 and log['size'][:2]==[1280,720],"three actual logical-viewport snapshots")
    figure,_=glb(root/'figure.glb')
    ck(len(figure['meshes'])==9 and len(figure.get('images',[]))>=12 and not figure.get('animations'),"one actual nine-part neutral posed figure, not regenerated per look")
    full,_=glb(root/'full-camera.glb');original,_=glb(root/'original.glb')
    cn=lambda doc:next(n for n in doc['nodes'] if n.get('name')=='PortraitLens')
    ck(abs(np.rad2deg(full['cameras'][0]['perspective']['yfov'])-40)<.0001 and cn(full)['translation']!=cn(original)['translation'],"actual 40° full camera distinct from face framing")
    buf0=glb(root/'original.glb')[1];light_dirs=[]
    for i,name in enumerate(['original','window','side']):
        doc,binary=glb(root/(name+'.glb'));m=modes[i]
        lamps=doc['extensions']['KHR_lights_punctual']['lights'];nodes=[n for n in doc['nodes'] if 'KHR_lights_punctual' in n.get('extensions',{})]
        ck(len(lamps)==len(nodes)==3 and [r['type'] for r in lamps]==['directional','point','point'],"three actual scene lamps, no new lights")
        ck(doc['cameras']==original['cameras'] and cn(doc)==cn(original) and abs(np.rad2deg(doc['cameras'][0]['perspective']['yfov'])-32)<.00001,"unchanged real face lens and orientation")
        ck(len(doc['meshes'])==1 and doc['meshes']==original['meshes'] and doc['materials']==original['materials'] and binary==buf0,"exact same native studio backdrop positions, normals and material")
        for n,source,row in zip(nodes,m['lights'],lamps):
            ck(np.allclose(source['origin'],n.get('translation',[0,0,0]),atol=1e-6) and np.allclose(source['forward'],facing(n.get('rotation',[0,0,0,1])),atol=1e-6),"native lamp position and direction encoded in glTF")
            ck(abs(row['intensity']-source['energy'])<1e-6 and np.allclose(row['color'],srgb(np.array(source['color'])),atol=.000003),"actual lamp intensity and sRGB→linear color")
            if row['type']=='point':ck(abs(row['range']-source['range'])<1e-6 and not source['shadows'],"unchanged fill range and no new shadow pass")
        ck(m['background']==modes[0]['background'] and m['exposure']==modes[0]['exposure']==1 and m['lights'][0]['shadows'],"constant background/exposure/primary shadow")
        light_dirs.append(m['lights'][0]['forward'])
    angles=[np.degrees(np.arccos(np.clip(np.dot(light_dirs[a],light_dirs[b]),-1,1))) for a,b in [(0,1),(0,2),(1,2)]]
    ck(33<angles[0]<39 and 35<angles[1]<44 and 72<angles[2]<86,"three visibly distinct real key directions")
    print("Studio key separation (neutral/window, neutral/side, window/side):",*[round(v,3) for v in angles])
    print(f"[STUDIO-GLB] checks={checks} failed=0")
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('directory',type=Path);p.add_argument('--baseline',type=Path)
    a=p.parse_args();run(a.directory,a.baseline)
