"""Prepare original recolors from the verified E9 CC0 material set.
Source WebPs are preserved; derived albedos use source luminance, no new copyright.
"""
import argparse,hashlib,io,json,zipfile
from pathlib import Path
import numpy as np
from PIL import Image
SOURCE={
 "stone":("Plaster001","1c7e32d74e1fdde06de278d4b8107d17111ebd6dfd13876ddc4578d9f1151db5","128518d34356467d4c6c788551f7a9da51962e817a8ce33b1c4049839dbe3361",(.024,.033,.044),.55),
 "bronze":("Metal010","f97baeea89dbdef204fa37e4f6869be159d5c61950011b414e67f071116a69db","f7595201bcee1d337004d0b0c9a36f23c1d66673652dfe46d8094aa98f92649b",(.42,.215,.065),.55),
 "felt":("Fabric082A","fe3ee2fbf3814f252b236ba07cee0ceee6b1b4816c7357015acf8a33928aebcd","17b4a0e7b25d2d84c8f4f961e8b18955e0e74dfe0c9579b9b37e05ad17ce3d61",(.026,.023,.018),.65)
}
def sha(data):return hashlib.sha256(data).hexdigest()
def from_srgb(x):return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def to_srgb(x):return np.where(x<=.0031308,12.92*x,1.055*x**(1/2.4)-.055)
def save(im,path):
    im.save(path,format="PNG",compress_level=8)
    return {"sha256":sha(path.read_bytes()),"bytes":path.stat().st_size,"size":list(im.size)}
def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument("--e9",type=Path,required=True);parser.add_argument("--out",type=Path,required=True);args=parser.parse_args()
    args.out.mkdir(parents=True,exist_ok=True);records={}
    with zipfile.ZipFile(args.e9) as archive:
        for name,(src,albedo_sha,normal_sha,target,contrast) in SOURCE.items():
            original=[]
            for kind,digest in (("albedo",albedo_sha),("normal",normal_sha)):
                b=archive.read(f"artifacts/finish_collection/images/{digest}.webp")
                if sha(b)!=digest:raise ValueError("wrong E9 texture "+name)
                original.append(Image.open(io.BytesIO(b)).convert("RGB"))
            # Only luminance is retained, no false claim that the tinted result
            # is a scan of bronze or graphite. 512px is suitable for this sample.
            color=np.asarray(original[0].resize((512,512),Image.Resampling.LANCZOS),dtype=np.float32)/255
            linear=from_srgb(color)
            luma=np.sum(linear*np.array([.2126,.7152,.0722]),axis=-1)
            ratio=np.clip((luma/max(float(luma.mean()),1e-6))**contrast,.40,1.65)
            derived=np.clip(ratio[:,:,None]*np.array(target)[None,None,:],0,1)
            out=Image.fromarray(np.rint(to_srgb(derived)*255).astype(np.uint8),"RGB")
            normal=original[1].resize((512,512),Image.Resampling.LANCZOS)
            records[name]={"source":src,"license":"ambientCG CC0; E9 recorded source","original_albedo_sha256":albedo_sha,"original_normal_sha256":normal_sha,"target_linear":target,"contrast":contrast,"albedo":save(out,args.out/f"{name}-albedo.png"),"normal":save(normal,args.out/f"{name}-normal.png")}
    (args.out/"texture-manifest.json").write_text(json.dumps(records,indent=2)+"\n")
if __name__=="__main__":main()
