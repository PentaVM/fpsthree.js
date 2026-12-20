// Readers for the source clips: a BVH (CMU mocap) and a glTF (Quaternius UAL),
// each giving per frame the world place and rotation of the joints we need,
// in a frame y up (metres not needed: everything is measured in leg lengths).
import * as THREE from 'three';
import fs from 'node:fs';
import {NodeIO} from '@gltf-transform/core';
export {THREE};
const V=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);

export function readBVH(file){
  const txt=fs.readFileSync(file,'utf8');const tok=txt.split(/\s+/).filter(Boolean);let i=0;
  const joints=[];const stack=[];let cur=null;
  while(i<tok.length){const t=tok[i++];
    if(t==='ROOT'||t==='JOINT'){const j={name:tok[i++],parent:cur,off:V(),ch:[],kids:[]};if(cur)cur.kids.push(j);joints.push(j);stack.push(j);cur=j}
    else if(t==='End'){i++;// Site
      let depth=0;while(true){const u=tok[i++];if(u==='{')depth++;else if(u==='}'){depth--;if(depth===0)break}}}
    else if(t==='OFFSET'){cur.off.set(+tok[i++],+tok[i++],+tok[i++])}
    else if(t==='CHANNELS'){const n=+tok[i++];for(let k=0;k<n;k++)cur.ch.push(tok[i++])}
    else if(t==='}'){stack.pop();cur=stack[stack.length-1]||null}
    else if(t==='MOTION')break}
  i++;const nf=+tok[i++];i+=2;const ft=+tok[i++];
  const nc=joints.reduce((a,j)=>a+j.ch.length,0);const data=new Float32Array(nf*nc);for(let k=0;k<nf*nc;k++)data[k]=+tok[i++];
  const byName=Object.fromEntries(joints.map(j=>[j.name,j]));
  const D2R=Math.PI/180;
  function pose(f){const out={};let c=f*nc;const qa=new THREE.Quaternion();
    for(const j of joints){const p=j.off.clone();const q=new THREE.Quaternion();
      for(const n of j.ch){const v=data[c++];if(n==='Xposition')p.x+=v;else if(n==='Yposition')p.y+=v;else if(n==='Zposition')p.z+=v;
        else{const ax=n[0]==='X'?V(1,0,0):n[0]==='Y'?V(0,1,0):V(0,0,1);q.multiply(qa.setFromAxisAngle(ax,v*D2R))}}
      if(j.parent){const P=out[j.parent.name];out[j.name]={p:p.applyQuaternion(P.q).add(P.p),q:P.q.clone().multiply(q)}}
      else out[j.name]={p,q}}
    return out}
  function rest(){const out={};for(const j of joints){if(j.parent){const P=out[j.parent.name];out[j.name]={p:j.off.clone().add(P.p),q:new THREE.Quaternion()}}else out[j.name]={p:V(),q:new THREE.Quaternion()}}return out}
  return {nf,ft,pose,rest,byName};
}

export async function readGLTF(file){
  const io=new NodeIO();const d=await io.read(file);const r=d.getRoot();
  const nodes=r.listNodes();const byName=Object.fromEntries(nodes.map(n=>[n.getName(),n]));
  const parent=new Map();for(const n of nodes)for(const c of n.listChildren())parent.set(c,n);
  const anims=Object.fromEntries(r.listAnimations().map(a=>[a.getName(),a]));
  function sampler(s,t){const inp=s.getInput().getArray(),out=s.getOutput().getArray(),w=s.getOutput().getElementSize();
    let k=0;while(k<inp.length-1&&inp[k+1]<=t)k++;
    if(s.getInterpolation()==='STEP'||k>=inp.length-1)return Array.from(out.slice(k*w,k*w+w));
    const u=(t-inp[k])/(inp[k+1]-inp[k]);const a=out.slice(k*w,k*w+w),b=out.slice((k+1)*w,(k+2)*w);
    if(w===4){const qa=new THREE.Quaternion(...a),qb=new THREE.Quaternion(...b);qa.slerp(qb,u);return [qa.x,qa.y,qa.z,qa.w]}
    return Array.from(a,(v,i)=>v+(b[i]-v)*u)}
  function clip(name){const a=anims[name];const ch=new Map();let dur=0;
    for(const c of a.listChannels()){const n=c.getTargetNode();if(!ch.has(n))ch.set(n,{});ch.get(n)[c.getTargetPath()]=c.getSampler();dur=Math.max(dur,c.getSampler().getInput().getMax([])[0])}
    function pose(t,want){const loc=new Map();const world=new Map();
      const L=(n)=>{if(loc.has(n))return loc.get(n);const c=ch.get(n)||{};
        const T=c.translation?sampler(c.translation,t):n.getTranslation();const R=c.rotation?sampler(c.rotation,t):n.getRotation();const S=c.scale?sampler(c.scale,t):n.getScale();
        const m=new THREE.Matrix4().compose(V(...T),new THREE.Quaternion(...R),V(...S));loc.set(n,m);return m};
      const W=(n)=>{if(world.has(n))return world.get(n);const p=parent.get(n);const m=p?W(p).clone().multiply(L(n)):L(n).clone();world.set(n,m);return m};
      const out={};for(const nm of want){const m=W(byName[nm]);const p=V(),q=new THREE.Quaternion(),s=V();m.decompose(p,q,s);out[nm]={p,q}}return out}
    return {dur,pose}}
  function rest(want){const out={};for(const nm of want){const m=byName[nm].getWorldMatrix();const p=V(),q=new THREE.Quaternion(),s=V();new THREE.Matrix4().fromArray(m).decompose(p,q,s);out[nm]={p,q}}return out}
  return {clip,rest,names:Object.keys(anims)};
}
