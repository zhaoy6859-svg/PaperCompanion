'use strict';
// A kinetic paper sculpture. The individual quills rotate on two wing spars.
function flight(holder,still){
 const T=THREE,pi=Math.PI,sin=Math.sin,cos=Math.cos;
 const view=new T.WebGLRenderer({alpha:true,antialias:true,powerPreference:'low-power'});
 const scene=new T.Scene(),cam=new T.PerspectiveCamera(34,1,.1,55);
 cam.position.set(0,.24,10);cam.lookAt(0,-.05,0);
 holder.append(view.domElement);
 function group(parent){const g=new T.Group;parent.add(g);return g}
 function mat(color,metal=.08,rough=.48){return new T.MeshStandardMaterial({color,metalness:metal,roughness:rough,side:T.DoubleSide,flatShading:true})}
 function mesh(parent,geo,material,x=0,y=0,z=0){const m=new T.Mesh(geo,material);m.position.set(x,y,z);parent.add(m);return m}
 function facet(parent,material,...vertices){
  const g=new T.BufferGeometry;g.setAttribute('position',new T.Float32BufferAttribute(vertices.flat(),3));g.computeVertexNormals();return mesh(parent,g,material)
 }
 const gold=mat(0xffc76b,.53,.29),sand=mat(0xe1b277),ivory=mat(0xfff5dc),pearl=mat(0xb9dedc),jade=mat(0x5fa5a3);
 const glow=new T.MeshBasicMaterial({color:0xffdf98});
 scene.add(new T.HemisphereLight(0xfff8ef,0x5d9dae,1.65));
 for(const [x,y,z,c,i] of [[4,6,4,0xffdfaa,2.4],[-4,2,-3,0xffe9b2,3],[-2,-2,3,0x94e4ff,.63]]){
  const l=new T.DirectionalLight(c,i);l.position.set(x,y,z);scene.add(l)
 }
 const world=group(scene),dial=group(world);dial.position.set(0,.26,-1.7);
 function ring(p,r,w,m){return mesh(p,new T.TorusGeometry(r,w,6,180),m)}
 const line=new T.MeshBasicMaterial({color:0xffce78,transparent:true,opacity:.55});
 ring(dial,2.23,.006,line);ring(dial,2.16,.003,line);ring(dial,1.68,.004,line);
 const ticks=[];
 for(let i=0;i<120;i++){
  const u=i*pi/60,r=i%10===0?2.01:i%5===0?2.06:2.12;
  ticks.push(r*cos(u),r*sin(u),0,2.16*cos(u),2.16*sin(u),0);
  if(i%10===0)mesh(dial,new T.OctahedronGeometry(.04),glow,2.23*cos(u),2.23*sin(u),0)
 }
 const marks=new T.BufferGeometry;marks.setAttribute('position',new T.Float32BufferAttribute(ticks,3));
 dial.add(new T.LineSegments(marks,new T.LineBasicMaterial({color:0xfedb9c,transparent:true,opacity:.62})));
 const orbit=group(world);orbit.position.y=.23;
 ring(orbit,2.21,.009,gold);
 mesh(orbit,new T.SphereGeometry(.068,24,16),gold,2.21);
 mesh(orbit,new T.SphereGeometry(.033,16,12),glow,-2.21);
 const spark=group(world);
 for(let i=0;i<25;i++){
  const a=i*2.4,r=1.4+(i%7)*.22;
  const s=mesh(spark,new T.OctahedronGeometry(.009+(i%4)*.006),glow,cos(a)*r,sin(a)*r+.24,-.75);
  s.scale.y=i%3?1:3
 }
 const bird=group(world),wings=[];
 // Narrow triangular folds form the chest, trailing streamers, arched neck and beak.
 const tail=[-1.06,-.31,0],chest=[.59,-.08,0],breast=[.17,-.42,0],back=[.09,.19,0];
 for(const side of [-1,1]){
  const keel=[-.04,-.09,side*.27],n=[.51,.13,.105*side],head=[.97,.68,.06*side];
  facet(bird,ivory,tail,keel,back);facet(bird,pearl,tail,keel,breast);
  facet(bird,sand,keel,chest,breast);facet(bird,ivory,back,keel,n);
  facet(bird,pearl,n,keel,chest);
  facet(bird,ivory,chest,n,head);facet(bird,sand,chest,head,[1.07,.51,0]);
  facet(bird,ivory,head,[1.07,.51,0],[1.2,.61,0]);facet(bird,gold,[1.07,.51,0],[1.2,.61,0],[1.61,.49,0]);
  mesh(bird,new T.SphereGeometry(.022,10,8),mat(0x102a35),1.033,.598,side*.052);
  for(let j=0;j<4;j++){
   const a=[-.24,-.14,.06*side],b=[-1.93+j*.14,-.88+j*.22,side*(.1+j*.16)],c=[-1.29,-.49+j*.13,side*(.23+j*.16)];
   facet(bird,[gold,jade,pearl,ivory][j],a,b,c);
   facet(bird,[sand,pearl,ivory,gold][j],a,b,[c[0],c[1]-.07,c[2]-.11*side])
  }
  const spar=group(bird);spar.position.set(.14,.06,side*.12);
  const feathers=[];
  for(let j=0;j<15;j++){
   const t=j/14,quill=group(spar),len=1.05+1.12*sin((.12+t*.8)*pi)+.21*t;
   quill.position.set(-.68+.85*t,.01*j,0);
   const root=[0,0,0],tip=[0,.18,len*side],bend=[0,.155,len*.64*side];
   const left=[-.126,.085,len*.66*side],right=[.126,.065,len*.66*side];
   const top=j%5===0?gold:t<.23?jade:ivory,under=j%5===0?sand:t<.23?pearl:mat(0xb9d9d4);
   facet(quill,top,root,bend,left);facet(quill,top,left,bend,tip);
   facet(quill,under,root,right,bend);facet(quill,under,bend,right,tip);
   feathers.push(quill)
  }
  wings.push({spar,feathers,side})
 }
 // Distant folded ridges, in layers with changing parallax.
 for(let i=0;i<5;i++){
  const g=new T.BufferGeometry,pts=[],idx=[];
  for(let k=0;k<=158;k++){
   const x=k*.12-9.48,y=-1.28-i*.29+.33*sin(x*1.55+i*1.9)+.13*cos(x*3.4+i)+.07*sin(x*9+i)+.025*sin(x*22)+.085*Math.min(28,x*x);
   pts.push(x,y,-3+i*.64,x,-4,-3+i*.64+.42);
   const n=k*2;if(k)idx.push(n-2,n-1,n,n,n-1,n+1)
  }
  g.setAttribute('position',new T.Float32BufferAttribute(pts,3));g.setIndex(idx);
  const m=new T.MeshBasicMaterial({color:[0x90b3a2,0x5a978c,0x377674,0x1b5158,0x0a2d3c][i],transparent:true,opacity:.68,side:T.DoubleSide});
  mesh(world,g,m)
 }
 const dust=[];
 for(let i=0;i<620;i++)dust.push((Math.random()-.5)*16,(Math.random()-.5)*10,-Math.random()*6);
 const field=new T.BufferGeometry;field.setAttribute('position',new T.Float32BufferAttribute(dust,3));
 const stars=new T.Points(field,new T.PointsMaterial({size:.015,color:0xffe6ac,transparent:true,opacity:.68}));scene.add(stars);
 let angle=0,drag=null,tilt=0,start=performance.now(),prev=0;
 function render(t){
  const unfold=1-Math.pow(Math.max(0,1-t/1.7),3);
  world.rotation.y=.085*sin(t*.43)+tilt;world.rotation.x=.024*cos(t*.6);
  bird.position.y=.16+.108*sin(t*1.5)-.68*(1-unfold);
  bird.rotation.set(.19+.11*sin(t),-.55+angle+1.52*(1-unfold)+.21*sin(t*.57),.17+.055*sin(t*1.5));
  bird.scale.setScalar(.68+.29*unfold);bird.position.x=.12;
  for(const {spar,side,feathers} of wings){
   spar.rotation.x=-side*(.76+.28*sin(t*1.5)+.52*(1-unfold));
   feathers.forEach((q,i)=>{
    q.rotation.y=side*(-1.38+unfold*(.26+i*.095));
    q.rotation.x=side*.075*sin(t*1.5-i*.19);q.rotation.z=side*.11
   })
  }
  dial.rotation.z=t*.037+unfold*.64;dial.scale.setScalar(.66+.34*unfold);
  orbit.rotation.set(1.27+.14*sin(t*.43),.3+tilt,.4+t*.36);
  spark.rotation.z=-.066*t;stars.rotation.z=t*.017;
  view.render(scene,cam)
 }
 const cv=view.domElement;
 cv.onpointerdown=e=>{drag=[e.clientX,angle];cv.setPointerCapture(e.pointerId)};
 cv.onpointermove=e=>{if(drag)angle=drag[1]+(e.clientX-drag[0])*.013;else if(!still)tilt=(e.offsetX/cv.clientWidth-.5)*.18;if(still)render(3)};
 cv.onlostpointercapture=()=>drag=null;
 const size=()=>{const w=holder.clientWidth,h=holder.clientHeight;view.setPixelRatio(Math.min(2,devicePixelRatio));view.setSize(w,h,false);cam.aspect=w/h;cam.updateProjectionMatrix();render(still?3:(performance.now()-start)/1000)};
 size();new ResizeObserver(size).observe(holder);
 function loop(ms){
  requestAnimationFrame(loop);if(document.hidden||ms-prev<32)return;
  prev=ms;render(Math.max(0,ms-start)/1000)
 }
 if(!still){requestAnimationFrame(loop);setTimeout(()=>{if(!prev)render(3)},1800)}
}
