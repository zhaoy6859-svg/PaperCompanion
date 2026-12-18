const main=document.getElementById('conversation'), latest=document.getElementById('latest');
function native(action,value){window.webkit.messageHandlers.chat.postMessage({action,value});}
function markdown(text){
 const math=[];
 const protectedText=text.replace(/(```[\s\S]*?(?:```|$)|`[^`\n]*`)|\$\$([\s\S]*?)\$\$|\\\[([\s\S]*?)\\\]|\\\(([\s\S]*?)\\\)|(?<!\\)\$([^$\n]+?)(?<!\\)\$/g,(all,code,display,bracket,inline,small)=>{
  if(code)return code;
  const key=`PCMATHPLACEHOLDER${math.length}END`;
  const value=display??bracket??inline??small;
  math.push({key,value,display:display!==undefined||bracket!==undefined});return key;
 });
 let html=DOMPurify.sanitize(marked.parse(protectedText,{gfm:true,breaks:false}),{FORBID_TAGS:['img','svg','style','iframe','form','input','button'],FORBID_ATTR:['style']});
 for(const item of math){let rendered;try{rendered=katex.renderToString(item.value,{displayMode:item.display,throwOnError:false,trust:false,strict:'ignore',maxExpand:300,maxSize:20});}catch{const safe=document.createElement('span');safe.textContent=item.value;rendered=safe.innerHTML;}
  html=html.replace(item.key,()=>item.display?`<div class="math-block">${rendered}</div>`:rendered);
 }
 const element=document.createElement('div');element.className='answer';element.innerHTML=html;
 element.querySelectorAll('table').forEach(t=>{const wrap=document.createElement('div');wrap.className='table-scroll';t.replaceWith(wrap);wrap.append(t);});
 element.querySelectorAll('pre').forEach(pre=>{const wrap=document.createElement('div');wrap.className='code-wrap';pre.replaceWith(wrap);wrap.append(pre);const code=pre.querySelector('code');if(code){hljs.highlightElement(code);const b=document.createElement('button');b.className='code-copy';b.textContent='复制代码';b.onclick=()=>{native('copy',code.textContent);b.textContent='已复制'};wrap.append(b);}});
 formatEquations(element);
 return element;
}
function clock(seconds){const date=new Date((seconds||Date.now()/1000)*1000);return date.toLocaleString('zh-CN',{year:'numeric',month:'long',day:'numeric',weekday:'short',hour:'2-digit',minute:'2-digit'});}
function userRow(text,quote){const row=document.createElement('div');row.className='mine';const bubble=document.createElement('div');bubble.className='bubble question';if(quote){const q=document.createElement('div');q.className='quote';q.textContent=quote;bubble.append(q);}bubble.append(document.createTextNode(text||''));row.append(bubble);return row;}
function answer(text,page,pending=false,error=false,evidence=[]){const row=document.createElement('section');row.className='them';const who=document.createElement('div');who.className='who';who.textContent='回答';
 if(Number.isInteger(page)&&page>=0){const b=document.createElement('button');b.textContent=`提问于第 ${page+1} 页`;b.onclick=()=>native('page',page);who.append(b);}
 const bubble=document.createElement('div');bubble.className='bubble reply';
 if(pending&&!text){const dots=document.createElement('div');dots.className='dots';dots.innerHTML='<i></i><i></i><i></i>';bubble.append(dots);}else{const body=markdown(text);cite(body);if(error)body.classList.add('error');bubble.append(body);}
 if(!pending&&text){const actions=document.createElement('div');actions.className='actions';function action(title,path,key){
  const b=glyph(title,path,()=>{
   native(key,text);
   const icon=b.innerHTML;b.innerHTML='<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 12l5 5L20 6"/></svg>';
   if(key==='note'){b.disabled=true;b.title='已存入笔记'}
   else setTimeout(()=>b.innerHTML=icon,1200);
  });
  b.dataset.tip=title;actions.append(b);
 }
 action('复制回答','M9 8h10a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2V10a2 2 0 0 1 2-2ZM16 5V4a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2','copy');
 if(pageCount&&!error&&Number.isInteger(page)&&page>=0)action('存入笔记','M13 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7M18 2l4 4-11 11-5 1 1-5Z','note');
 if(evidence.length){
   const panel=node('details','','evidence');
   panel.append(node('summary','核对原文 · '+evidence.length+' 页'));
   for(const r of evidence){
    const item=node('div',''), jump=button('第 '+(r.page+1)+' 页'+(r.valid?' ↗':''),()=>native('passage',r));
    jump.disabled=!r.valid;
    item.append(jump,node('span',r.status));
    if(r.quote)item.append(node('blockquote',r.quote));
    panel.append(item);
   }
   panel.append(node('small','摘录供对照，仍需核实是否支持回答中的结论。'));
   bubble.append(panel);
 }
 bubble.append(actions);}
 row.append(who,bubble);return row;
}
let pageCount=0, shownPage=-1;
function button(label,fn,cls=''){
 const b=document.createElement('button'); b.className=cls; b.textContent=label; b.onclick=fn; return b;
}
function command(label,key,cls=''){return button(label,()=>native('command',key),cls);}
function node(tag,text,cls=''){
 const e=document.createElement(tag);e.className=cls;e.textContent=text;return e;
}
function cite(root){
 const walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT),nodes=[];
 while(walker.nextNode()) nodes.push(walker.currentNode);
 for(const n of nodes){
  if(n.parentElement.closest('pre,code,a,.katex'))continue;
  const pieces=n.data.split(/(\[p\.\s*\d+\])/gi);
  if(pieces.length<2)continue;
  n.replaceWith(...pieces.map((s,i)=>{
   if(i%2===0)return s;
   const p=Number(s.match(/\d+/)[0]);
   return p>0&&p<=pageCount?button('第 '+p+' 页',()=>native('page',p-1),'citation'):s;
  }));
 }
}
function intro(){
 const card=node('section','','start');
 card.append(node('h3',pageCount?'从哪里开始读？':'想研究什么？'));
 const choices=pageCount?
 [['速读全文','研究问题、方法和局限','overview'],['解读当前页','概念、公式与推导','here'],['核对证据','实验设计、数据与结论','evidence']]:
 [['打开论文','从 Mac 选择 PDF','open'],['多篇研读','对比、综述与跨文献提问','review'],['查找文献','检索、收藏与追踪主题','discover']];
 for(const [title,sub,key] of choices){
  const b=command('',key,'choice');b.append(node('strong',title),node('span',sub));card.append(b);
 }
 card.append(node('p',pageCount?'也可以选中原文提问，点击回答中的页码核对证据。':'输入论文标题可查找书房里的论文。'));
 card.append(command(pageCount?'调整解释深度':'模型设置',pageCount?'level':'settings','minor'));
 main.append(card);
}
function auditTranslation(original,text){
 const missing=new Set();
 for(const m of original.matchAll(/^[ \t]*(Figure|Fig\.?|Table|图|表)\s*(\d+)[.:：。]/gim)){
  const table=/^(table|表)/i.test(m[1]);
  if(!new RegExp((table?'(?:table|表)':'(?:fig(?:ure)?[.]?|图)')+'\\s*'+m[2]+'(?!\\d)','i').test(text))
   missing.add((table?'表 ':'图 ')+m[2]);
 }
 const values=new Set(text.match(/\d+(?:\.\d+)?/g)||[]);
 for(const m of original.matchAll(/\b(\d+(?:\.\d+)?)\s*(?:%|°|km\b|mm\b|mg\b|Hz\b|MPa\b)/g)){
  if(!values.has(m[1]))missing.add(m[0]);
 }
 return [...missing];
}
function translatedPage(p){
 // Preserve the complete saved translation and collapse only a clearly marked front matter block.
 const body=node('div','','translation');
 p={...p,text:p.text.replace(/^!\[([^\n]+?)\]\((?:figure|fig|image)?\)\s*$/gmi,'$1\n')};
 const match=p.page===0 && /(?:^|\n) *(?:#{1,4} *)?(?:\*\*)?摘\s*要(?:\*\*)?[。.:：\s]+/u.exec(p.text);
 if(match && match.index>0){
  const details=node('details','','frontMatter');
  details.append(node('summary','题名、作者与出版信息'),markdown(p.text.slice(0,match.index)));
  body.append(details,node('h2','摘要'),markdown(p.text.slice(match.index+match[0].length)));
 }else body.append(markdown(p.text));
 if(p.original && p.active!==p.page){
  const missing=auditTranslation(p.original,p.text);
  if(missing.length){
   const audit=node('details','','imprint');
   audit.append(node('summary','对照原文 · '+missing.length+' 项待核对'),node('p','译文未匹配到以下图表编号或数值。可能有单位换算、舍入或提取误差。'),node('p',missing.join('、')));
   body.append(audit);
  }
 }
 const placed=new Set();
 for(const caption of body.querySelectorAll('p,h2,h3')){
  const id=caption.textContent.trim().match(/^(?:图|Fig(?:ure)?\.?)\s*(\d+)[.:：。\s]/i)?.[1];
  if(id && p.figures?.[id]&&!placed.has(id)){
   caption.before(illustration(id,p.figures[id]));caption.classList.add('caption');placed.add(id);
  }
 }
 for(const [id,data] of Object.entries(p.figures||{}))if(!placed.has(id))body.append(illustration(id,data));
 if(p.imprint?.length){
  const details=node('details','','imprint');
  details.append(node('summary','页眉与出版信息'));
  for(const line of p.imprint)details.append(node('p',line));
  body.append(details);
 }
 return body;
}
let size=16;
function glyph(title,path,fn){
 const b=button('',fn,'glyph'); b.title=title;b.setAttribute('aria-label',title);
 b.innerHTML='<svg viewBox="0 0 24 24" width="19" height="19" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="'+path+'"/></svg>';
 return b;
}
function parallel(p){
 const head=node('div','','parallelHead');
 const nav=node('div','','nav');
 nav.append(button('‹',()=>native('page',p.page-1)),node('b','第 '+(p.page+1)+' / '+p.count+' 页'),button('›',()=>native('page',p.page+1)));
 nav.firstChild.disabled=p.page===0;nav.lastChild.disabled=p.page+1>=p.count;
 const tools=node('div','','tools');
 const running=p.full||p.active>=0;
 tools.append(nav);
 const adjust=button('Aa',()=>{tray.hidden=!tray.hidden},'glyph');
 adjust.title='阅读与翻译选项';
 const tray=node('section','','readingTray');tray.hidden=true;
 function resize(by){size=Math.min(24,Math.max(13,size+by));main.style.setProperty('--reading',size+'px');value.textContent=size}
 const value=node('span',size);
 tray.append(button('A−',()=>resize(-1)),value,button('A＋',()=>resize(1)));
 if(p.text)tray.append(button('复制译文',()=>native('copy',p.text)));
 tray.append(command('设置','settings'));
 tools.append(adjust);
 if(!p.toolbar&&!running)tools.append(glyph('全文翻译与导出','M12 15V2m-4 4 4-4 4 4M7 10H5a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-8a2 2 0 0 0-2-2h-2',()=>native('command','full')));
 if(!p.full||!p.toolbar)tools.append(running?command('停止翻译','stop','minor'):p.text?glyph('重新翻译本页','M20 10a8 8 0 1 0 0 5M20 4v6h-6',()=>native('command','translate')):command(p.errorText?'重试本页':'翻译本页','translate','solid'));
 head.append(tools,tray);main.append(head);
 if(running||!p.text)main.append(node('div',[p.language,p.model,running?'正在翻译…':''].filter(Boolean).join(' · '),'translationMeta'));
 if(p.errorText){
  const error=node('section','','translationError');
  error.append(node('strong',p.fullFailed?'全文翻译已暂停':'翻译未完成'),node('p',p.errorText),command('模型设置','settings','minor'));
  main.append(error);
 }
 if(p.text){
  const body=translatedPage(p);main.append(body);

 }else if(!p.errorText){
  const empty=node('section','','readingEmpty');
  empty.append(node('div',String(p.page+1).padStart(2,'0'),'folioNumber'));
  empty.append(node('h2',running?'正在翻译':'本页还没有译文'),node('p',running?'译文会逐段显示。完成后自动保存，你可以继续读原文。':'点击「翻译本页」即可对照阅读。翻页时会自动载入已保存的译文。','hint'));
  main.append(empty);
 }
 const y=!p.errorText&&shownPage===p.page?scrollY:0;shownPage=p.page;
 latest.hidden=true;requestAnimationFrame(()=>scrollTo(0,y));
}
let lastSignature='';
function drawPage(payload){payload=payload||{};const threads=Array.isArray(payload.threads)?payload.threads:[];

 const entering=!main.querySelector('.turn')&&threads.length>0;
 const bottom=document.documentElement.scrollHeight-innerHeight-scrollY<85;const oldY=scrollY;
 main.replaceChildren();
 pageCount=payload.count||0;
 if(payload.notebook){renderNotebook(payload.notebook);return;}
 if(payload.review){review(payload);return;}
 if(payload.parallel){parallel(payload);return;}
 if(!threads.length&&!payload.pending)intro();
 let lastClock='';
 function addStamp(parent,seconds){const label=clock(seconds);if(label===lastClock)return;lastClock=label;const stamp=document.createElement('div');stamp.className='day';stamp.textContent=label;parent.append(stamp);}
 for(const t of threads){const turn=document.createElement('article');turn.className='turn';addStamp(turn,t.created);if(t.question)turn.append(userRow(t.question,t.quote));turn.append(answer(t.answer,t.page,false,false,t.evidence));main.append(turn);}
 if(payload.pending){const turn=document.createElement('article');turn.className='turn';addStamp(turn,Date.now()/1000);if(payload.question)turn.append(userRow(payload.question,''));turn.append(answer(payload.draft,payload.page,payload.streaming,payload.error));main.append(turn);}
 if(threads.length&&!payload.pending&&pageCount){
  const follow=node('div','','nextQuestions');
  for(const [title,key] of [['核对依据','verify'],['举个例子','example'],['有什么局限？','limits']])follow.append(command(title,key));
  main.append(follow);
 }
 requestAnimationFrame(()=>{if(!threads.length&&!payload.pending)scrollTo(0,0);else if(entering&&!payload.pending)main.querySelector('.turn:last-of-type')?.scrollIntoView();else if(bottom)scrollTo(0,document.documentElement.scrollHeight);else scrollTo(0,oldY);latest.hidden=bottom;});
};
latest.onclick=()=>{scrollTo({top:document.documentElement.scrollHeight,behavior:'smooth'});latest.hidden=true;};
addEventListener('scroll',()=>{latest.hidden=shownPage>=0||!main.classList.contains('dialogue')||document.documentElement.scrollHeight-innerHeight-scrollY<Math.max(100,innerHeight*0.65);},{passive:true});
function review(p){
 const y=scrollY;
 main.append(node('div','研读来源','eyebrow'),node('h3',p.title));
 p.sources.forEach((s,i)=>main.append(button('S'+(i+1)+' · '+s,()=>native('source',[i,0]),'minor')));
 const body=markdown(p.text||'正在分析…');
 const walker=document.createTreeWalker(body,NodeFilter.SHOW_TEXT), nodes=[];
 while(walker.nextNode())nodes.push(walker.currentNode);
 for(const n of nodes){
  if(n.parentElement.closest('code,pre,a,.katex'))continue;
  n.replaceWith(...n.data.split(/(\[S\d+\s+p\.\s*\d+\])/ig).map((part,i)=>{
   if(i%2===0)return part;
   const [src,page]=part.match(/\d+/g).map(Number);
   if(src<1||src>p.sources.length||page<1)return part;
   return button(part,()=>native('source',[src-1,page-1]),'citation');
  }));
 }
 main.append(body);latest.hidden=true;requestAnimationFrame(()=>scrollTo(0,y));
}

function illustration(id,data){
 const b=button('',()=>native('expand',-Number(id)),'figure');
 const img=node('img','');img.src='data:image/png;base64,'+data;img.alt='图 '+id;
 b.append(img,node('span','放大原图 ↗'));return b;
}
function formatEquations(root){
 const walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT),texts=[];
 while(walker.nextNode())if(!walker.currentNode.parentElement.closest('code,pre,.katex,a'))texts.push(walker.currentNode);
 for(const n of texts){
  const re=/([A-Za-z]+\d*)\s*=\s*\(([A-Za-z0-9_ .+−*\-]+)\)\s*\/\s*\(([A-Za-z0-9_ .+−*\-]+)\)[;；]?/g;
  let cursor=0, parts=[];
  const operand=s=>s.replace(/−/g,'-').replace(/\*/g,'\\cdot ').replace(/([a-zA-Z]+)_?(\d*)/g,(_,a,b)=>'\\mathrm{'+a+'}'+(b?'_{'+b+'}':''));
  for(const m of n.data.matchAll(re)){
   const eq=node('span','','equation');
   try{katex.render(operand(m[1])+'=\\dfrac{'+operand(m[2])+'}{'+operand(m[3])+'}',eq,{trust:false,throwOnError:true});}catch{continue}
   parts.push(n.data.slice(cursor,m.index),eq);cursor=m.index+m[0].length;
  }
  if(parts.length)n.replaceWith(...parts,n.data.slice(cursor));
 }
}
function renderNotebook(entries){
 latest.hidden=true;
 if(!entries.length)main.append(node('p','没有匹配的摘录','hint'));
 for(const [i,e] of entries.entries()){
  const sheet=node('section','','leaf');
  const bar=node('div','','leafbar');
  if(e.page>=0)bar.append(button('第 '+(e.page+1)+' 页 ↗',()=>native('page',e.page)));
  if(e.saved)bar.append(button('＋ 加入手记',()=>native('excerpt',i)));
  if(e.title)sheet.append(node('h2',e.title));
  const body=markdown(e.text);cite(body);
  sheet.append(bar,body);main.append(sheet);
 }
}
function inspectVisual(p,tables){
 const isTable=p.rawID?.startsWith('T')||p.expanded>=0;
 const png=p.rawPNG||(p.expanded<0&&p.figures?.[-p.expanded]);
 const target=png?node('img',''):p.expanded<0?[...main.querySelectorAll('.figure img')].find(i=>i.alt==='图 '+(-p.expanded)):tables[p.expanded];
 const pattern=isTable?/^(?:table|表)\s*(\d+)/i:/^(?:figure|fig\.?|图)\s*(\d+)/i;
 const lines=s=>(s||'').replace(/!\[([^\n]+?)\]\((?:figure|fig|image)?\)/gi,'$1').replace(/^\s*#{1,6}\s*/gm,'').replace(/\*\*/g,'').split('\n').map(x=>x.trim());
 const original=lines(p.original),translated=lines(p.text);
 const captions=a=>a.filter(x=>pattern.test(x));
 const id=p.rawID?.replace(/^T/,'')||(isTable?captions(translated)[p.expanded]?.match(pattern)?.[1]||captions(original)[p.expanded]?.match(pattern)?.[1]:String(-p.expanded));
 const match=line=>line.match(pattern)?.[1]===id;
 function fullCaption(rows){
  const start=rows.findIndex(match);if(start<0)return '';
  let s=rows[start];
  for(const next of rows.slice(start+1,start+5)){
   if(!next||pattern.test(next)||/[.!?。！？]$/.test(s)||/^\d+\.\d+\s|^\|/.test(next))break;
   if(isTable||s.length>650)break;
   s+=s.endsWith('-')?next:' '+next;
  }
  return s;
 }
 const en=fullCaption(original),zh=fullCaption(translated);
 const label=(isTable?'表 ':'图 ')+(id||'');
 const head=node('div','','visualTools'),stage=node('div','','visualStage'),caption=node('div','','visualCaption');
 main.className='expanded';main.replaceChildren(head,stage,caption);
 latest.hidden=true;
 const close=()=>native('dismiss',0);
 document.onkeydown=e=>{if(e.key==='Escape')close()};
 head.append(node('strong',label+'  ·  第 '+(p.page+1)+' 页'));
 if(!target){head.append(button('完成',close));stage.textContent='无法定位图表，请返回原文。';return}
 if(png){target.src='data:image/png;base64,'+png;target.alt=label}
 stage.append(target);
 const photo=target.tagName==='IMG';
 let scale=1;
 const reset=button('适合窗口',()=>zoom(1));
 function zoom(z){
  scale=Math.min(5,Math.max(.6,z));reset.textContent=scale===1?'适合窗口':Math.round(scale*100)+'%';
  if(photo){
   target.style.width=Math.floor(stage.clientWidth*scale)+'px';
   target.style.maxHeight=Math.floor(stage.clientHeight*scale)+'px';
   target.style.objectFit='contain';
  }else target.style.zoom=scale;
 }
 head.append(button('−',()=>zoom(scale-.25)),reset,button('＋',()=>zoom(scale+.25)));
 const related=original.filter(x=>x!==en&&new RegExp((isTable?'Table|表':'Fig(?:ure)?[.]?|图').split('|').map(y=>y+'\\s*'+id+'(?![0-9])').join('|'),'i').test(x)).slice(0,3).join(' ');
 const describe=(name,txt)=>{
  if(!txt)return;
  const b=button(name,()=>{const content=markdown(txt);
   for(const bad of content.querySelectorAll('.katex-error')){
    const fallback=node('span','〔公式待核对〕');
    fallback.title=bad.textContent;bad.replaceWith(fallback);
   }
   caption.replaceChildren(content);head.querySelectorAll('.chosen').forEach(k=>k.classList.remove('chosen'));b.classList.add('chosen')});
  head.append(b);if(!caption.textContent)b.click();
 };
 describe('译文',zh);describe('原文',en);describe('本页提及',related);
 if(p.references?.length){
  const refs=button('正文出处',()=>{
   for(const b of head.querySelectorAll('.chosen'))b.classList.remove('chosen');
   refs.classList.add('chosen');caption.replaceChildren();
   for(const r of p.references){
    const line=node('div','');
    line.append(button('第 '+(r.page+1)+' 页 ↗',()=>native('page',r.page)),markdown(r.text));
    caption.append(line);
   }
  });
  head.append(refs);
  if(!caption.textContent)refs.click();
 }
 if(!caption.textContent)caption.hidden=true;
 if(p.parallel)head.append(button('就此提问',()=>native('askVisual',[label,en&&'原文图表说明：'+en,zh&&'机器译文（仅辅助）：'+zh,related&&'本页提及：'+related,photo?'':'提取内容：'+target.innerText].filter(Boolean).join('\n')),'solid'));
 head.append(button('完成',close));
 let drag;
 stage.onpointerdown=e=>{if(e.button!==0)return;drag=[e.clientX,e.clientY,stage.scrollLeft,stage.scrollTop];stage.setPointerCapture(e.pointerId)};
 stage.onpointermove=e=>{if(drag)stage.scrollTo(drag[2]+drag[0]-e.clientX,drag[3]+drag[1]-e.clientY)};
 stage.onpointerup=e=>{if(photo&&drag&&Math.hypot(e.clientX-drag[0],e.clientY-drag[1])<3)zoom(scale===1?2:1);drag=null};
 stage.onpointercancel=()=>drag=null;
 stage.onwheel=e=>{if(e.ctrlKey||e.metaKey){e.preventDefault();zoom(scale-e.deltaY*.01)}};
 target.draggable=false;
 new ResizeObserver(()=>zoom(scale)).observe(stage);
 requestAnimationFrame(()=>zoom(1));
}
window.renderMessages=function(p){
 if(!p)return;
 const signature=JSON.stringify(p);if(signature===lastSignature)return;lastSignature=signature;
 main.className=p.notebook?'notebook':p.parallel||p.review?'':'dialogue';
 drawPage(p);
 const tables=[...main.querySelectorAll('.table-scroll')];
 if(Number.isInteger(p.expanded)){
  inspectVisual(p,tables);
  return;
 }
 for(const [i,wrap] of tables.entries()){
  const table=wrap.querySelector('table'), heads=[...table.querySelectorAll('thead th')];
  const rows=[...table.querySelectorAll('tbody tr')];
  if(heads.length<4&&table.textContent.length<210)continue;
  const group=node('section','','records');
  group.append(button('展开整表 ↗   ·   '+rows.length+' 行 × '+heads.length+' 列',()=>native('expand',i),'wide'));
  for(const row of rows){
   const cells=[...row.cells],d=node('details',''),s=node('summary','');
   if(!cells.length)continue;
   s.append(...cells[0].childNodes);d.append(s);
   for(let k=1;k<cells.length;k++){
    const v=node('div','','field');
    v.append(node('small',heads[k]?.textContent||''),...cells[k].childNodes);d.append(v);
   }
   group.append(d);
  }
  wrap.replaceWith(group);
 }
};
