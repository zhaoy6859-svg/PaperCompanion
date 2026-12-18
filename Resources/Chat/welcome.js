'use strict';
const $=q=>document.querySelector(q),send=(...args)=>window.webkit.messageHandlers.welcome.postMessage(args);
let cfg,model,busy=false,embedded=false;
function paint(note=''){
 $('#models').replaceChildren();
 for(const m of cfg.models){
  const b=document.createElement('button');
  b.setAttribute('role','radio');b.setAttribute('aria-checked',String(model===m));
  b.textContent=m.name;
  if(m.id===cfg.best||m.installed){
   const tag=document.createElement('i');tag.textContent=m.id==='0.6'?'内置':m.installed?'已下载':'推荐';b.append(tag)
  }
  const s=document.createElement('small');s.textContent=m.quant+' · '+m.size;b.append(s);
  b.disabled=busy||!m.allowed;b.onclick=()=>{model=m;paint()};$('#models').append(b)
 }
 $('#track').hidden=!model.done&&!busy;
 $('#track div').style.width=(model.done/model.bytes*100)+'%';
 $('#status').textContent=note||(!model.allowed?'可用空间或内存不足。请预留至少 2 GB 空间。':
  model.done&&model.done<model.bytes?'已下载 '+(model.done/model.bytes*100).toFixed(1)+'% · 可继续下载':
  +model.id<2?'轻量文本模型 · 适合短句，复杂研究建议选择更大模型。':'本机文本推理 · 支持翻译、问答与研究，不支持图片输入。');
 $('#back').disabled=busy;
 $('#download').disabled=!model.allowed||!cfg.supported;
 $('#download').textContent=busy?'暂停下载':model.installed?'加载并进入':model.done?'继续安装':'下载并启动 · '+model.size;
 if(!cfg.supported)$('#status').textContent='本机引擎需要 macOS 13.3 或更新版本。';
}
function progress(done){
 model.done=done;
 $('#track div').style.width=(done/model.bytes*100)+'%';
 $('#status').textContent=done===model.bytes?'正在校验 SHA-256…':'正在下载 '+model.name+' · '+(done/model.bytes*100).toFixed(1)+'%';
}
window.receive=(op,data)=>{
 if(op==='setup'){
  cfg=data;
  if(cfg.splash){
   document.body.className='splash';$('#skip').hidden=false;
   setTimeout(()=>send('enter'),cfg.still?450:2400)
  }else{
   $('main').hidden=false;$('#dismiss').hidden=cfg.first;
   if(cfg.models.some(m=>m.installed&&m.id!=='0.6'))$('#local small').textContent='私密、离线、无需订阅。已有模型可直接加载。';

   $('#device').textContent=cfg.chip+' · '+cfg.memory+' GB 内存 · '+cfg.disk+' 可用';
   model=cfg.models.find(m=>m.name===cfg.current)||cfg.models.find(m=>m.id===cfg.best);
   paint()
  }
  try{flight($('#art'),cfg.still)}catch(e){console.warn(e)}
 }else if(embedded){
  if(op==='loading')$('#basicText').textContent='正在启动 Qwen3 0.6B…';
  if(op==='stop'){
   busy=embedded=false;
   document.querySelectorAll('.choice').forEach(b=>b.disabled=false);
   $('#basicText').textContent=data.message;
  }
 }else if(op==='progress'){progress(data.done)}
 else if(op==='loading'){$('#status').textContent='正在加载模型并检查本机服务…';$('#download').disabled=true;$('#download').textContent='启动中'}
 else if(op==='stop'){busy=false;model.done=data.done;paint(data.message)}
};
$('#local').onclick=()=>{$('#start').hidden=true;$('#setup').hidden=false;$('#back').focus()};
$('#back').onclick=()=>{$('#start').hidden=false;$('#setup').hidden=true;$('#local').focus()};
$('#external').onclick=()=>send('external');
$('#basic').onclick=()=>{
 if(busy)return;
 busy=embedded=true;
 document.querySelectorAll('.choice').forEach(b=>b.disabled=true);
 $('#basicText').textContent='正在校验内置模型…';
 send('builtin');
};
$('#skip').onclick=()=>send('enter');$('#dismiss').onclick=()=>send('cancel');
$('#download').onclick=()=>{
 if(busy){send('pause');return}
 busy=true;paint();progress(model.done);send('local',model.id)
};
document.onkeydown=e=>{if(cfg?.splash)send('enter');else if(e.key==='Escape'&&!busy){if(!$('#setup').hidden)$('#back').click();else send('cancel')}};
send('ready');
