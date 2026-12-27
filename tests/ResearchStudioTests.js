const assert=require('node:assert/strict');
const vm=require('node:vm');
const fs=require('node:fs');
const fixture={
 console,assert,crypto:require('node:crypto').webcrypto,info:{local:true},
 save:async()=>{},status:()=>{},check:()=>{},
 window:{webkit:{messageHandlers:{research:{postMessage:async m=>fixture.respond(m)}}}}
};
vm.runInNewContext(fs.readFileSync('Resources/Chat/studio-core.js','utf8')+String.raw`
(async()=>{
 let p=project('分辨率','验证观点');globalThis.p=p;
 assert(needsPlan(p));assert(!needsPlan(project('10.1234/test','探索文献')));
 assert(!recommended({screen:{score:59}}));assert(recommended({screen:{score:60}}));
 assert(!recommended({screen:{score:99,fit:'无关'}}));
 const old=project('test','寻找方法');
 const prev=add(old,{id:'old',title:'t',query:'old',sel:true,screen:{score:88}});
 resetSearch(old);assert(prev.sel&&!prev.screen&&!prev.query);
 add(old,{id:'old',title:'t',query:'new'});assert.equal(prev.query,'new');
 const a=add(p,{id:'a',title:'A',doi:'10.1/a',sel:true,local:true});
 const b=add(p,{id:'b',title:'B',doi:'10.1/b',sel:true,references:['10.1/a']});
 assert.equal(add(p,{id:'b2',title:'b',doi:'10.1/B'}),b);
 assert.equal(p.rows.length,2);
 assert.equal(networkEdges()[0].type,'引用');
 const split=packets(['A'.repeat(11000),'tail'],5400);
 assert.equal(split.length,3);assert.equal(split[2][2],'tail');
 const quote='Classification resolution was 30 m in China.';
 const c={field:'空间分辨率',quote,page:1,value:'30 m'};
 assert(validCell(c,{1:quote}));assert(!validCell(c,{2:quote}));
 assert(!validCell({...c,value:'30 km'},{1:quote}));
 assert(!validCell({...c,quote:'Some other statement'},{1:quote}));
 assert(!bound({ids:['S9E1'],text:'30 m'},{}));
 p.filters={'起始年':'2018'};a.date='1999';assert(!allowed(a,p));assert(allowed(b,p));
 p.strict=true;assert(!allowed(b,p));p.filters={};
 console.log('PASS: DOI, relation, year, unknown, chunk coverage, quote, units, source binding');
 const legacy={id:'old',n:5,title:'old',complete:true,kind:'摘要',summary:'saved',cells:{old:1},pdfs:['https://example.org/a.pdf']};
 assert(retryFullText(legacy));
 const original=p.report={saved:true};
 globalThis.respond=m=>{assert.equal(m.op,'read');throw Error('全文来源 返回 HTTP 503')};
 await extract(legacy);
 assert.equal(legacy.cells.old,1);assert.equal(p.report,original);assert.match(legacy.problem,/503/);
 globalThis.respond=m=>m.op==='read'?[quote]:'{"cells":[]}';
 await extract(legacy);
 assert.equal(legacy.kind,'原文');assert(!retryFullText(legacy));assert(!legacy.problem);
 assert(!legacy.cells.old);assert.equal(p.report,null);
 console.log('PASS: retry saved abstracts, preserve failed reads, invalidate stale report on upgrade');
 let calls=0;
 globalThis.respond=m=>{
  if(m.op==='read')return [quote];
  calls++;
  if(m.value.startsWith('独立复核'))return '{"accepted":[0]}';
  return JSON.stringify({cells:[c,{...c,field:'研究区域',value:'美国'},{...c,value:'300 m'}]});
 };
 await extract(a);
 assert.equal(calls,2);assert.equal(a.invalid,1);assert(a.checked);assert.equal(Object.keys(a.cells).length,1);
 b.complete=true;b.cells={'空间分辨率':{...c,page:0}};
 assert.equal(Object.keys(evidence()).length,1);
 p.mode=2;assert.equal(Object.keys(evidence()).length,2);
 assert(networkEdges().some(x=>x.type==='分辨率数值相同'));
 globalThis.respond=m=>m.value.startsWith('你是独立审稿人')?'{"checks":[{"index":0,"supported":true}]}':JSON.stringify({
  claims:[{text:'30 m',ids:['S1E4']},{text:'超出证据的推断',ids:['S2E4']},{text:'60 m',ids:['S1E4']},{text:'虚假论文',ids:['S3E4']}],extra:['背景']});
 await synth();assert.equal(p.report.claims.length,1);assert.equal(p.report.rejected,3);assert.equal(p.report.extra.length,0);
 p.mode=3;await synth();assert.equal(p.report.extra[0],'背景');
 const long={n:4,local:true,id:'mock',title:'mock'};
 let count=0;
 globalThis.respond=m=>{
  if(m.op==='read')return ['x'.repeat(5000),'y'.repeat(5000)];
  count++;
  if(count===2)throw Error('paused');
  return '{"cells":[]}';
 };
 await assert.rejects(()=>extract(long),/paused/);
 assert.equal(long.done,1);assert(!long.complete);
 await extract(long);
 assert.equal(long.done,2);assert.equal(count,3);
 console.log('PASS: resume after interrupted extraction skips finished chunks');
 console.log('PASS: semantic gate, abstract exclusion, cross-paper synthesis, unsupported claims and mode isolation');
})()
`,fixture).catch(e=>{console.error(e);process.exitCode=1});
