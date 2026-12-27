import AppKit
import WebKit

@main struct StudioWebTests {
 @MainActor static func main() throws {
    _ = NSApplication.shared
    let config=WKWebViewConfiguration()
    let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Chat")
    let bridge = #"""
    window.webkit={messageHandlers:{research:{postMessage:async m=>{
      if(m.op==='info')return {papers:[],model:'fixture',ready:true};
      if(m.op==='load')return '[]';
      if(m.op==='jump'){
        window.requested=JSON.parse(m.value);
        if(window.offline)throw Error('全文来源 返回 HTTP 503');
        return true;
      }
      if(m.op==='save')window.saved=m.value;
      if(m.op==='stop'){window.halt?.();return true}
      if(m.op==='query')return new Promise((resolve,reject)=>window.halt=()=>reject(Error('paused')));
    }}}}
    """#
    config.userContentController.addUserScript(WKUserScript(source:bridge,injectionTime:.atDocumentStart,forMainFrameOnly:true))
    let web=WKWebView(frame:NSRect(x:0,y:0,width:960,height:620),configuration:config)
    let w=NSWindow(contentRect:web.frame,styleMask:[.titled],backing:.buffered,defer:false)
    w.contentView=web;w.makeKeyAndOrderFront(nil)
    web.loadFileURL(root.appendingPathComponent("studio.html"),allowingReadAccessTo:root)
    RunLoop.main.run(until:Date().addingTimeInterval(1.7))
    var done=false
    let js = #"""
    const delay=()=>new Promise(ok=>setTimeout(ok,60));
    const ensure=(ok,s)=>{if(!ok)throw Error(s)};
    ensure(document.querySelector('.compose'),'landing');
    ensure(document.querySelector('.globe')&&!foot.innerText.trim()&&!document.body.innerText.includes('你的文献'),'quiet landing');
    const field=document.querySelector('.compose input');
    field.value='China 30 m';field.dispatchEvent(new Event('input'));
    document.querySelector('.compose button').click();await delay();
    ensure(p.q==='China 30 m'&&JSON.parse(saved)[0].q===p.q,'save');
    ensure(needsPlan(p)&&!document.body.innerText.includes('仅检索'),'plan first');
    filterPanel();
    const switches=dialog.querySelectorAll('[role=switch]'),type=dialog.querySelector('select');
    ensure(switches.length===4&&type.options.length===4&&getComputedStyle(type).webkitAppearance==='none','custom controls');
    ensure(dialog.scrollHeight<=dialog.clientHeight+1,'no overflow');
    switches[1].click();type.value='综述';type.dispatchEvent(new Event('change'));
    dialog.querySelector('.primary').click();await delay();
    ensure(p.filters['开放数据']==='需要'&&p.filters['研究类型']==='综述','apply filters');
    filterPanel();ensure(dialog.querySelectorAll('[role=switch]')[1].checked,'restore switch');
    [...dialog.querySelectorAll('button')].find(b=>b.textContent==='重置').click();await delay();
    ensure(Object.keys(p.filters).length===0,'clear filters');
    p.queries=['soil retention'];p.planned=true;
    let task=run(search);await delay();foot.querySelector('button').click();await task;
    ensure(!busy&&paused&&notice.includes('暂停'),'pause');
    let a=add(p,{title:'test',id:'a',sel:true,local:true,complete:true,cells:{'研究区域':{page:3,field:'研究区域',value:'中国',quote:'Study area is China'}}});
    add(p,{title:'irrelevant',id:'x',screen:{score:10}});
    move(1);ensure(!main.innerText.includes('irrelevant'),'hide low scores');
    move(2);document.querySelector('td button').click();await delay();
    ensure(dialog.open&&dialog.innerText.includes('Study area is China'),'matrix');
    close();move(3);ensure(document.querySelector('canvas'),'graph');
    p.report={mode:0,time:'now',model:'test',extra:[],claims:[{text:'test',ids:['S1E1']}],gaps:[],edges:[],used:1,total:1,rejected:0};
    move(4);ensure(markdownReport().includes('[S1E1]')&&markdownReport().includes('Study area is China'),'export');
    const remote=add(p,{title:'remote',id:'online',sel:true,pdfs:['https://example.org/paper.pdf'],source:'https://example.org'});
    activePaper=remote.n;move(1);
    const clickTitle=async label=>{
      [...main.querySelectorAll('button')].find(b=>b.textContent.includes(label)).click();
      await delay();
    };
    window.offline=true;await clickTitle('阅读全文');
    ensure(window.requested.zoteroType==='journalArticle'&&window.requested.id==='online','remote metadata');
    ensure(main.innerText.includes('503')&&main.innerText.includes('浏览器查看来源'),'publisher fallback');
    window.offline=false;await clickTitle('重试全文');
    ensure(!remote.openFailure&&!main.innerText.includes('503')&&!busy,'recovery');
    return true
    """#
    web.callAsyncJavaScript(js,arguments:[:],in:nil,in:.page){ result in
        switch result {case .success(let v):done=(v as? Bool)==true
        case .failure(let e):print("FAIL",e);done=false}
    }
    let until=Date().addingTimeInterval(4)
    while !done && Date()<until {RunLoop.main.run(until:Date().addingTimeInterval(0.05))}
    if !done {exit(1)}
    print("PASS: WebKit project, save, pause, matrix detail, graph and Markdown evidence export")
 }
}
