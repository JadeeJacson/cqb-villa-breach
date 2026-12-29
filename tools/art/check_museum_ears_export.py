"""Read native GLBs of both production sizes; check shell invariance, true attachment and open silhouette."""
import argparse
from pathlib import Path
import numpy as np
from check_villa_gallery_export import inspect


def geometry(part):
    attrs=dict(part[1])
    v=np.frombuffer(attrs["POSITION"],"<f4").reshape(-1,3)
    width=len(part[0])//(part[3]*3)
    idx=np.frombuffer(part[0],{1:"u1",2:"<u2",4:"<u4"}[width]).reshape(-1,3)
    return v,idx


def ray_hits(tris,origin,direction):
    # Möller–Trumbore, no face culling; deduplicate hits on shared edges.
    e1=tris[:,1]-tris[:,0];e2=tris[:,2]-tris[:,0]
    h=np.cross(direction,e2);det=np.sum(e1*h,axis=1)
    valid=abs(det)>1e-10;inv=np.zeros_like(det);inv[valid]=1./det[valid]
    delta=origin-tris[:,0];u=inv*np.sum(delta*h,axis=1);q=np.cross(delta,e1)
    v=inv*np.sum(q*direction,axis=1);t=inv*np.sum(e2*q,axis=1)
    return np.unique(np.round(t[valid&(u>=-1e-6)&(v>=-1e-6)&(u+v<=1.000001)&(t>1e-7)],6))


def check(before,after):
    count=0
    def ck(ok,label):
        nonlocal count
        if not ok:raise ValueError(label)
        count+=1
    for stem,height,scale in (("catalog",.58,1.),("exhibit",.40,.8)):
        a=inspect(before/(stem+".glb"));b=inspect(after/(stem+".glb"))
        old,img_a,tex_a,samp_a=a;parts,img_b,tex_b,samp_b=b
        bp,mat=parts["PaintedEarthenware"]
        ck(old["PaintedEarthenware"]==(bp,mat),stem+": ceramic vertices, UV, normal, tangent, indices, transform and material")
        pbr=mat["pbrMetallicRoughness"]
        for name in ["baseColorTexture","metallicRoughnessTexture"]:
            i=pbr[name]["index"];a=tex_a[i];b=tex_b[i]
            ck(img_a[a["source"]]==img_b[b["source"]] and samp_a[a["sampler"]]==samp_b[b["sampler"]],
               stem+": painted body source image or filtering changed")
        ck(len(img_a)==5 and len(img_b)==2 and len(parts)==3 and
           all(material==mat for _,material in parts.values()),stem+": no extra material or image")
        p,idx=geometry(bp);shell=p[idx]
        for name,side in (("DrawnEarLeft",-1),("DrawnEarRight",1)):
            part,_=parts[name];pos,ids=geometry(part);tri=pos[ids]
            ck(part[-1]==128 and len(pos)>0 and (pos[:,0]*side>0).all(),stem+" correct manufactured side")
            # Identify cap fans from duplicate center vertex frequency and authored
            # anchor positions, independent of triangle ordering or vertex IDs.
            rounded=np.round(pos,6);points,uses=np.unique(rounded,axis=0,return_counts=True)
            checks=[]
            for y in (.928,.460):
                center=points[(abs(points[:,1]-y*height)<2e-6)&(abs(points[:,2])<1e-6)]
                cx=.077 if y>.7 else .135
                center=center[abs(center[:,0]*side-cx*scale)<2e-6]
                ck(len(center)==1,stem+" distinct foot center")
                fan=tri[(np.linalg.norm(tri-center[0],axis=2)<2.5e-6).any(axis=1)]
                ck(len(fan)==8,stem+" closed cap fan")
                cap=np.unique(np.round(fan.reshape(-1,3),6),axis=0)
                for q in cap:
                    r=np.linalg.norm(q[[0,2]]);direction=np.array([q[0]/r,0,q[2]/r])
                    hits=ray_hits(shell,np.array([0,q[1],0]),direction)
                    checks.append(len(hits)==2 and hits[0]-.0001<r<hits[1]+.0001)
            ck(all(checks),stem+name+": attachment feet must stay inside the real ceramic wall, not in the empty cavity")
            combined=np.concatenate([shell,tri],axis=0)
            for y in [.66,.72,.78]:
                hits=ray_hits(combined,np.array([side*.143*scale,height*y,-.25]),np.array([0.,0.,1.]))
                ck(not len(hits),stem+name+": unobstructed gap through curved ear")
        ck(sum(part[3] for part,_ in parts.values())==1152,stem+": total budget")
    print(f"[MUSEUM-EAR-EXPORT] checks={count} failed=0")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument("before",type=Path);parser.add_argument("after",type=Path)
    args=parser.parse_args();check(args.before,args.after)
