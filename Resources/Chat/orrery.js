'use strict';
// Brass armillary instrument, engraved horizon, revolving celestial meridian and map.
const instrument=(()=>{
 let instance;
 function create(){
  const T=THREE,pi=Math.PI,tau=2*pi;
  const view=new T.WebGLRenderer({alpha:true,antialias:true,powerPreference:'low-power'});
  const cv=view.domElement,scene=new T.Scene(),camera=new T.OrthographicCamera(-2,2,2,-2,.1,30);
  camera.position.set(0,1.65,8);camera.lookAt(0,-.27,0);
  const group=parent=>{const g=new T.Group();parent.add(g);return g};
  const rig=group(scene),axis=group(rig),orbit=group(rig);
  axis.rotation.z=-.38;
  function mesh(parent,geometry,material,x=0,y=0,z=0){
   const m=new T.Mesh(geometry,material);m.position.set(x,y,z);parent.add(m);return m
  }
  const metal=(color,specular=0xffeed0)=>new T.MeshPhongMaterial({color,specular,shininess:48});
  const brass=metal(0xc28c44),light=metal(0xf2ce85),bronze=metal(0x88512a),enamel=metal(0x244449,0x999b94);
  function lathe(points,material){return mesh(rig,new T.LatheGeometry(points.map(v=>new T.Vector2(...v)),100),material)}
  lathe([[0,-1.99],[.8,-1.99],[.84,-1.95],[.83,-1.92],[.77,-1.88],[.74,-1.78],[.65,-1.76],[0,-1.76]],enamel);
  lathe([[.83,-1.94],[.86,-1.92],[.86,-1.89],[.8,-1.87],[.78,-1.85]],brass);
  lathe([[.76,-1.81],[.76,-1.78],[.7,-1.74],[.47,-1.72],[.41,-1.69],[.29,-1.68],[.2,-1.64],[.135,-1.52],[.12,-1.36],[.18,-1.32],[0,-1.3]],brass);
  const ring=(parent,r,w,mat)=>mesh(parent,new T.TorusGeometry(r,w,12,160),mat);
  for(const [y,r] of [[-1.84,.77],[-1.75,.68],[-1.68,.38],[-1.58,.17],[-1.41,.145]]){
   const hoop=ring(rig,r,.019,light);hoop.rotation.x=pi/2;hoop.position.y=y;
  }
  const ball=(parent,r,mat,x,y,z)=>mesh(parent,new T.SphereGeometry(r,40,28),mat,x,y,z);
  const meridian=group(rig);meridian.rotation.y=.38;
  ring(meridian,1.354,.047,brass);ring(meridian,1.403,.012,light);ring(meridian,1.306,.009,bronze);
  ring(axis,1.175,.02,light).rotation.y=-.89;
  mesh(axis,new T.CylinderGeometry(.023,.023,3.03,16),brass);
  for(let sign of [-1,1]){
   ball(axis,.074,light,0,sign*1.37,0);
   ball(axis,.04,brass,0,sign*1.525,0);
   mesh(axis,new T.CylinderGeometry(.082,.082,.085,32),bronze,0,sign*1.24,0)
  }
  const disc=group(rig);disc.rotation.z=.14;disc.rotation.x=pi/2;
  const scale=mesh(disc,new T.RingGeometry(1.26,1.62,256),brass);scale.material.side=T.DoubleSide;
  ring(disc,1.63,.02,light);ring(disc,1.25,.023,bronze);
  const ticks=new T.InstancedMesh(new T.BoxGeometry(1,1,1),bronze,180);
  const d=new T.Object3D();
  for(let i=0;i<180;i++){
   const a=i*tau/180,l=i%15===0?.29:i%5===0?.2:.09;
   d.position.set(Math.sin(a)*(1.6-l/2),Math.cos(a)*(1.6-l/2),-.012);
   d.rotation.z=-a;d.scale.set(.012,l,.016);d.updateMatrix();ticks.setMatrixAt(i,d.matrix)
  }
  disc.add(ticks);
  orbit.rotation.z=-.56;
  const path=group(orbit);path.rotation.x=1.39;
  ring(path,1.88,.011,light);ball(path,.108,brass,1.88,0,0);ball(path,.052,light,-1.88,0,0);
  const tex=document.createElement('canvas');tex.width=2048;tex.height=1024;
  const c=tex.getContext('2d');c.fillStyle='#204851';c.fillRect(0,0,2048,1024);
  c.lineWidth=2.4;c.strokeStyle='#f4c478';c.fillStyle='#c4ad7a';
  for(const poly of coastlines){
   c.beginPath();for(const [x,y] of poly)c.lineTo(x,y);c.closePath();c.fill();c.stroke()
  }
  c.strokeStyle='#fbdfa977';c.lineWidth=1.15;c.beginPath();
  for(let i=0;i<36;i++){const x=i*2048/36;c.moveTo(x,0);c.lineTo(x,1024);c.moveTo(0,x);c.lineTo(2048,x)}
  c.stroke();c.strokeStyle='#fff1bc';c.lineWidth=2;c.strokeRect(0,510,2048,3);
  const texture=new T.CanvasTexture(tex);texture.colorSpace=T.SRGBColorSpace;texture.anisotropy=4;
  const earth=ball(axis,1.08,new T.MeshPhongMaterial({map:texture,specular:0x596461,shininess:24,bumpMap:texture,bumpScale:.011}),0,0,0);
  scene.add(new T.HemisphereLight(0xfff9e7,0x918575,1.65));
  for(const [x,y,z,color,power] of [[-3,5,3,0xfff0d4,2],[3,3,-2,0xffdfa1,3],[3,0,3,0xd3efff,.6]]){
   const lamp=new T.DirectionalLight(color,power);lamp.position.set(x,y,z);scene.add(lamp)
  }
  cv.className='armillary';cv.setAttribute('aria-label','黄铜地球仪，可左右拖动');cv.setAttribute('role','img');
  let frame,last=0,spin=0,grab=null,lean=0,target=0,t=0,still=false;
  const draw=()=>{
   rig.rotation.y=lean;earth.rotation.y=spin+2.92;
   path.rotation.z=.38+t*.21;
   view.render(scene,camera)
  };
  function animate(now){
   if(!cv.isConnected||document.hidden||still)return;
   frame=requestAnimationFrame(animate);
   if(now-last<40)return;
   const dt=Math.min(.08,(now-last)*.001);last=now;t+=dt;
   if(!grab)spin+=dt*.077;
   lean+=(target-lean)*.12;draw()
  }
  function start(){cancelAnimationFrame(frame);draw();if(!still)frame=requestAnimationFrame(animate)}
  cv.onpointerdown=e=>{grab=[e.clientX,spin];cv.setPointerCapture(e.pointerId)};
  cv.onpointermove=e=>{if(grab){spin=grab[1]+(e.clientX-grab[0])*.015;draw()}target=(e.offsetX/cv.clientWidth-.5)*.7};
  cv.onlostpointercapture=cv.onpointerup=()=>{grab=null};cv.onpointerleave=()=>target=0;
  document.addEventListener('visibilitychange',()=>{if(cv.isConnected)start()});
  const size=()=>{const w=cv.clientWidth,h=cv.clientHeight;if(!w||!h)return;
   camera.right=1.9*w/h;camera.left=-camera.right;camera.top=1.9;camera.bottom=-1.9;camera.updateProjectionMatrix();
   view.setPixelRatio(Math.min(2,devicePixelRatio));view.setSize(w,h,false);start()
  };
  const ro=new ResizeObserver(size);ro.observe(cv);
  return (holder,quiet)=>{still=quiet;holder.append(cv);size()}
 }
 return (holder,quiet)=>{try{instance||=create();instance(holder,quiet||matchMedia('(prefers-reduced-motion:reduce)').matches)}catch{holder.classList.add('engraving')}}
})();
