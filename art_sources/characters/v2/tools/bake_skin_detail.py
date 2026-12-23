"""Author two neutral, dye-free skin microdetail maps, only for this UV layout.

Offline Python/Pillow; no additional runtime scripts, lights, geometry or random
numbers. The head and its UVs are read, not rewritten. Run separately from export:
python bake_skin_detail.py path/to/parts/00_Skin_HeadNeck.gltf path/to/output
"""
from pathlib import Path
import argparse, hashlib, math, random
from PIL import Image
from fit_eyebrows import TextGltf

from skin_detail import signature, EXPECTED_GEOMETRY

def zone(pos):
    x,y,z=pos
    def oval(u,v,rx,ry):
        return math.exp(-((abs(x)-u)/rx)**2-((y-v)/ry)**2)
    # Smooth, purely art-directed transitions in the original model's bind space.
    front=min(1,max(0,(-z-.084)/.053));front=front*front*(3-2*front)
    brow=oval(0,1.721,.066,.038);bridge=oval(0,1.650,.020,.042)
    cheek=oval(.057,1.632,.025,.025);chin=oval(0,1.570,.031,.017)
    return .655+front*(.038*cheek-.126*brow-.159*bridge-.044*chin)

def roughness_map(g,p,n=512):
    pos=g.read(p['attributes']['POSITION']);uv=g.read(p['attributes']['TEXCOORD_0'])
    idx=[v[0] for v in g.read(p['indices'])];tone=[zone(pt) for pt in pos]
    values=bytearray([round(.655*255)])*(n*n);mask=bytearray(n*n)
    points=[(u*n-.5,v*n-.5) for u,v in uv]
    for i in range(0,len(idx),3):
        a,b,c=idx[i:i+3];(x,y),(u,v),(s,t)=points[a],points[b],points[c]
        u-=x;v-=y;s-=x;t-=y;det=u*t-v*s
        if abs(det)<1e-10:continue
        for row in range(max(0,math.ceil(y+min(0,v,t))),min(n-1,math.floor(y+max(0,v,t)))+1):
            for col in range(max(0,math.ceil(x+min(0,u,s))),min(n-1,math.floor(x+max(0,u,s)))+1):
                k=((col-x)*t-(row-y)*s)/det;j=(u*(row-y)-v*(col-x))/det
                if k<-.000001 or j<-.000001 or k+j>1.000001:continue
                at=row*n+col;val=tone[a]+k*(tone[b]-tone[a])+j*(tone[c]-tone[a])
                values[at]=round(255*val);mask[at]=255
    # Extend nearest island texels into padding for filtering/mips; no black seams.
    for _ in range(8):
        new=bytearray(mask);new_values=bytearray(values)
        for y in range(1,n-1):
            for x in range(1,n-1):
                at=y*n+x
                if mask[at]:continue
                neighbours=[values[i] for i in (at-1,at+1,at-n,at+n) if mask[i]]
                if neighbours:new[at]=255;new_values[at]=round(sum(neighbours)/len(neighbours))
        mask=new;values=new_values
    # glTF linear packed data: metallic B=0; green=roughness, red unused white.
    scalar=Image.frombytes('L',(n,n),bytes(values))
    return Image.merge('RGB',(Image.new('L',(n,n),255),scalar,Image.new('L',(n,n),0)))

def normal_map(tile=256,repeats=8):
    if tile%8:raise ValueError('tile must be a multiple of eight')
    rng=random.Random(230617);height=[0.]*(tile*tile)
    # Low-relief, irregular neighbouring pores. Use periodic coordinates at every
    # scale; smooth derivatives, not independent noise in R/G or glinting white dots.
    for y in range(0,tile,8):
        for x in range(0,tile,8):
            cx=x+rng.uniform(.7,7.3);cy=y+rng.uniform(.7,7.3)
            sx=rng.uniform(1.05,1.85);sy=sx*rng.uniform(.76,1.26);depth=rng.uniform(.24,.68)
            for j in range(math.floor(cy-4*sy),math.ceil(cy+4*sy)+1):
                for i in range(math.floor(cx-4*sx),math.ceil(cx+4*sx)+1):
                    r=((i-cx)/sx)**2+((j-cy)/sy)**2
                    height[(j%tile)*tile+i%tile]-=depth*math.exp(-.5*r)
    data=bytearray()
    for y in range(tile):
        for x in range(tile):
            nx=(height[y*tile+(x-1)%tile]-height[y*tile+(x+1)%tile])*.5
            # Raster rows increase downward; glTF/Godot normal green is Y+.
            ny=(height[((y+1)%tile)*tile+x]-height[((y-1)%tile)*tile+x])*.5
            mag=math.sqrt(1+nx*nx+ny*ny)
            data.extend(round(127.5*(1+i/mag)) for i in (nx,ny,1.))
    patch=Image.frombytes('RGB',(tile,tile),bytes(data)).resize((128,128),Image.Resampling.LANCZOS)
    # Filtering three encoded channels does not preserve length. Re-normalize
    # before storing so a linear normal sampler sees valid unit vectors.
    filtered=iter(patch.tobytes());renormalized=bytearray()
    for rgb in zip(filtered,filtered,filtered):
        xyz=[v/127.5-1 for v in rgb];length=math.sqrt(sum(v*v for v in xyz))
        renormalized.extend(round(127.5*(1+v/length)) for v in xyz)
    patch=Image.frombytes('RGB',patch.size,bytes(renormalized))
    step=patch.width;out=Image.new('RGB',(step*repeats,)*2)
    for y in range(repeats):
        for x in range(repeats):out.paste(patch,(step*x,step*y))
    return out

def bake(head,output):
    g=TextGltf(head);p=g.primitive('Skin_PBR')
    if signature(g,p)!=EXPECTED_GEOMETRY:raise ValueError('Neutral head surface or UV changed: review art mask before regenerating')
    output.mkdir(parents=True,exist_ok=True)
    for name,im in [('neutral_skin_normal',normal_map()),('neutral_skin_mr',roughness_map(g,p))]:
        dest=output/(name+'.png');im.save(dest,compress_level=9)
        print(dest.name,im.size,dest.stat().st_size,hashlib.sha256(dest.read_bytes()).hexdigest())

if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('head',type=Path);ap.add_argument('output',type=Path)
    args=ap.parse_args();bake(args.head,args.output)
