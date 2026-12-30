"""Small reader for Godot review GLBs with one original primitive per named material."""
import hashlib
import json
import struct
import numpy as np

class MaterialGLB:
    def __init__(self,path):
        raw=path.read_bytes()
        if raw[:4]!=b"glTF" or struct.unpack_from("<I",raw,8)[0]!=len(raw):raise ValueError("not a full GLB")
        n=struct.unpack_from("<I",raw,12)[0];self.doc=json.loads(raw[20:20+n]);self.buf=raw[28+n:]
        self.parts={self.doc["materials"][p["material"]]["name"]:p for mesh in self.doc["meshes"] for p in mesh["primitives"]}
    def arr(self,i):
        a=self.doc["accessors"][i];v=self.doc["bufferViews"][a["bufferView"]]
        dt=np.dtype({5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[a["componentType"]]);k={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        return np.ndarray((a["count"],k),dt,self.buf,a.get("byteOffset",0)+v.get("byteOffset",0),(v.get("byteStride",k*dt.itemsize),dt.itemsize)).copy()
    def attr(self,mat,a):return self.arr(self.parts[mat]["attributes"][a]).astype(float)
    def images(self):
        result=[]
        for im in self.doc["images"]:
            v=self.doc["bufferViews"][im["bufferView"]];off=v.get("byteOffset",0)
            result.append(hashlib.sha256(self.buf[off:off+v["byteLength"]]).hexdigest())
        return result

