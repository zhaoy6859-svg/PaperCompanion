'use strict';
const call=(op,value='',extra={})=>window.webkit.messageHandlers.research.postMessage({op,value,...extra});
const modes=['严格原文','扩展解释','联网求证','研究推演'];
const intents=['探索文献','寻找方法','验证观点','生成综述'];
const fields=['研究区域','研究方法','数据集','空间分辨率','时间跨度','主要发现','局限'];
const criteria=['起始年','截止年','区域','方法','分辨率','数据时段','期刊或会议','研究类型','开源代码','开放数据','同行评审','开放全文'];
const terms=s=>String(s||'').toLowerCase().match(/[a-z0-9_-]{3,}|[\u4e00-\u9fa5]{2,}/g)||[];
const flat=s=>String(s||'').replace(/\s+/g,' ').trim();
const compact=s=>flat(s).replace(/\s/g,'').normalize('NFKC');
const signature=r=>flat(r.title).toLowerCase().replace(/[^\p{L}\p{N}]/gu,'');
const same=(a,b)=>a.id===b.id || (a.doi&&b.doi?a.doi.toLowerCase()===b.doi.toLowerCase():signature(a)===signature(b));
function project(q,intent){
 return {id:crypto.randomUUID(),q,intent,mode:0,queries:[q],counter:'',cols:[...fields],filters:{},rows:[],run:[],log:[],stage:0,limit:4,date:Date.now()};
}
function provenance(r){return r.local?'本机文献':r.origin||'数据库'}
function material(r){return r.pages?'全文节选 · '+r.pages+' 页':r.summary?'摘要':r.local?'书房 · 待读':'仅题录'}
function criterion(r,k,v){
 const s=flat(v).toLowerCase();
 const data=[r.title,r.summary,r.venue,r.zoteroType,...Object.values(r.cells||{}).map(c=>c.quote)].join(' ').toLowerCase();
 const m=r.screen?.filters?.[k];
 if(k==='起始年'||k==='截止年')return +r.date?((k==='起始年'?+r.date>=+s:+r.date<=+s)?'数据库确认':'不符'):'未知';
 if(k==='开放全文')return r.local||r.pages||r.pdfs?.length?'文件或链接':'未知';
 if(k==='期刊或会议')return r.venue?r.venue.toLowerCase().includes(s)?'数据库确认':'不符':'未知';
 if(k==='研究类型'&&s==='预印本'&&r.zoteroType==='preprint')return '数据库确认';
 if(k==='同行评审'&&r.zoteroType==='preprint')return '未知';
 if(!['同行评审','开放数据','开源代码'].includes(k)&&data.includes(s))return '文字命中';
 if(m?.value===v&&typeof m.match==='boolean'&&flat(m.quote).length>=5&&flat(data).includes(flat(m.quote).toLowerCase())){
  if(k==='同行评审'&&!/peer[- ]review|同行评审/i.test(m.quote))return '未知';
  return m.match?'AI 推断':'不符'
 }
 return '未知';
}
function checks(r,p){return Object.entries(p.filters).filter(([,v])=>flat(v)).map(([k,v])=>[k,criterion(r,k,v)])}
function allowed(r,p,pre=false){return checks(r,p).every(([k,x])=>x!=='不符'&&(x!=='未知'||(k!=='开放全文'&&(pre||!p.strict))))}
function add(p,r){
 const old=p.rows.find(o=>same(o,r));
 if(old){
  if(r.query)old.query=r.query;
  if(r.counter)old.counter=true;
  if(!old.summary&&r.summary)old.summary=r.summary;
  if(!old.local)old.pdfs=[...new Set([...(old.pdfs||[]),...(r.pdfs||[])])];
  if(r.local){old.local=true;old.id=r.id;old.sel=true}
  return old;
 }
 r.n=p.rows.length+1;p.rows.push(r);return r;
}
function textjson(s){
 const a=s.indexOf('{'), b=s.lastIndexOf('}');
 if(a<0||b<a)throw Error('模型未返回结构化数据，请重试或切换模型');
 return JSON.parse(s.slice(a,b+1));
}
async function ask(prompt){
 const config={endpoint:info.endpoint,model:info.model};
 const answer=await call('ask',prompt,config);
 try{return textjson(answer)}catch{
  return textjson(await call('ask','修复为一个合法 JSON 对象。不得改变原值或添加事实。\n'+answer.slice(0,14000),config))
 }
}
function note(s){p.log.unshift(s);p.log=p.log.slice(0,80);status(s)}
function needsPlan(item){
 const queries=item.queries.map(flat).filter(Boolean);
 return !queries.length||(!item.planned&&queries.length===1&&queries[0]===flat(item.q)&&!/^10\.\d+\//.test(queries[0]));
}
function resetSearch(item){
 item.run=[];item.resume='';item.report=null;
 for(const r of item.rows){delete r.screen;delete r.query;delete r.counter}
}
function recommended(r){return r.local||(r.screen?.fit!=='无关'&&Number(r.screen?.score)>=60)}
function direct(r){return r.screen?.fit==='直接研究'&&recommended(r)}
async function plan(){
 const o=await ask('为科研问题制定可执行的学术检索方案，按概念拆分中英文同义词。JSON {"targets":["目标变量的核心英文术语或同义词，每项2至3词，不含方法与相邻概念"],"concepts":["中文 · English / synonym"],"queries":["英文短检索式","同义词检索式","中文短检索式"],"counter":"专门寻找相反结论或局限的英文检索式"}。不要布尔操作符，请写 3 条英文关键词式与 1 条中文学术短语，英文每条 2–6 个词，避免逐字直译。关注学科术语、量化方法及单位，不能将原问题当作检索式。给出目标变量的学科标准英文名称和测算方法。根据具体学科和目标变量采用标准术语，区分相邻概念。任务 '+p.intent+'。问题 '+p.q);
 if(!Array.isArray(o.queries)||!o.queries.length)throw Error('缺少检索式');
 const lines=[...new Set(o.queries.map(flat).filter(v=>v&&v!==flat(p.q)))].slice(0,5);
 if(!lines.some(v=>/[a-z]{3}/i.test(v)))throw Error('未生成英文检索式，请重新规划或手动输入');
 resetSearch(p);p.targets=Array.isArray(o.targets)?o.targets.map(flat).filter(Boolean):[];
 p.queries=lines;p.planned=true;p.counter=flat(o.counter);
 p.concepts=Array.isArray(o.concepts)?o.concepts.map(flat):[];p.stage=0;
 note('检索计划已生成，请确认关键词及范围');
}
async function search(){
 const queries=[...new Set([...p.queries,p.counter].map(flat).filter(Boolean))];
 if(!queries.length)throw Error('请先填写检索式');
 let success=0;
 for(const q of queries){
  if(p.run.includes(q))continue;
  status('检索 · '+q);
  try{
   const batch=JSON.parse(await call('query',q));check();
   for(const r of batch.rows){r.counter=q===flat(p.counter);r.query=q;add(p,r)}
   success++;p.run.push(q);
   note(q+' · '+batch.rows.length+' 条'+(batch.failed.length?' · 无响应 '+batch.failed.join(' / '):''));await save();
  }catch(e){check();note('未完成 · '+q+' · '+e.message)}
 }
 if(!p.run.length&&!success)throw Error('检索没有成功，请重试或使用本机论文');
 const keys=new Set(terms(p.queries.join(' ')));
 for(const r of p.rows){
  const words=new Set(terms(r.title)), abstract=new Set(terms(r.summary));
  let score=0;
  for(const t of keys)score+=words.has(t)?5:abstract.has(t)?1:0;
  r.rank=score+(r.summary?2:0)+(r.pdfs?.length?1:0);
 }
 p.stage=1;
}
function ranked(){return [...p.rows].sort((a,b)=>Number(!!b.sel)-Number(!!a.sel)||Number(direct(b))-Number(direct(a))||(b.screen?.score??b.rank??0)-(a.screen?.score??a.rank??0))}
async function screen(){
 const items=ranked().filter(r=>!r.local&&allowed(r,p,true)&&!r.screen);
 const pool=items.filter(r=>!p.run.length||p.run.includes(r.query)||r.sel);
 const shortlist=[];
 if(pool.length>16){
  // Rerank across sources before spending the abstract budget.
  for(let offset=0;offset<pool.length;offset+=info.local?45:110){
   check();status('辨别研究主题 · '+(offset+1)+' / '+pool.length);
   const batch=pool.slice(offset,offset+(info.local?45:110));
   const o=await ask('根据研究问题挑出最多 12 篇最相关候选。优先直接研究目标变量及其测算的论文，其次可迁移方法。排除同词异义、只提背景和无关题录。只返回 JSON {"ids":[整数编号]}，按匹配度降序。问题 '+p.q+'，限定 '+JSON.stringify(p.filters)+'\n'+JSON.stringify(batch.map(r=>[r.n,r.title.slice(0,180)])));
   check();
   const chosen=(Array.isArray(o.ids)?o.ids:[]).map(id=>batch.find(r=>r.n===+id)).filter(Boolean);
   shortlist.push(chosen);
  }
 }
 const prioritized=[];
 for(let i=0;i<12;i++)for(const picks of shortlist)if(picks[i])prioritized.push(picks[i]);
 const phrases=p.targets?.length?p.targets.map(t=>t.toLowerCase()):(p.concepts||[]).slice(0,1).flatMap(c=>c.toLowerCase().match(/[a-z]+(?: [a-z]+){1,4}/g)||[]);
 const focused=pool.filter(r=>phrases.some(term=>r.title.toLowerCase().includes(term)))
  .sort((a,b)=>Number(!!b.summary)-Number(!!a.summary));
 const order=[...new Set([...focused.slice(0,5),...prioritized.slice(0,9),...pool.filter(r=>r.counter).slice(0,2),...pool.filter(r=>r.pdfs?.length).slice(0,5),...prioritized,...pool])].slice(0,16);
 for(let i=0;i<order.length;i+=4){
  const group=order.slice(i,i+4);
  status('逐篇初筛 · '+(i+1)+'–'+(i+group.length)+' / '+order.length);
  const prompt='根据提供的题录或摘要，按研究问题和限定做初筛，不能假装阅读全文。JSON {"rows":[{"n":1,"score":0,"fit":"直接研究或方法参考或无关","why":"相关原因","use":"能借鉴什么","lack":"材料无法判断什么","filters":{"区域":{"match":true,"quote":"支持或排除的逐字原文"}}}]}。仅按实际研究主题评分，关键词巧合或明显跨领域一律低于 20 分。60 分以上必须直接回应问题或提供可迁移的方法。相关性分 0–100。覆盖每一篇，不可省略。仅对明确研究目标问题的文献标直接研究，题录无法确定时从严判断。只测量相邻变量而未直接研究目标的标方法参考或无关，最多 69 分，明确指出二者差别。限定不明确时省略该键，没有明确声明不得推断经过同行评审。问题 '+p.q+'；任务 '+p.intent+'；限定 '+JSON.stringify(p.filters)+'\n';
  const o=await ask(prompt+JSON.stringify(group.map(r=>({n:r.n,title:r.title,abstract:r.summary?.slice(0,1350)}))));
  check();
  for(const result of o.rows||[]){
   const r=group.find(x=>x.n===+result.n);if(!r)continue;
   if(!['直接研究','方法参考','无关'].includes(result.fit))result.fit='相关线索';
   r.screen=result;r.screen.score=Math.min(result.fit==='方法参考'?69:result.fit==='无关'?19:100,Math.max(0,+result.score||0));
   for(const [k,m] of Object.entries(result.filters||{}))if(m&&typeof m==='object')m.value=p.filters[k];
  }
  await save();
 }
 note('已初筛 '+p.rows.filter(r=>r.screen).length+' 篇，未初筛的材料不会被当作已阅读');
}
function numbers(s){return String(s).normalize('NFKC').match(/(?:[−-]?\d+(?:\.\d+)?)(?:\s*(?:%|°|km²?|mm|cm|mg|kg|m²?|ha|MPa|Hz)(?![a-z]))?/gi)||[]}
function numeric(value,q){
 const norm=s=>compact(s).replace(/−/g,'-');
 const seen=numbers(q).map(norm);
 return numbers(value).every(x=>seen.includes(norm(x)));
}
function validCell(c,pages){
 if(!Object.hasOwn(pages,c.page)||!Number.isInteger(c.page)||typeof c.quote!=='string'||!flat(c.value)||compact(c.quote).length<9||!compact(pages[c.page]).includes(compact(c.quote)))return false;
 return numeric(c.value,c.quote);
}
function packets(pages,limit){
 const parts=[];let group={},size=0;
 for(let i=0;i<pages.length;i++){
  const text=flat(pages[i]);
  for(let j=0;j<text.length;j+=limit-180){
   const piece=text.slice(j,j+limit);
   if(size+piece.length>limit){parts.push(group);group={};size=0}
   group[i+1]=piece;size+=piece.length;
   if(j+limit>=text.length)break;
  }
 }
 if(size)parts.push(group);return parts;
}
async function verifyCells(r){
 const candidates=r.candidates||[];
 const verified={};
 for(let i=0;i<candidates.length;i+=12){
  const block=candidates.slice(i,i+12).map((c,j)=>({index:i+j,field:c.field,value:c.value,quote:c.quote}));
  status('S'+r.n+' · 复核单元格 '+Math.min(candidates.length,i+12)+' / '+candidates.length);
  const result=await ask('独立复核每个候选。仅当 quote 本身明确支持 field 的整个 value 时通过。不得借助其他条目或常识。研究区域必须直接出现地名，不能用抽样方式代替；时间跨度必须区分输入数据与研究年份；区分空间分辨率和比例尺；方法列表必须逐一提及，不能把参考文献当作本文。只返回 JSON {"accepted":[通过项的整数index]}，都不支持则为空数组。\n'+JSON.stringify(block));check();
  if(!Array.isArray(result.accepted))throw Error('矩阵复核格式不完整，请重试');
  for(const index of result.accepted){
   if(!Number.isInteger(index)||index<i||index>=i+block.length)continue;
   const c=candidates[index];if(!verified[c.field])verified[c.field]={...c};
   else if(verified[c.field].quote!==c.quote){
    verified[c.field].others||=[];
    verified[c.field].others.push({...c});
   }
  }
 }
 r.cells={...r.cells,...verified};r.complete=true;r.checked=true;r.candidateCount=candidates.length;
 delete r.candidates;
}
function fileKey(r){return r.local?r.id:JSON.stringify({id:r.id,title:r.title,authors:r.authors||[],date:r.date||'',doi:r.doi||'',pdfs:r.pdfs||[],source:r.source,zoteroType:r.zoteroType||'journalArticle'})}
function retryFullText(r){
 return !!(r.complete&&r.kind==='摘要'&&(r.local||r.pdfs?.length));
}
function accessMessage(r,error){
 const code=String(error).match(/HTTP (\d{3})/)?.[1];
 if(code)return '全文来源暂时无法访问（HTTP '+code+'）'+(r.source?'，可点「来源」查看出版社页面。':'，请稍后重试。');
 if(/missing|couldn.t be read|缺少数据/i.test(error))return '全文尚未载入，请重新打开或提取证据。';
 return error;
}
async function extract(r){
 status('载入 · S'+r.n+' '+r.title);
 let chunks,kind;
 try{
  if(!r.local&&!r.pdfs?.length)throw Error('未提供开放全文');
  const pages=await call('read',fileKey(r));check();
  delete r.openFailure;delete r.problem;
  r.pages=pages.length;chunks=packets(pages,info.local?5400:19500);kind='原文';
 }catch(e){
  check();delete r.openFailure;r.problem=accessMessage(r,e.message);
  if(retryFullText(r))return; // Keep verified abstract cells if the source is still unavailable.
  if(!r.summary){note('S'+r.n+' · '+e.message);return}
  chunks=[{0:r.summary}];kind='摘要';
 }
 if(r.kind!==kind){
  if(r.complete)p.report=null;
  r.complete=false;r.checked=false;r.done=0;r.cells={};r.invalid=0;r.kind=kind;r.candidates=[]}
 const shape=chunks.map(x=>Object.values(x).map(y=>y.length).join('-')).join('/');
 if(r.layout&&r.layout!==shape){r.done=0;r.candidates=[];r.invalid=0}
 r.layout=shape;r.total=chunks.length;r.cells||={};
 for(let i=r.done||0;i<chunks.length;i++){
  status('S'+r.n+' · '+kind+'分段研读 '+(i+1)+' / '+chunks.length);
  const prompt='每项只写引文直接证明的最小事实，不要组合多处信息，避免改写数值。请逐页提取与问题相关、属于本文自身研究的证据。页码为输入对象的数字键，0 为摘要。每个字段最多一项，缺失跳过，禁止从参考文献或作者引用的其他研究推断。JSON {"cells":[{"field":"字段名","page":1,"value":"简短中文，保留原始数字、单位和否定词","quote":"逐字复制同页连续原句，不加省略号，必须支持 value"}]}。问题 '+p.q+'。字段 '+JSON.stringify(p.cols)+'。原文\n';
  const o=await ask(prompt+JSON.stringify(chunks[i]));check();
  if(!Array.isArray(o.cells))throw Error('提取格式无效，请继续重试');
  for(const c of o.cells){
   if(!c||!p.cols.includes(c.field))continue;
   if(!validCell(c,chunks[i])){r.invalid=(r.invalid||0)+1;continue}
   if(c.field==='研究区域'&&c.value.includes('中国')&&!/China|Chinese|中国/i.test(c.quote)){r.invalid++;continue}
   if(c.field==='空间分辨率'&&/比例尺/.test(c.value)){r.invalid++;continue}
   r.candidates||=[];
   if(!r.candidates.some(x=>x.field===c.field&&x.quote===c.quote))r.candidates.push(c);
  }
  r.done=i+1;await save();
 }
 await verifyCells(r);
 if(kind==='原文')delete r.problem;
 note('S'+r.n+' · 匹配 '+Object.keys(r.cells).length+' 项，拦截 '+(r.invalid||0)+' 项引文或数值异常');
}
function evidence(){
 const ev={};
 for(const r of p.rows.filter(r=>r.sel&&r.complete)){
  p.cols.forEach((k,i)=>{const c=r.cells?.[k];if(c&&(c.page||p.mode!==0)){
   const {others,...primary}=c,key='S'+r.n+'E'+(i+1);
   ev[key]={...primary,n:r.n,online:!r.local};
   (others||[]).forEach((alt,j)=>ev[key+'A'+(j+1)]={...alt,n:r.n,online:!r.local})
  }})
 }
 return ev;
}
function bound(claim,ev){
 return typeof claim?.text==='string'&&Array.isArray(claim.ids)&&claim.ids.length&&claim.ids.every(id=>Object.hasOwn(ev,id))&&numeric(claim.text,claim.ids.map(id=>ev[id].quote).join(' '));
}
function networkEdges(){
 const rows=p.rows.filter(r=>r.sel),edges=[];
 for(const a of rows)for(const b of rows)if(a!==b){
  if((a.references||[]).some(ref=>ref===b.id||b.doi&&ref.toLowerCase()===b.doi.toLowerCase()))edges.push({a:a.n,b:b.n,type:'引用',text:'数据库参考文献匹配'});
  if(a.n<b.n)for(const k of ['研究方法','数据集','空间分辨率','研究区域']){
   const left=a.cells?.[k],right=b.cells?.[k];if(!left||!right)continue;
   const set=new Set(left.quote.match(/\b[A-Z][A-Z0-9_-]{2,}\b/g)||[]);
   const match=(right.quote.match(/\b[A-Z][A-Z0-9_-]{2,}\b/g)||[]).find(t=>set.has(t));
   const ids=[a,b].map(r=>'S'+r.n+'E'+(p.cols.indexOf(k)+1));
   const units=t=>t.value.match(/\b\d+(?:\.\d+)?\s*(?:km|m)\b/gi)||[];
   if(k==='空间分辨率'){
    const overlap=units(left).find(v=>units(right).map(compact).includes(compact(v)));
    if(overlap)edges.push({a:a.n,b:b.n,type:'分辨率数值相同',text:overlap+' · 需核对原始与重采样尺度',ids});
    continue
   }
   if(k==='研究区域'){
    if([left,right].every(c=>/\bChina\b|中国/i.test(c.quote)))edges.push({a:a.n,b:b.n,type:'区域线索',text:'均提及中国，研究范围可能不同',ids});
    continue
   }
   if(match||compact(left.value)===compact(right.value))edges.push({a:a.n,b:b.n,type:'共同'+k,text:match||left.value,ids});
  }
 }
 return edges.concat(p.report?.edges||[]);
}
async function synth(){
 const ev=evidence(), ids=Object.keys(ev);
 if(p.mode===2&&!Object.values(ev).some(c=>c.online))throw Error('联网资料未匹配到有效引文，不能作出联网结论');
 if(!ids.length)throw Error('没有可用证据。严格原文需要可读取的全文，请检查矩阵');
 const question=p.q+' · '+p.intent;
 const rows=p.rows.filter(r=>r.sel&&r.complete);
 const picked=[];
 for(let i=0;i<p.cols.length;i++)for(const r of rows){
  const key='S'+r.n+'E'+(i+1);if(ev[key])picked.push(key)
 }
 picked.push(...ids.filter(id=>id.includes("A")));
 const pool={};let size=0;
 for(const key of picked){const line=JSON.stringify(ev[key]);if(size+line.length>(info.local?5800:28500))break;pool[key]=ev[key];size+=line.length}
 if(p.mode===2&&!Object.values(pool).some(c=>c.online))throw Error('当前上下文未容纳联网证据，请减少所选论文后重试');
 const prompt='围绕研究问题，综合证据并主动寻找矛盾、反例、方法改进与研究空白。只使用给出的证据 ID，摘要不可当作全文。相邻指标与目标变量必须区分，不得把可借鉴的方法说成对目标变量的直接测量，缺少直接证据时明确写入 gaps。JSON {"claims":[{"text":"一条中文发现，限定研究条件，不在正文写编号","ids":["S1E1"]}],"edges":[{"a":1,"b":2,"type":"结论相似或发现分歧或方法改进","text":"关系依据","ids":["S1E1","S2E1"]}],"gaps":["尚缺什么证据"],"extra":["附加内容"]}。关系必须有双方依据。不可把可组合或不同方法当作改进。gaps 只能陈述本批证据缺失之处，不得宣称整个领域没有研究。模式 '+modes[p.mode]+'。'+['仅依据全文，extra 为空','extra 仅放背景知识，不可充当论文发现','请比较本机资料与联网资料，列出反例或明确未找到，extra 为空','extra 只放可证伪假设、验证步骤和可能的混杂因素，不宣称事实'][p.mode]+'。问题 '+question+'\n';
 status('综合已匹配引文 · '+Object.keys(pool).length+' / '+ids.length+' 项');
 const o=await ask(prompt+JSON.stringify(pool));check();
 const claims=(o.claims||[]).filter(c=>bound(c,pool));
 const edges=(o.edges||[]).filter(c=>bound(c,pool)&&c.a!==c.b&&
 (c.type!=='方法改进'||c.ids.some(id=>/improv|extend|outperform|改进|优于/i.test(pool[id].quote)))&&[c.a,c.b].every(n=>c.ids.some(id=>ev[id].n===n))&&['结论相似','发现分歧','方法改进'].includes(c.type));
 const items=[...claims,...edges],pass=new Set(),warnings=[];
 for(let i=0;i<items.length;i+=4){
  const block=items.slice(i,i+4).map((c,j)=>({index:i+j,statement:(c.type?c.type+' · ':'')+c.text,quotes:c.ids.map(id=>({source:pool[id].n,quote:pool[id].quote}))}));
  status('独立复核 · 逐项检查数字、方向、样本与支持程度');
  const v=await ask('你是独立审稿人。逐项审查 statement 是否完全由附带 quotes 支持。数字、单位、主语、否定、因果、比较对象、范围不符或证据不足均拒绝。JSON {"checks":[{"index":0,"supported":true,"reason":"简短理由"}]}。材料\n'+JSON.stringify(block));check();
  for(const c of v.checks||[])if(c.supported===true&&block.some(x=>x.index===c.index))pass.add(c.index);
 }
 for(const [i,c] of items.entries())if(!pass.has(i))warnings.push(c.text);
 p.report={claims:claims.filter((c,i)=>pass.has(i)),edges:edges.filter((c,i)=>pass.has(i+claims.length)),gaps:(o.gaps||[]).map(flat),extra:[1,3].includes(p.mode)?(o.extra||[]).map(flat):[],mode:p.mode,model:info.model,used:Object.keys(pool).length,total:ids.length,rejected:warnings.length+(o.claims||[]).length-claims.length,time:new Date().toLocaleString(),online:[...new Set(Object.values(pool).filter(x=>x.online).map(x=>x.n))]};
 p.stage=4;note('报告已生成，模型复核不能代替研究者判断');
}
