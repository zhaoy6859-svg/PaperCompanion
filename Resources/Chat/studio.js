'use strict';
const $=s=>document.querySelector(s),main=$('main'),head=$('header'),foot=$('footer'),dialog=$('dialog');
let p=null,projects=[],info={},busy=false,paused=false,notice='',intent=intents[0],onlySelected=false,angle=0,focus=0,three=true;
function el(tag,cls,...children){let x=document.createElement(tag);x.className=cls;x.append(...children.filter(v=>v!=null));return x}
const txt=(s,cls='')=>el('span',cls,String(s)),line=(...a)=>el('div','line',...a),space=()=>txt('','space'),hint=t=>txt(t,'hint'),h=t=>el('h2','',t);
function btn(s,f,c=''){const b=el('button',c,s);b.onclick=()=>{if(!busy)Promise.resolve().then(f).catch(fail)};return b}
function input(val,fn,placeholder='',multi=false){let a=el(multi?'textarea':'input','');a.placeholder=placeholder;a.value=val||'';a.oninput=()=>fn(a.value);return a}
function menu(options,v,fn){let s=el('select','');for(const o of options)s.append(new Option(o,o));s.value=v;s.onchange=()=>fn(s.value);return s}
function tabs(names,n,fn){return el('nav','',...names.map((s,i)=>btn(s,()=>fn(i),n===i?'active':'')))}
function details(title,...a){return el('details','',el('summary','',title),...a)}
function box(t,v,fn){const b=el('input','');b.type='checkbox';b.checked=!!v;b.onchange=()=>fn(b.checked);return el('label','',b,t)}
function modal(...content){dialog.replaceChildren(...content);if(!dialog.open)dialog.showModal()}
const close=()=>dialog.close();
function fail(e){busy=false;status(e.message||String(e))}
const symbols={
 compass:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M16 8l-2.5 5.5L8 16l2.5-5.5Z',
 methods:'M8 3h8M10 3v6l-6 10q-1 2 2 2h12q3 0 2-2L14 9V3M8 14h8',
 verify:'M18 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0 M16 15l6 6 M8 10l2 2 4-4',
 report:'M5 3h14v18H5z M9 8h6 M9 12h6 M9 16h4',
 pen:'M4 16 16 4l4 4L8 20l-5 1Z M13 7l4 4',
 plus:'M5 12h14M12 5v14',back:'M15 5l-7 7 7 7',next:'M5 12h14M13 6l6 6-6 6',
 filters:'M3 7h4m4 0h10M3 17h10m4 0h4M11 7a2 2 0 1 1-4 0 2 2 0 1 1 4 0M17 17a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
 book:'M3 5q4-2 9 1 5-3 9-1v15q-5-2-9 0-4-2-9 0ZM12 6v14',
 star:'M11 4Q10 12 3 13q7 1 8 8 1-7 8-8-7-1-8-9ZM19 2v5m-2.5-2.5h5',
 check:'M4 12l5 5L20 6',close:'M6 6l12 12M6 18 18 6',list:'M4 6h16M4 12h16M4 18h16',
 chart:'M4 4h16v16H4zM4 10h16M4 15h16M10 4v16',more:'M5 12h.3M12 12h.3M19 12h.3'
};
function icon(name){
 const e=el('span','symbol');e.innerHTML='<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="'+(name==='more'?3.5:1.65)+'" stroke-linecap="round" stroke-linejoin="round"><path d="'+symbols[name]+'"/></svg>';return e
}
function tool(name,title,fn,style='round'){
 const b=btn(icon(name),fn,style);b.title=title;b.setAttribute('aria-label',title);return b
}
function action(name,title,fn,style='soft'){return btn(el('span','inline',icon(name),title),fn,style)}
let dismissStatus;
function status(s){
 clearTimeout(dismissStatus);
 if(!busy&&s&&p?.log?.[0]===s)dismissStatus=setTimeout(()=>status(''),2600);
 notice=s;foot.replaceChildren();
 if(!busy&&!s)return;
 if(busy)foot.append(el('i','progress'));
 const label=txt(s,'grow');foot.append(label);
 if(busy){
  const b=el('button','soft','暂停');b.onclick=()=>{paused=true;call('stop');b.disabled=true};foot.append(b)
 }else foot.append(tool('close','关闭',()=>status('')))
}
function check(){if(paused)throw Error('已暂停，进度已保存')}
async function save(){if(p)p.date=Date.now();await call('save',JSON.stringify(projects))}
function changed(){p.report=null;p.resume='';save().catch(fail)}
async function run(fn){
 if(busy)return;busy=true;paused=false;main.inert=head.inert=true;status('准备材料…');
 try{info=await call('info');check();await fn();check();if(fn!==search&&p.stage===4)p.resume='';await save()}
 catch(e){notice=paused?'已暂停 · 已完成的分段保留，可继续':e.message;await save()}
 finally{busy=false;main.inert=head.inert=false;render()}
}
let listMode=0,activePaper=0;
function move(i){notice='';p.stage=i;save().catch(fail);render()}
function render(keep=false){
 const old=main.scrollTop;head.replaceChildren();main.replaceChildren();close();
 document.body.className=p?'stage stage'+p.stage:'welcome';
 if(!p)landing();
 else{
  head.append(tool('back','研究项目',()=>{p=null;notice='';render()}),txt(p.q,'cut grow'),tabs(['计划','文献','矩阵','图谱','报告'],p.stage,move),action('book','书房',shelf,'glass'));
  [planning,results,matrix,graph,report][p.stage]();
 }
 main.scrollTop=keep?old:0;status(notice)
}
function creed(){
 modal(el('div','creed',icon('compass'),h('Foliara'),...['你的文献，永远属于你。','你的思考，永远由你决定。','每一个重要的结论，都值得追问它的出处。'].map(t=>el('p','',t)),btn('完成',close,'soft')))
}
function landing(){
 let q='';
 const a=input('',x=>q=x,'输入研究问题，或粘贴论文题名、DOI');a.className='grow';
 function create(){
  if(!q.trim()){a.focus();status('先写下你的研究问题');return}
  p=project(q.trim(),intent);p.queries=[];projects.unshift(p);listMode=0;activePaper=0;move(0)
 }
 a.onkeydown=e=>{if(e.key==='Enter'&&!e.isComposing)create()};
 const globe=el('div','globe');
 const nav=el('nav','intents',...intents.map((v,i)=>action(['compass','methods','verify','report'][i],v,()=>{
  intent=v;[...nav.children].forEach((b,j)=>b.className=i===j?'chosen':'');a.focus()
 },intent===v?'chosen':'')));
 const hero=el('section','hero',el('div','stars'),globe,el('div','intro',txt('F O L I A R A    /    R E S E A R C H','kicker'),el('h1','','今天，你想研究什么？'),nav,el('div','compose line',a,tool('next','制定研究计划',create,'submit'))));
 if(info.basic){
  hero.querySelector('h1').textContent='从文献出发';
  nav.remove();
  hero.querySelector('.compose').replaceWith(el('div','line',
   action('book','搜索本机文献',()=>call('legacy','localFind'),'primary'),
   action('compass','在线查题录',()=>call('legacy','discover'),'glass')));
  hero.querySelector('.intro').append(el('p','basicNote','无需 API · 在线查题录时会发送检索词'));
 }
 main.append(hero);instrument(globe,info.still);
 const list=el('div','projects');
 main.append(el('div','line collection',h('研究项目'),hint(String(projects.length).padStart(2,'0')),space(),tool('compass','Foliara · 产品原则',creed),tool('filters','模型设置 · '+info.model,()=>call('legacy','settings'))),list);
 if(!projects.length&&!info.basic)list.append(btn(el('span','inline',icon('plus'),'创建第一个研究项目'),()=>a.focus(),'empty'));
 for(const [i,item] of [...projects].sort((a,b)=>b.date-a.date).entries()){
  const open=()=>{p=item;if(needsPlan(p)&&p.stage===1&&!p.rows.some(r=>r.sel||recommended(r)))p.stage=0;listMode=0;activePaper=0;notice='';render()};
  const n=item.rows.filter(r=>r.sel||recommended(r)).length;
  const tag=item.report?'已有报告':item.resume?'待继续':n?n+' 篇文献':'研究计划';
  const stamp=el('span','folder shade'+i%4,el('i',''),el('i',''),el('b','',icon('star')));
  const info=el('div','projectInfo',hint(item.intent+'　/　'+new Date(item.date).toLocaleDateString()),el('h3','',item.q),txt(tag,'tag'));
  const card=el('article','project',btn(el('span','projectFace',stamp,info),open,'projectOpen'),tool('more','管理项目',()=>{
    modal(line(h('管理项目'),space(),tool('close','关闭',close)),el('p','card',item.q),line(btn('移除项目',()=>modal(h('移除这个研究项目？'),el('p','card',item.q),hint('不会删除论文原文件。'),line(space(),btn('取消',close),btn('确认移除',async()=>{projects=projects.filter(x=>x!==item);await save();render()},'soft'))),'danger'),space(),btn('打开项目',open,'primary')))
  }));
  list.append(card)
 }
}

async function shelf(){
 info=await call('info');const list=el('div','');
 const fill=q=>{list.replaceChildren();for(const a of info.papers.filter(a=>a.title.toLowerCase().includes(q.toLowerCase()))){
  const added=p.rows.some(r=>r.id===a.id&&r.sel);
  const b=btn(added?'已加入':'加入',()=>{add(p,{...a,local:true,sel:true});changed();b.textContent='已加入';b.disabled=true},'link');b.disabled=added;list.append(el('div','line row',txt(a.title,'grow'),b))
 }};
 fill('');modal(line(h('从书房补充论文'),space(),btn('完成',()=>move(1),'primary')),input('',fill,'筛选标题'),list)
}
function chooseMode(){
 return menu(modes,modes[p.mode],s=>{p.mode=modes.indexOf(s);changed();render(true)})
}
function planning(){
 const pending=needsPlan(p);
 const title=el('h1','',p.q);
 const edit=tool('pen',p.rows.length?'以新问题另建项目':'修改问题',()=>{
  let v=p.q;
  modal(line(h(p.rows.length?'从这里另建项目':'修改研究问题'),space(),tool('close','关闭',close)),input(v,t=>v=t,'研究问题',true),hint(p.rows.length?'保留原项目，复制已选材料与限定。':'修改问题会重置检索式。'),line(space(),btn('确定',()=>{
   if(!flat(v))return;
   if(p.rows.length){
    const next=project(flat(v),p.intent);
    Object.assign(next,{filters:{...p.filters},cols:[...p.cols],mode:p.mode});
    for(const r of p.rows.filter(x=>x.sel)){
     const {id,local,sel,title,authors,date,doi,pdfs,source,origin,venue,summary,references}=r;
     add(next,{id,local,sel,title,authors,date,doi,pdfs,source,origin,venue,summary,references})
    }
    projects.unshift(next);p=next
   }
   Object.assign(p,{q:flat(v),planned:false,queries:[],concepts:[],counter:'',run:[],resume:''});move(0)
  },'primary')))
 });
 const trail=p.log.length?tool('list','研究日志',()=>modal(line(h('研究日志'),space(),tool('close','关闭',close)),...p.log.map(t=>el('div','row',t)))):null;
 const scope=btn(el('span','inline',icon('verify'),modes[p.mode]),()=>{
  const descriptions=['仅采用可核对的论文全文','背景知识单列为扩展解释','加入外部研究，主动寻找反例','单列假设与验证步骤'];
  modal(line(h('证据范围'),space(),tool('close','关闭',close)),...modes.map((m,i)=>btn(line(el('div','grow',el('h3','',m),hint(descriptions[i])),p.mode===i?icon('check'):null),()=>{if(i!==p.mode){p.mode=i;changed()}render()},'choice')))
 },'scope');
 const intro=el('article','brief',
  el('div','dial',icon('compass')),
  line(txt('01   /   研究问题','kicker'),space(),edit),
  title,el('div','line',txt(p.intent),scope),space(),
  el('div','line',action('filters',info.model,()=>call('legacy','settings'),'model'),space(),trail));
 const route=el('article','route');
 const pencil=tool('pen','手动编辑检索式',()=>{
  let queries=pending?'':p.queries.join('\n'),counter=pending?'':p.counter;
  const a=input(queries,x=>queries=x,'每行一个学术关键词组合',true);a.rows=5;
  modal(line(h('调整检索式'),space(),tool('close','关闭',close)),a,el('label','','反例检索',input(counter,x=>counter=x,'可选，寻找相反结论与研究局限')),line(hint('建议保留英文关键词'),space(),btn('使用这些检索式',()=>{
   const lines=queries.split('\n').map(flat).filter(Boolean);if(!lines.length){a.focus();return}
   if(lines.length===1&&flat(p.q)===lines[0]&&/[\u4e00-\u9fff]/.test(p.q)){a.setCustomValidity('请提炼学术词组，或使用智能规划');a.reportValidity();a.oninput=()=>{a.setCustomValidity('');queries=a.value};return}
   resetSearch(p);Object.assign(p,{planned:true,queries:lines,counter:flat(counter),targets:[],concepts:[]});changed();render()
  },'primary')))
 });
 const limit=Object.values(p.filters).filter(Boolean).length;
 const settings=btn(line(icon('filters'),txt('研究限定'),space(),hint(limit?limit+' 项已启用':'年份、区域、方法等'),icon('next')),filterPanel,'settings');
 const body=el('div','routeBody');
 if(pending){
  body.append(el('h2','','从问题到证据'),el('p','sub','生成中英文学术检索式，确认后跨库检索并筛选相关研究。'),
   el('div','process',...['检索规划','相关性初筛','证据复核'].map((s,i)=>el('div','',icon(['compass','list','verify'][i]),txt(s)))))
 }else{
  for(const q of p.queries)if(flat(q))body.append(el('div','term',icon('compass'),txt(q)));
  if(p.counter)body.append(el('div','term counter',icon('verify'),txt(p.counter)));
  if(p.concepts?.length)body.append(details('中英文概念 · '+p.concepts.length+' 组',...p.concepts.map(t=>el('p','hint',t))))
 }
 route.append(line(txt('02   /   检索计划','kicker'),space(),pending?null:tool('star','重新生成',()=>run(plan)),pencil),body,settings,
 el('div','line go',hint('OpenAlex  ·  Crossref  ·  arXiv'),space(),pending?action('star','智能规划',()=>run(plan),'primary'):action('next',p.resume?'继续研究':'深度研究',deep,'primary')));
 main.append(el('div','planning',intro,route))
}
function filterPanel(){
 const filters={...p.filters},grid=el('div','grid limits');let strict=p.strict;
 for(const k of criteria){
  const update=v=>filters[k]=v;
  if(criteria.indexOf(k)<7){
   grid.append(el('label','',k,input(filters[k],update,'不限')))
  }else if(k==='研究类型'){
   const entry=menu(['','实证研究','综述','预印本'],filters[k]||'',update);
   entry.options[0].text='不限';
   grid.append(el('label','',k,entry))
  }else{
   const toggle=box(k,!!filters[k],on=>update(on?'需要':''));
   toggle.className='requirement';
   toggle.firstChild.setAttribute('role','switch');
   grid.append(toggle)
  }
 }
 function apply(values){
  if(JSON.stringify(p.filters)!==JSON.stringify(values))for(const r of p.rows)delete r.screen;
  p.filters=values;p.strict=strict;changed();render()
 }
 modal(line(h('研究限定'),space(),tool('close','关闭',close)),grid,box('排除未知项',strict,v=>strict=v),hint('打开开关表示需要该条件，关闭表示不限。开放全文指有文件或链接。'),line(btn('重置',()=>{strict=false;apply({})}),space(),btn('应用',()=>apply(filters),'primary')))
}

function deep(){
 if(needsPlan(p)){move(0);return run(plan)}
 if(!p.resume){
  const n=menu(['2','4','6','8'],String(p.limit),v=>{p.limit=+v});
  modal(h('确认研究范围'),el('p','hint',p.counter?'反例检索 · '+p.counter:'采用已确认的检索式'),el('p','card','按计划联网检索并初筛一批文献，读取已勾选的论文。未勾选时自动挑选候选，优先纳入直接研究，兼顾反例。逐段提取、综合与复核会多次调用 '+info.model+'，云端模型会收到材料并可能产生费用。'),line(txt('自动选入上限'),n,space(),btn('取消',close),btn('开始研究',()=>{close();p.resume='deep';p.report=null;deep()},'primary')));return
 }
 run(async()=>{
  if(p.resume==='deep'){
   activePaper=0;listMode=0;

   await search();await screen();
   const candidates=ranked().filter(r=>allowed(r,p)&&r.screen&&recommended(r)&&(r.pdfs?.length||p.mode!==0&&r.summary));
   const auto=!p.rows.some(r=>r.sel);
   if(auto||p.mode===2){
    const pool=candidates.filter(r=>!r.local);
    const pick=[...new Set([...pool.filter(direct).slice(0,1),...pool.filter(r=>r.counter).slice(0,1),...pool])].slice(0,p.limit);
    for(const r of pick)r.sel=true;
   }
   p.stage=1;p.resume='read';await save()
  }
  await study(true)
 })
}
async function study(withReport){
 const chosen=p.rows.filter(r=>r.sel);
 if(!chosen.length){p.resume='';throw Error('没有合适的自动候选，请勾选论文或从书房添加')}
 for(const r of chosen){if(!r.complete){p.report=null;await extract(r)}else if(retryFullText(r))await extract(r);check()}
 p.stage=2;
 if(withReport){
  if(p.mode===2&&(!p.run.length||!chosen.some(r=>!r.local&&r.complete))){p.resume='';throw Error('尚未获得联网证据，请补充外部材料后再求证')}
  await synth()
 }
}
function readBtn(){
 const b=action('chart','提取证据',()=>run(()=>study(false)),'primary');
 b.disabled=!p.rows.some(r=>r.sel);b.title='按段发送已选论文给 '+info.model+'，无全文时仅提取摘要';return b
}
function volume(r){
 return el('span','spine shade'+(r.n%4),el('b','','S'+r.n),el('i',''),el('small','',r.date||'F'))
}
function results(){
 const selected=p.rows.filter(r=>r.sel),suggested=ranked().filter(r=>r.sel||recommended(r)&&allowed(r,p));
 const rows=[suggested,selected,ranked().filter(r=>!suggested.includes(r)&&allowed(r,p))][listMode];
 const current=rows.find(r=>r.n===activePaper)||rows[0];
 const bar=el('div','line bar',tabs(['相关 '+suggested.length,'已选 '+selected.length,'其他候选'],listMode,i=>{listMode=i;activePaper=0;render()}),space(),
 tool('filters','研究限定',filterPanel),p.run.length&&!needsPlan(p)?action('star','继续筛选',()=>run(screen),'glass'):null,btn(p.resume?'继续研究':'深度研究',deep,'glass'),readBtn());
 const list=el('div','papers'),panel=el('article','paperDetail'),layout=el('div','libraryGrid',list,panel);
 main.append(bar,layout);
 if(!rows.length){
  layout.replaceChildren(el('div','blank',icon('book'),h(listMode===1?'还没有选择文献':listMode===2?'没有其他候选':'尚无通过筛选的文献'),hint(listMode===0?'可调整计划，或加入已有论文。未筛选和低相关候选单独收纳。':'返回相关文献，或从书房添加论文。'),line(btn('研究计划',()=>move(0),'glass'),action('book','从书房选择',shelf,'primary'))));
  return
 }
 if(listMode===2)list.append(el('p','hint','尚未初筛或相关度较低，仅供回查。'));
 for(const r of rows){
  const select=tool('check',r.sel?'取消选择':'选择文献',()=>{
   const pos=list.scrollTop;r.sel=!r.sel;changed();render();$('.papers').scrollTop=pos
  },'selectMark'+(r.sel?' selected':''));
  select.setAttribute('aria-pressed',String(!!r.sel));
  const row=el('div','paper'+(r===current?' current':''),btn(el('span','paperInner',volume(r),el('span','grow',el('strong','',r.title),hint([r.date,provenance(r),r.screen?(r.screen.fit||'相关度')+' '+r.screen.score:material(r)].filter(Boolean).join('  ·  ')))),()=>{
   const pos=list.scrollTop;activePaper=r.n;render();$('.papers').scrollTop=pos
  },'browse'),select);
  list.append(row);
  if(r===current&&activePaper)requestAnimationFrame(()=>{if(row.isConnected&&row.offsetTop-list.offsetTop>list.clientHeight&&!list.scrollTop)row.scrollIntoView({block:'nearest'})})
 }
 const r=current;
 const commands=line(txt('S'+r.n+'    /    '+material(r),'tag'),space());
 if(r.source)commands.append(btn('来源 ↗',()=>call('link',r.source),'link'));
 if(r.local||r.pdfs?.length)commands.append(action('book',r.openFailure?'重试全文':'阅读全文',()=>jump(r),'glass'));
 panel.append(commands,el('h2','',r.title),el('p','hint',[r.authors?.slice(0,3).join(' · '),r.venue,r.date].filter(Boolean).join('　')));
 if(r.screen){
  const score=el('span','score',txt(r.screen.score));score.style.setProperty('--score',r.screen.score+'%');
  panel.append(el('div','rating',score,el('div','grow',el('h3','',(r.screen.fit||'相关线索')+' · AI 初筛'),el('p','',r.screen.why))),
   el('div','insight',el('h3','','可以借鉴'),el('p','',r.screen.use)),
   el('div','insight',el('h3','','材料局限'),el('p','',r.screen.lack)))
 }
 if(r.openFailure){
  panel.append(el('p','tag',r.openFailure));
  if(r.source)panel.append(btn('在浏览器查看来源 ↗',()=>call('link',r.source),'link'));
 }
 else if(r.problem)panel.append(el('p','tag',accessMessage(r,r.problem)));
 if(r.summary)panel.append(details('原文摘要',el('p','abstract',r.summary)));
 const tags=checks(r,p).map(([k,v])=>el('p','hint',k+' · '+v+'　'+(v==='未知'?'':r.screen?.filters?.[k]?.quote||'')));
 if(tags.length)panel.append(details('限定依据',...tags));
 if(r.query)panel.append(el('p','hint','检索式 · '+r.query));
}

function jump(r,c){
 close();if(c?.page===0)return call('link',r.source);
 return run(async()=>{status('打开原文…');
  try{
   await call('jump',fileKey(r),{page:Math.max(0,(c?.page||1)-1),quote:c?.quote||''});
   delete r.openFailure;if(r.kind==='摘要')delete r.problem;notice='';
  }catch(e){
   check();r.openFailure=accessMessage(r,e.message);notice=p.stage===1?'':r.openFailure
  }})
}
function show(r,c){
 const paragraphs=[c,...(c.others||[])].map(item=>el('section','',line(txt(item.value,'grow'),btn(item.page?'第 '+item.page+' 页 · 定位原文 ↗':'摘要 · 查看来源 ↗',()=>jump(r,item),'primary')),el('blockquote','',item.quote)));
 modal(line(h('S'+r.n+' · '+c.field),space(),btn('完成',close)),el('p','hint',r.title),el('p','card','引文与材料匹配。请核对上下文、统计口径与释义。'),...paragraphs)
}
function matrix(){
 const rows=p.rows.filter(r=>r.sel);
 function more(){
  let v='';
  const field=input('',x=>v=x,'例如，降雨侵蚀力因子的计算方式');
  modal(line(h('新增比较维度'),space(),tool('close','关闭',close)),field,hint('现有证据会保留。下次提取将重新研读所选论文。'),line(space(),btn('添加',()=>{
   const key=flat(v);
   if(!key||p.cols.includes(key)||Object.hasOwn(Object.prototype,key)){field.focus();return}
   p.cols.push(key);for(const r of p.rows){r.done=0;r.complete=false;r.candidates=[];r.invalid=0}changed();render()
  },'primary')))
 }
 const count=rows.reduce((sum,r)=>sum+Object.keys(r.cells||{}).length,0);
 main.append(el('div','line bar',h('证据矩阵'),hint(rows.length+' 篇　/　'+count+' 项证据'),space(),action('plus','比较维度',more,'glass'),readBtn()));
 if(!rows.length){main.append(el('div','blank',icon('chart'),h('先选取研究材料'),hint('在文献中勾选论文，或从书房添加。'),line(btn('前往文献',()=>move(1),'primary'),btn('打开书房',shelf,'glass'))));return}
 const t=el('table','compare'),wrap=el('div','ledger',t);
 t.style.setProperty('--min-width',(145+rows.length*236)+'px');const top=el('tr','',el('th','',txt('比较维度','tag')));
 for(const r of rows){
  const title=btn(el('span','paperInner',volume(r),el('span','grow',el('strong','',r.title),hint((r.done||0)+' / '+(r.total||'–')+' 段 · '+material(r)))),()=>{
   activePaper=r.n;listMode=1;move(1)
  },'browse');title.title=r.title+' · '+(accessMessage(r,r.problem)||'拦截 '+(r.invalid||0)+' 项');
  top.append(el('th','',title))
 }
 t.append(el('thead','',top));
 const body=el('tbody','');
 p.cols.forEach((k,i)=>{
  const tr=el('tr','',el('th','',el('span','index',String(i+1).padStart(2,'0')),txt(k)));
  for(const r of rows){
   const c=r.cells?.[k];
   const cell=c?btn(el('span','',c.value,el('small','',(c.page?'第 '+c.page+' 页 ↗':'摘要 ↗')+(c.others?.length?' · 另 '+c.others.length+' 条':''))),()=>show(r,c),'evidenceCell'):hint(r.complete?'未匹配':accessMessage(r,r.problem)||'待提取');
   tr.append(el('td','',cell))
  }body.append(tr)
 });
 t.append(body);main.append(wrap)
}

function sources(ids){
 const ev=evidence();
 return ids.map(id=>{const c=ev[id],r=c&&p.rows.find(a=>a.n===c.n);
 return r?btn('S'+r.n+' · '+(c.page?'第 '+c.page+' 页':'摘要'),()=>show(r,c),'link'):hint('证据已变动，请重做报告')})
}
function graph(){
 const rows=p.rows.filter(r=>r.sel),edges=networkEdges();
 main.append(line(h('文献关系'),hint('拖动旋转，点节点聚焦。线索需对照双方证据。'),space(),tabs(['二维','空间'],three?1:0,i=>{three=!!i;render()})));
 if(!rows.length){main.append(btn('先选择文献 →',()=>move(1),'link'));return}
 if(!rows.some(r=>r.n===focus))focus=rows[0].n;
 const cv=el('canvas',''),panel=el('section',''),ctx=cv.getContext('2d');main.append(cv,panel);
 let points=[],tilt=.04,drag=null;
 function draw(){
  const w=cv.clientWidth,h=cv.clientHeight,dpr=devicePixelRatio;cv.width=w*dpr;cv.height=h*dpr;ctx.scale(dpr,dpr);
  const scale=Math.min(w*.38,h*.89),color=getComputedStyle(document.body).color;
  points=rows.map((r,i)=>{
   let a=i*2*Math.PI/rows.length+angle,x=Math.cos(a),z=Math.cos(a*2+.7)*.58,y=Math.sin(a)*.49;
   if(three){[z,y]=[z*Math.cos(tilt)-y*Math.sin(tilt),z*Math.sin(tilt)+y*Math.cos(tilt)]}else{z=0}
   const s=1/(1.35-.28*z);
   return {r,x:w/2+(rows.length>1?x*s*scale:0),y:h/2+(rows.length>1?y*s*scale:0),z,radius:23*s}
  }).sort((a,b)=>a.z-b.z);
  // Position labels after projection, keeping neighbouring nodes legible.
  for(let pass=0;pass<8;pass++)for(const a of points)for(const b of points)if(a!==b&&Math.abs(a.x-b.x)<175&&Math.abs(a.y-b.y)<66){
   const sign=a.y>b.y?1:-1;a.y=Math.max(28,Math.min(h-42,a.y+4*sign));b.y=Math.max(28,Math.min(h-42,b.y-4*sign))
  }
  for(const edge of edges){
   const a=points.find(x=>x.r.n===edge.a),b=points.find(x=>x.r.n===edge.b);if(!a||!b)continue;
   ctx.beginPath();ctx.moveTo(a.x,a.y);ctx.quadraticCurveTo((a.x+b.x)/2,(a.y+b.y)/2-28,b.x,b.y);ctx.lineWidth=2;ctx.strokeStyle=edge.type==='发现分歧'?'#bf694b':'#7399a6';ctx.stroke()
  }
  ctx.textAlign='center';
  for(const pt of points){
   const {x,y,radius:r}=pt,active=pt.r.n===focus;
   let g=ctx.createRadialGradient(x-r*.4,y-r*.5,0,x,y,r);
   g.addColorStop(0,active?'#fff5ce':'#cbede5');g.addColorStop(1,active?'#d4a054':'#577b88');
   ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2);ctx.fillStyle=g;ctx.shadowColor='#20384a34';ctx.shadowBlur=10;ctx.fill();ctx.shadowBlur=0;
   ctx.fillStyle='#182f35';ctx.font='600 12px system-ui';ctx.fillText('S'+pt.r.n,x,y+4);
   if(rows.length<6||active){ctx.fillStyle=color;ctx.fillText(pt.r.title.slice(0,24)+'…',x,y+r+17,176)}
  }
 }
 function update(){
  const a=rows.find(r=>r.n===focus);panel.replaceChildren(line(h('S'+focus),txt(a.title,'grow'),btn('矩阵',()=>move(2),'link')));
  if(!edges.some(e=>e.a===focus||e.b===focus))panel.append(hint('未匹配到引用或共同方法。生成报告后可查看通过复核的分歧、相似发现和方法改进。'));
  for(const e of edges.filter(e=>e.a===focus||e.b===focus))panel.append(el('div','row',txt('S'+e.a+' → S'+e.b+'　'+e.type+'　','tag'),txt(e.text),line(...sources(e.ids||[]))));
  draw()
 }
 cv.onpointerdown=e=>{cv.setPointerCapture(e.pointerId);drag=[e.offsetX,e.offsetY,angle,tilt]};
 cv.onpointermove=e=>{if(!drag)return;angle=drag[2]+(e.offsetX-drag[0])*.01;tilt=Math.max(-.5,Math.min(.5,drag[3]+(e.offsetY-drag[1])*.008));draw()};
 cv.onpointerup=e=>{if(drag&&Math.abs(e.offsetX-drag[0])<5){let hit=[...points].reverse().find(pt=>Math.hypot(pt.x-e.offsetX,pt.y-e.offsetY)<pt.radius+6);if(hit)focus=hit.r.n}drag=null;update()};
 cv.onpointercancel=()=>drag=null;update();
 const observer=new ResizeObserver(()=>{if(cv.isConnected)draw();else observer.disconnect()});observer.observe(cv)
}
function scopeNote(){
 const chosen=p.rows.filter(r=>r.sel&&r.complete&&(p.mode!==0||r.kind!=='摘要'));
 if(!chosen.length||!chosen.every(r=>r.screen?.fit==='方法参考'))return '';
 return '本次研读的材料均被初筛为方法参考，未纳入直接研究。请核对目标变量与适用条件。'+(p.mode===0?'严格原文不采纳仅有摘要的证据。':'')
}
function markdownReport(){
 const e=evidence(),r=p.report;
 const out=['# '+p.q,...(scopeNote()?[scopeNote()]:[]),modes[r.mode]+' · '+r.model+' · '+r.time,'## 证据支持的发现',...r.claims.map(c=>c.text+' '+c.ids.map(id=>'['+id+']').join(' ')),'## 证据缺口（模型判断）',...r.gaps];
 if(r.extra.length)out.push('## '+modes[r.mode]+'（非论文结论）',...r.extra);
 out.push('## 对照关系',...r.edges.map(c=>c.type+' · '+c.text+' '+c.ids.join(' ')),'## 文献与证据矩阵');
 for(const a of p.rows.filter(a=>a.sel)){
  out.push('### S'+a.n+' '+a.title,[a.date,a.source||a.doi,material(a)].filter(Boolean).join(' · '));
  for(const [id,c] of Object.entries(e).filter(([,c])=>c.n===a.n))out.push('['+id+'] '+c.field+' · '+c.value+' · '+(c.page?'第 '+c.page+' 页':'摘要')+'\n\n> '+flat(c.quote))
 }
 return [...out,'## 检索记录',...p.run,JSON.stringify(p.filters),'模型二次复核不保证结论正确，请核查引文。'].join('\n\n')
}
function report(){
 const r=p.report,make=()=>run(()=>study(true));
 main.append(line(chooseMode(),hint('仅使用已选材料 · '+p.rows.filter(r=>r.sel).length+' 篇'),space(),p.mode===2?btn('联网深研',deep,'soft'):null,btn('综合与复核',make,'primary'),r?btn('导出 Markdown',()=>call('export',markdownReport()),'soft'):null));
 if(!r){main.append(el('p','card','先选择研究材料。综合与复核会提取尚未处理的论文，并逐条检查结论。联网求证需通过深研或检索加入外部证据。'));return}
 const a=el('section','article');
 a.append(h(p.q),hint(r.model+' · '+r.time+' · 送审 '+r.used+' / '+r.total+' 项证据 · 拦截 '+r.rejected+' 条结论'));
 if(scopeNote())a.append(el('p','card',scopeNote()));
 if(r.mode===2)a.append(el('p','hint','外部材料 '+r.online.map(n=>'S'+n).join('、')+' · 本次检索 '+p.run.length+' 式。联网不代表已找到独立佐证。'));
 if(r.mode===2)for(const n of r.online){
  const row=p.rows.find(x=>x.n===n);
  if(row)a.append(details('S'+n+' · '+material(row)+' · '+row.title,...Object.values(row.cells||{}).map(c=>line(txt(c.value,'grow'),btn('对照',()=>show(row,c),'link')))))
 }
 a.append(h('有引文支持的发现'),hint('已进行引文匹配和模型二次审查，仍需人工核实。'));
 if(!r.claims.length)a.append(el('p','','没有结论通过复核。'));
 for(const c of r.claims)a.append(el('p','',txt(c.text),' ',...sources(c.ids)));
 if(r.edges.length)a.append(h('跨文献对照'),...r.edges.map(c=>el('p','',txt(c.type+' · '+c.text),...sources(c.ids))));
 if(r.gaps.length)a.append(h('证据缺口'),hint('仅限本次材料 · 模型判断'),...r.gaps.map(t=>el('p','',t)));
 if(r.extra.length)a.append(el('div','card',h(modes[r.mode]+' · 非论文结论'),...r.extra.map(t=>el('p','',t))));
 a.append(details('检索与复核记录',...p.log.map(s=>el('p','hint',s))));
 main.append(a)
}
async function refreshMode(){
 info=await call('info');
 if(!busy)render(true)
}
async function init(){
 info=await call('info');projects=JSON.parse(await call('load'));render();
}
window.addEventListener('error',e=>status(e.message));
init().catch(e=>{main.textContent='工作台读取失败 · '+e.message});
