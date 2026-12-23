import json,struct,numpy as np
T={5126:"<f4",5123:"<u2",5125:"<u4",5121:"u1",5120:"i1",5122:"<i2"};C={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT4":16}
def quat(q):
    x,y,z,w=q
    return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
class Glb:
    def __init__(s,p):
        b=open(p,"rb").read(); n=struct.unpack("<I",b[12:16])[0]; s.g=json.loads(b[20:20+n]); m=struct.unpack("<I",b[20+n:24+n])[0]; s.b=b[28+n:28+n+m]; s.walk()
    def acc(s,i):
        a=s.g["accessors"][i]; v=s.g["bufferViews"][a["bufferView"]]; c,t=C[a["type"]],T[a["componentType"]]; z=np.dtype(t).itemsize
        r=np.ndarray((a["count"],c),t,s.b,v.get("byteOffset",0)+a.get("byteOffset",0),(v.get("byteStride") or z*c,z)).copy()
        if a.get("normalized"): r=r.astype("f4")/np.iinfo(np.dtype(t)).max
        return r
    def walk(s):
        s.W={}; s.names={}; s.prims=[]; s.par={}
        def go(i,M):
            nd=s.g["nodes"][i]; L=np.eye(4)
            if "matrix" in nd: L=np.array(nd["matrix"]).reshape(4,4).T
            else:
                L[:3,:3]=quat(nd.get("rotation",[0,0,0,1]))*np.array(nd.get("scale",[1,1,1])); L[:3,3]=nd.get("translation",[0,0,0])
            W=M@L; s.W[i]=W; s.names.setdefault(nd.get("name",str(i)),i)
            if "mesh" in nd:
                for p in s.g["meshes"][nd["mesh"]]["primitives"]: s.prims.append((i,p,nd.get("skin")))
            for c in nd.get("children",[]): s.par[c]=i; go(c,W)
        for r in s.g["scenes"][s.g.get("scene",0)]["nodes"]: go(r,np.eye(4))
