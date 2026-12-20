// Usage (from the repo root; needs @gltf-transform/core: npm i --no-save @gltf-transform/core):
//   UAL_GLTF=<Quaternius Universal Animation Library .gltf> CMU_BVH=<CMU BVH data dir> \
//   node scripts/anim/retarget.mjs [out.json]
// Sources: Quaternius UAL (CC0), the glTF "Godot Standard" export; CMU mocap take
// 69_34 in the cgspeed BVH conversion (<dir>/069/69_34.bvh). See CREDITS.md.
// Bakes the locomotion clips into leg-length units the game's IK plays back
// (character.js): per phase sample, the hip joints' centre (sway, height),
// the pelvis / chest / head turns over their rest, and per leg the ankle's
// place, the foot's turn, the toe's bend and the knee's direction.
import {readBVH, readGLTF, THREE} from './animlib.mjs';
import fs from 'node:fs';
const V=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z), Q=()=>new THREE.Quaternion();
const N=32;
const UALF=process.env.UAL_GLTF||'dl/gltf-universal-animation-library/glTF/AnimationLibrary_Godot_Standard.gltf';
const ROLES=['hips','chest','head','thighL','kneeL','ankleL','toeL','thighR','kneeR','ankleR','toeR'];
const UAL={hips:'DEF-hips',chest:'DEF-spine.003',head:'DEF-head',thighL:'DEF-thigh.L',kneeL:'DEF-shin.L',ankleL:'DEF-foot.L',toeL:'DEF-toe.L',thighR:'DEF-thigh.R',kneeR:'DEF-shin.R',ankleR:'DEF-foot.R',toeR:'DEF-toe.R'};
const CMU={hips:'Hips',chest:'Spine1',head:'Head',thighL:'LeftUpLeg',kneeL:'LeftLeg',ankleL:'LeftFoot',toeL:'LeftToeBase',thighR:'RightUpLeg',kneeR:'RightLeg',ankleR:'RightFoot',toeR:'RightToeBase'};
const ual=await readGLTF(UALF);
const remap=(P,M)=>Object.fromEntries(ROLES.map(r=>[r,P[M[r]]]));

function source(spec){
  if(spec.src==='ual'){const c=ual.clip(spec.clip);const fps=120;const n=Math.round(c.dur*fps);const frames=[];
    for(let k=0;k<n;k++)frames.push(remap(c.pose(k*c.dur/n,Object.values(UAL)),UAL));
    const rest=remap(ual.rest(Object.values(UAL)),UAL);return {frames,dt:c.dur/n,rest,loop:true,ground:rest.ankleL.p.y}}
  const b=readBVH(spec.file);const frames=[];for(let f=spec.from;f<=spec.to;f++)frames.push(remap(b.pose(f),CMU));
  const all=[];for(let f=0;f<b.nf;f+=4){const P=b.pose(f);all.push(P.LeftFoot.p.y,P.RightFoot.p.y)}all.sort((a,b)=>a-b);
  return {frames,dt:b.ft,rest:remap(b.rest(),CMU),loop:false,ground:all[Math.floor(all.length*0.03)]}}

const fwdOf=(q)=>V(0,0,1).applyQuaternion(q);
function bake(spec){
  const S=source(spec);const {rest}=S;let F=S.frames;
  const L=(rest.kneeL.p.distanceTo(rest.thighL.p)+rest.ankleL.p.distanceTo(rest.kneeL.p)+rest.kneeR.p.distanceTo(rest.thighR.p)+rest.ankleR.p.distanceTo(rest.kneeR.p))/2;
  const T=F.length*S.dt;
  // face +z: the pelvis's mean heading over the take
  if(!S.loop){let sx=0,sz=0;for(const P of F){const f=fwdOf(P.hips.q.clone().multiply(rest.hips.q.clone().invert()));sx+=f.x;sz+=f.z}
    const yaw=Math.atan2(sx,sz);const R=Q().setFromAxisAngle(V(0,1,0),-yaw);
    F=F.map(P=>Object.fromEntries(ROLES.map(r=>[r,{p:P[r].p.clone().applyQuaternion(R),q:R.clone().multiply(P[r].q)}])));}
  const hc=(P)=>P.thighL.p.clone().add(P.thighR.p).multiplyScalar(0.5);
  // root motion: a straight line fit through the hips over the take
  let vel=V(),mean=V();{const n=F.length;let st=0,stt=0;const sp=V(),stp=V();
    F.forEach((P,k)=>{const t=k*S.dt;const p=hc(P);st+=t;stt+=t*t;sp.add(p);stp.addScaledVector(p,t)});
    if(!S.loop){vel=stp.clone().multiplyScalar(n).sub(sp.clone().multiplyScalar(st)).multiplyScalar(1/(n*stt-st*st));vel.y=0}
    mean=sp.clone().multiplyScalar(1/n).addScaledVector(vel,-st/n);mean.y=0}
  F=F.map((P,k)=>{const off=mean.clone().addScaledVector(vel,k*S.dt);return Object.fromEntries(ROLES.map(r=>[r,{p:P[r].p.clone().sub(off),q:P[r].q}]))});
  // for an in-place loop: the planted foot's way back is the body's way on
  if(S.loop){const vs=[];for(let k=0;k<F.length;k++){const a=F[k],b=F[(k+1)%F.length];for(const s of['L','R']){const o=s==='L'?'R':'L';if(a['toe'+s].p.y<rest['toe'+s].p.y+0.025*L&&a['ankle'+s].p.y<a['ankle'+o].p.y){const d=b['ankle'+s].p.clone().sub(a['ankle'+s].p).multiplyScalar(-1/S.dt);d.y=0;vs.push(d)}}}
    vs.sort((x,y)=>x.length()-y.length());vel=vs.length?vs[Math.floor(vs.length*0.5)]:V();if(vel.length()<0.05*L)vel.set(0,0,0)}
  // the way it goes, exactly ahead (or behind): the take turned to it
  if(vel.length()>1e-6){const nom=spec.nominal??0;const e=Math.atan2(vel.x,vel.z)-nom;const R=Q().setFromAxisAngle(V(0,1,0),-e);
    F=F.map(P=>Object.fromEntries(ROLES.map(r=>[r,{p:P[r].p.clone().applyQuaternion(R),q:R.clone().multiply(P[r].q)}])));vel.applyQuaternion(R)}
  const dir=vel.length()>1e-6?vel.clone().normalize():V(0,0,1);
  // the left foot's landings: furthest along the way it goes
  const along=F.map(P=>P.ankleL.p.dot(dir));const lands=[];
  for(let k=1;k<F.length-1;k++)if(along[k]>=along[k-1]&&along[k]>along[k+1]){let ok=true;for(let j=Math.max(0,k-15);j<Math.min(F.length,k+15);j++)if(along[j]>along[k])ok=false;if(ok)lands.push(k)}
  let k0=0,k1=F.length;
  if(S.loop){if(vel.length()>0){let best=0;for(let k=0;k<F.length;k++)if(along[k]>along[best])best=k;k0=best}k1=k0+F.length}
  else{const mid=F.length/2;let bi=0;for(let i=0;i<lands.length-1;i++)if(Math.abs((lands[i]+lands[i+1])/2-mid)<Math.abs((lands[bi]+lands[bi+1])/2-mid))bi=i;k0=lands[bi];k1=lands[bi+1]}
  const at=(k)=>F[((k%F.length)+F.length)%F.length];
  // feet flat: the planted foot's pitch in this take is the rest's
  const pitch=(a,t)=>{const d=t.clone().sub(a);return Math.atan2(-d.y,Math.hypot(d.x,d.z))};
  const pl=[];for(const P of F)for(const s of['L','R'])if(P['ankle'+s].p.y<S.ground+0.02*L)pl.push(pitch(P['ankle'+s].p,P['toe'+s].p));pl.sort((a,b)=>a-b);
  const corr=S.loop?0:(pl.length?pl[pl.length>>1]:0)-pitch(rest.ankleL.p,rest.toeL.p);
  const inv=(q)=>q.clone().invert();
  const R0={};for(const r of ROLES)R0[r]=rest[r].q.clone();
  for(const s of['L','R'])R0['ankle'+s]=Q().setFromAxisAngle(V(1,0,0),corr).multiply(R0['ankle'+s]);
  const toeRest={L:0,R:0};
  const toeBend=(P,s,r)=>{const f=fwdOf(P['ankle'+s].q.clone().multiply(inv(r['ankle'+s].q))),t=fwdOf(P['toe'+s].q.clone().multiply(inv(r['toe'+s].q)));
    const side=V().crossVectors(V(0,1,0),f).normalize();return Math.atan2(V().crossVectors(f,t).dot(side),f.dot(t))};
  const out={name:spec.name,speed:+(vel.length()/L).toFixed(4),dur:+((k1-k0)*S.dt).toFixed(4),dir:[+dir.x.toFixed(3),+dir.z.toFixed(3)],hip:[],hq:[],cq:[],dq:[],aL:[],fL:[],bL:[],pL:[],aR:[],fR:[],bR:[],pR:[]};
  const lerpPose=(A,B,u)=>Object.fromEntries(ROLES.map(r=>[r,{p:A[r].p.clone().lerp(B[r].p,u),q:A[r].q.clone().slerp(B[r].q,u)}]));
  const samples=[];
  for(let i=0;i<N;i++){const x=k0+(k1-k0)*i/N;const k=Math.floor(x);let P=lerpPose(at(k),at(k+1),x-k);if(spec.reverse)P=null;samples.push(P)}
  if(spec.reverse){for(let i=0;i<N;i++){const x=k0+(k1-k0)*(N-i)/N;const k=Math.floor(x);samples[i]=lerpPose(at(k),at(k+1),x-k)}}
  // reversed, the landings are where the left foot is furthest back: start there
  let S2=samples;if(spec.reverse){const d2=dir.clone().negate();let best=0;S2.forEach((P,i)=>{if(P.ankleL.p.dot(d2)>S2[best].ankleL.p.dot(d2))best=i});S2=[...S2.slice(best),...S2.slice(0,best)];out.dir=[-out.dir[0],-out.dir[1]]}
  const f4=(q)=>[q.x,q.y,q.z,q.w].map(v=>+v.toFixed(4)),f3=(v)=>[v.x,v.y,v.z].map(x=>+x.toFixed(4));
  for(const P of S2){const c=hc(P);out.hip.push(...f3(V(c.x/L,(c.y-S.ground)/L,c.z/L)));
    out.hq.push(...f4(P.hips.q.clone().multiply(inv(R0.hips))));out.cq.push(...f4(P.chest.q.clone().multiply(inv(R0.chest))));out.dq.push(...f4(P.head.q.clone().multiply(inv(R0.head))));
    for(const s of['L','R']){const A=P['ankle'+s].p,Th=P['thigh'+s].p,K=P['knee'+s].p;
      out['a'+s].push(...f3(V(A.x/L,(A.y-S.ground)/L,A.z/L)));
      const fq=P['ankle'+s].q.clone().multiply(inv(R0['ankle'+s]));out['f'+s].push(...f4(fq));
      out['b'+s].push(+(toeBend(P,s,rest)).toFixed(4));
      const u=A.clone().sub(Th).normalize();const p=K.clone().sub(Th);p.addScaledVector(u,-p.dot(u));const ff=fwdOf(fq);ff.y=0;p.addScaledVector(ff.normalize(),0.03*L);p.normalize();out['p'+s].push(...f3(p))}}
  // a stylised bounce, damped: the hips' dips toward their top
  if(spec.bob){let mx=-1e9;for(let i=1;i<out.hip.length;i+=3)mx=Math.max(mx,out.hip[i]);for(let i=1;i<out.hip.length;i+=3)out.hip[i]=+(mx-(mx-out.hip[i])*spec.bob).toFixed(4)}
  // a lift of the hips (the crouch of the library is a deep one; a soldier's is higher)
  if(spec.lift)for(let i=1;i<out.hip.length;i+=3)out.hip[i]=+(out.hip[i]+spec.lift).toFixed(4);
  // loop closure: what the last sample misses of the first, spread over the cycle
  const fixV=(arr,w)=>{const n=arr.length/w;for(let j=0;j<w;j++){const e=arr[j]-arr[(n-1)*w+j]-(arr[w+j]-arr[j]);for(let i=0;i<n;i++)arr[i*w+j]=+(arr[i*w+j]+e*i/n).toFixed(4)}};
  if(!S.loop)for(const k of['hip','aL','aR','bL','bR'])fixV(out[k],k[0]==='b'?1:3);
  if(!S.loop)for(const k of['hq','cq','dq','fL','fR']){const a=out[k];const n=a.length/4;const q0=new THREE.Quaternion(...a.slice(0,4)),qn=new THREE.Quaternion(...a.slice((n-1)*4));const step=new THREE.Quaternion(...a.slice(4,8)).multiply(q0.clone().invert());
    const err=q0.clone().multiply(step.clone().multiply(qn).invert());for(let i=0;i<n;i++){const q=new THREE.Quaternion(...a.slice(i*4,i*4+4));q.premultiply(Q().slerp(err,i/n));a.splice(i*4,4,...f4(q))}}
  if(!S.loop)console.error('  lands',lands,'n',F.length);console.error(spec.name.padEnd(10),'L',L.toFixed(3),'speed L/s',out.speed,'m/s@0.9',(out.speed*0.9).toFixed(2),'dur',out.dur,'dir',out.dir,'corr',(corr*57.3).toFixed(1),'lands',lands.length,'k',k0,k1,'hipH',out.hip[1],'..',Math.min(...out.hip.filter((_,i)=>i%3==1)).toFixed(3));
  return out}

const C=(process.env.CMU_BVH||'dl/cmu/data')+'/';
const specs=[
  {name:'idle',src:'ual',clip:'Idle_Loop'},
  {name:'walk',src:'ual',clip:'Walk_Loop'},
  {name:'jog',src:'ual',clip:'Jog_Fwd_Loop',bob:0.42},
  {name:'cidle',lift:0.1,src:'ual',clip:'Crouch_Idle_Loop'},
  {name:'cwalk',lift:0.1,src:'ual',clip:'Crouch_Fwd_Loop'},
  {name:'back',src:'cmu',file:C+'069/69_34.bvh',from:120,to:520,nominal:Math.PI},
  {name:'jogback',src:'ual',clip:'Jog_Fwd_Loop',reverse:true,bob:0.42},
  {name:'cback',lift:0.1,src:'ual',clip:'Crouch_Fwd_Loop',reverse:true},
];
const clips={};for(const s of specs)clips[s.name]=bake(s);
fs.writeFileSync(process.argv[2]||'template/typhoon-container-terminal/assets/locomotion.json',JSON.stringify({n:N,clips}));
console.error('bytes',fs.statSync(process.argv[2]||'template/typhoon-container-terminal/assets/locomotion.json').size);
