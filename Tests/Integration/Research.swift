import AppKit
import SwiftUI
import WebKit
import JavaScriptCore

/// Runs only inside the separate QA helper. Fixtures stay offline.
@MainActor func researchChecks(_ folder:URL,windows:URL?=nil) async throws {
    let files=FileManager.default
    try files.createDirectory(at:folder,withIntermediateDirectories:true)
    let location=folder.appendingPathComponent("test-\(UUID().uuidString).sqlite")
    let runtime=try ResearchRuntime(url:location),js=runtime.context
    func fixture(_ name:String)throws->String{
        try String(contentsOfFile:"Tests/Fixtures/"+name,encoding:.utf8)
    }
    func check(_ ok:Bool,_ name:String)throws{
        guard ok else {throw AIError("FAIL "+name)}
        print("OK",name)
    }
    func eval(_ text:String)throws->JSValue {
        guard let answer=js.evaluateScript(text),js.exception==nil else {throw AIError("脚本测试失败 "+(js.exception?.toString() ?? ""))}
        return answer
    }
    try sourceChecks()
    try rankChecks()
    let raw=try fixture("Regression.json")
    _=try eval(try fixture("Replay.js"))
    let result=try eval("replay(ResearchCore,\(raw),ResearchWord,ResearchDesk)")
    try check(result.toArray()?.count==16,"R01…R16 in JavaScriptCore")
    _=try eval(try fixture("Quality.js"))
    print("OK JSCore quality",try eval("JSON.stringify(quality(ResearchCore,ResearchDesk,ResearchWord))").toString() ?? "")
    let cases=(try JSONSerialization.jsonObject(with:Data(raw.utf8)) as! [String:Any])["cases"] as! [[String:Any]]
    func entry(_ i:Int)->[String:Any]{cases[i-1]["input"] as! [String:Any]}
    let urls=entry(1)["urls"] as! [String]
    let a=urls.enumerated().map{n,u in WebHit(title:"swiftlang",snippet:"",url:URL(string:u)!,id:u,
                                             evidence:[MatchEvidence(engine:n==1 ? .bing:.github,term:"swiftlang",level:.mention)])}
    let model=SearchModel{key in SearchPage(hits:a.filter{$0.sources.contains(key.engine)})}
    model.input="swiftlang";model.engines=[.github,.bing];model.start()
    while model.running {try await Task.sleep(for:.milliseconds(15))}
    try check(model.hits.count==2 && model.hits.flatMap(\.observations).count==3,"Swift R01 raw observations")
    let two=entry(2)["urls"] as! [String]
    let hits=two.map{u in WebHit(title:"文章",snippet:"",url:URL(string:u)!,id:Report.clean(u)!.absoluteString,evidence:[.init(engine:.bing,term:"article",level:.mention)])}
    let evidence=EvidenceSet(hits,incomplete:false)
    try check(WebHit.batch(hits).rows.count==2 && evidence.items.map(\.url)==two && !evidence.prompt(goal:"").contains("example.org"),"Swift R02 local URLs only")
    let papers=try AcademicIndex.page(JSONSerialization.data(withJSONObject:entry(3)),term:"Sample").hits
    try check(EvidenceSet(papers,incomplete:false).items.first?.url=="https://openalex.org/W1234567890","Swift R03 trusted work")
    let address=entry(4)["url"] as! String
    var batch=Batch()
    batch.put(address,origin:.bing,kind:.web)
    batch.put(address,origin:.so,kind:.web)
    try check(batch.merged(with:[]).list.first?.origins==[.bing,.so],"Swift R04 preserve both origins")
    let old=Report.read(entry(5)["csv"] as! String).first
    try check(old?.review == .mine && old?.origins==[.bing,.so],"Swift R05 legacy CSV")
    let input=entry(6)
    let query=input["query"] as! [String:Any],clues=query["clues"] as! [String:String]
    var echoed=WebHit(title:input["public_title"] as! String,snippet:input["public_snippet"] as! String,url:URL(string:address)!,id:address,evidence:[.init(engine:.bing,term:"swiftlang",level:.mention)])
    LocalClues(region:clues["place"]!,organization:clues["organization"]!).apply(&echoed)
    let prompt=EvidenceSet([echoed],incomplete:false).prompt(goal:"")
    try check(!clues.values.contains(where:prompt.contains) && echoed.title.contains(clues["organization"]!),"Swift R06 echoed clues")
    for i in 7...9 {
        let report=AnalysisReport(evidence:EvidenceSet([echoed],incomplete:false),provider:"测试",body:entry(i)["body"] as! String,date:Date())
        try check(report.warning != nil,"Swift R0\(i) citation guard")
    }
    var exchange=[Any]()
    for i in 1...10 {
        try runtime.desktop("new",["discard":true])
        let url="https://example.org/public?article=\(i)"
        let row:[String:Any]=["engine":"bing","title":"合成案例 \(i)","url":url,"snippet":"Synthetic only","word":"Project"]
        try runtime.call("record",["rows":[row],"words":["Project"]])
        let id=try runtime.desktop("save",["name":"跨端样例 \(i)","objective":"验证公开示例"]) as! String
        let rawText="公开示例 \(i) · 中文与 English"
        let state:[String:Any]=["public":true,"top":true,"html":true,"capturedNav":1,"currentNav":1,"opened":url,"current":url]
        try runtime.call("capture",["guard":state,"url":url,"selection":["exact":rawText,"start":0,"end":rawText.utf16.count]])
        let q=try runtime.call("keep",["guard":state]) as! String
        let cid=try runtime.desktop("revise",["text":rawText,"links":[["quote":q,"version":1,"relation":"支持"]]]) as! String
        try runtime.desktop("confirm",["id":cid,"rev":1,"human":true])
        let parts=try runtime.call("word") as! [String:Any]
        if i==1 {try ReportDocument.saveParts(parts["parts"] as! [String:String],at:folder.appendingPathComponent("Mac-report.docx"))}
        try runtime.call("archive",["revision":parts["revision"]!])
        let data=try runtime.call("json") as! String
        exchange.append(try JSONSerialization.jsonObject(with:Data(data.utf8)))
        let again=try ResearchRuntime(url:location)
        try again.desktop("open",["id":id])
        let stateAfter=try again.call("state") as! [String:Any]
        try check(stateAfter["confirmed"] as? Int==1 && stateAfter["quotes"] as? Int==1,"SQLite reopen \(i)")
        let refresh=try again.call("loadFile",["text":data,"csv":false]) as! [String:Any]
        try check(refresh["confirmed"] as? Int==0 && refresh["reports"] as? Int==1,"external confirmation reset \(i)")
        try again.desktop("importNow",["confirmed":true,"discard":true])
        try check((try again.call("due") as! [Any]).isEmpty,"no startup requests after import \(i)")
        do{try again.call("loadFile",["text":"{\"schema\":3","csv":false]);throw AIError("Incomplete import accepted")}
        catch let e as AIError {if e.message.hasPrefix("Incomplete"){throw e}}
        try check((try again.call("state") as! [String:Any])["sources"] as? Int==1,"failed import unchanged \(i)")
    }
    try JSONSerialization.data(withJSONObject:exchange,options:[.sortedKeys,.withoutEscapingSlashes]).write(to:folder.appendingPathComponent("MacProjects.json"))
    if let windows {
        let rows=try JSONSerialization.jsonObject(with:Data(contentsOf:windows)) as! [[String:Any]]
        try check(rows.count==10,"ten Windows project fixtures")
        for (i,p) in rows.enumerated(){
            _=try runtime.call("loadFile",["csv":false,"text":try ResearchRuntime.encode(p)])
            try runtime.desktop("importNow",["confirmed":true,"discard":true])
            let view=try runtime.desktop("view") as! [String:Any]
            let obj=view["project"] as! [String:Any],quotes=obj["quotes"] as! [[String:Any]]
            try check((obj["reports"] as? [Any])?.count==1 && quotes.first?["exact"] as? String=="公开示例 \(i+1) · 中文与 English" && quotes.first?["remote"] as? Bool==false,"Windows → macOS \(i+1)")
        }
    }
    try await webChecks(folder,model:model,service:runtime)
    print("PASS Research runtime")
}

@MainActor private func webChecks(_ folder:URL,model:SearchModel,service:ResearchRuntime) async throws {
    let app=NSApplication.shared
    app.setActivationPolicy(.accessory)
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1180,height:750),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    window.isReleasedWhenClosed=false;window.alphaValue=0.01
    let browser=WKWebView(frame:window.contentView!.bounds)
    window.contentView=browser;window.orderFrontRegardless()
    defer {window.orderOut(nil)}
    let expression=try ResearchRuntime.script("ResearchCapture")
    for n in 1...20{
        let words=n%2==1 ? "发布说明 \(n) 仍处于预览阶段。":"Release \(n) is a preview."
        let code=n%4==0 ? "<pre><code>swift build -c release</code></pre>":""
        let html="<html><body><nav>Menu noise \(n)</nav><main><h1>Release</h1><p id='fact'>\(words)</p>\(code)<p>Next</p></main></body></html>"
        browser.loadHTMLString(html,baseURL:nil)
        for _ in 0..<100 {
            try await Task.sleep(for:.milliseconds(20))
            if !browser.isLoading,let v=try? await browser.evaluateJavaScript("document.getElementById('fact')?.innerText") as? String,v==words{break}
        }
        let result=try await browser.callAsyncJavaScript("return ("+expression+")('body')",arguments:[:],in:nil,contentWorld:.defaultClient) as? [String:Any]
        guard let text=result?["text"] as? String,text.contains(words),!text.contains("Menu noise"),code.isEmpty || text.contains("swift build") else{throw AIError("正文提取异常 \(n)")}
        _=try await browser.evaluateJavaScript("var r=document.createRange(); r.selectNodeContents(document.querySelector('#fact'));getSelection().removeAllRanges();getSelection().addRange(r);true")
        let selected=try await browser.callAsyncJavaScript("return ("+expression+")('selection')",arguments:[:],in:nil,contentWorld:.defaultClient) as? [String:Any]
        guard let block=selected?["selection"] as? [String:Any],block["exact"] as? String==words else{throw AIError("选区提取失败 \(n)")}
        let read=try ResearchProbe.text(html)
        guard read.contains(words),!read.contains("Menu noise") else{throw AIError("订阅正文回放失败")}
    }
    print("OK WebKit body and selection 20/20 including 5 code pages")
    let controller=ResearchController(runtime:service)
    let report=ReportSession()
    controller.attach(model:model,analysis:report)
    let host=NSHostingView(rootView:ResearchSurface(controller:controller).frame(width:1180,height:750))
    window.contentView=host
    func findWeb(_ view:NSView)->WKWebView?{
        if let v=view as? WKWebView{return v}
        return view.subviews.compactMap(findWeb).first
    }
    for _ in 0..<180{
        try await Task.sleep(for:.milliseconds(40))
        if let web=findWeb(host),let value=try? await web.evaluateJavaScript("document.body?.dataset.ready") as? String,value=="true" {
            _=try await web.evaluateJavaScript("document.querySelector('[data-do=tab][data-id=claims]').click();true")
            try await Task.sleep(for:.milliseconds(350))
            let display=try await web.evaluateJavaScript("document.body.innerText.includes('原文证据与出处')") as? Bool
            guard display==true else {throw AIError("工作台结论页未显示。")}
            let image=try await web.takeSnapshot(configuration:nil)
            let png=NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
            try png.write(to:folder.appendingPathComponent("MacWorkspace.png"))
            print("OK native WKWebView bridge and claims view")
            try await workspaceTabs(web,folder:folder,controller:controller,service:service)
            return
        }
    }
    throw AIError("工作台启动失败")
}

@MainActor private func workspaceTabs(_ web:WKWebView,folder:URL,controller:ResearchController,service:ResearchRuntime)async throws{
    func verify(_ code:String,_ stage:String)async throws{
        let ok=try await web.evaluateJavaScript(code)
        guard ok as? Bool==true else{throw AIError("FAIL "+stage)}
        print("OK",stage)
    }
    func screenshot(_ name:String)async throws{
        try await Task.sleep(for:.milliseconds(220))
        let image=try await web.takeSnapshot(configuration:nil)
        let png=NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
        try png.write(to:folder.appendingPathComponent(name+".png"))
    }
    let before=try service.call("json") as! String
    try await verify("""
        document.querySelector('[data-do=tab][data-id=privacy]').click();
        !document.getElementById('privacyConsent').checked && document.getElementById('privacyPhone').matches(':disabled')
        && document.getElementById('privacyRun').disabled
        ""","Privacy starts locked")
    try await Task.sleep(for:.milliseconds(100))
    try await screenshot("MacPrivacyPolicy")
    try await verify("""
        document.getElementById('privacyConsent').click();
        document.getElementById('privacyCountry').value='US';
        document.getElementById('privacyPhone').value='202-555-0143';
        document.getElementById('privacyEmail').value='demo@example.org';
        document.getElementById('privacyPaste').value='Demo +1 (202) 555-0143\\nMail demo@example.org';
        document.getElementById('privacyRun').click();
        document.getElementById('privacyResults').innerText.includes('2 项') &&
        !document.getElementById('privacyResults').innerText.includes('demo@example.org')
        ""","Two synthetic matches, no unmasked results")
    try await verify("""
        var offlineFiles=new DataTransfer();
        offlineFiles.items.add(new File(['demo@example.org,+1 202-555-0143'],'synthetic.csv',{type:'text/csv'}));
        document.getElementById('privacyFile').files=offlineFiles.files;
        document.getElementById('privacyFile').dispatchEvent(new Event('change',{bubbles:true}));true
        ""","Select synthetic CSV")
    try await Task.sleep(for:.milliseconds(250))
    try await verify("""
        document.getElementById('privacyRun').click();
        document.querySelector('#privacyTasks input').click();
        document.getElementById('privacyPriority').innerText.includes('本机文件') &&
        document.getElementById('privacyProgress').innerText.includes('1 / 3') &&
        !document.body.innerText.includes('synthetic.csv')
        ""","CSV overlap, hidden file name and ephemeral actions")
    try await screenshot("MacPrivacy")
    try await verify("""
        var priorEmail=document.getElementById('privacyEmail');
        document.querySelector('[data-do=tab][data-id=scholar]').click();
        !priorEmail.value && !document.getElementById('privacyEmail') && !!document.getElementById('scholarQuery')
        ""","Changing tabs clears privacy inputs")
    guard try service.call("json") as? String==before else{throw AIError("Privacy modified project")}
    var used=false
    controller.scholarFixture={requests in
        used=true
        precondition(requests.allSatisfy{ScholarIndex.accepts(URL(string:$0["url"]!)!,engine:$0["engine"]!)})
        let doc:[String:Any]=["title":["数字图书馆开放获取研究（演示）"],"author":[["given":"A.","family":"Example"]],
          "DOI":"10.1234/demo.24","type":"journal-article","container-title":["文献研究示例"],"published":["date-parts":[[2024]]]]
        let other:[String:Any]=["title":["公共学术索引的覆盖范围（演示）"],"type":"proceedings-article","DOI":"10.1234/demo.23","published":["date-parts":[[2023]]]]
        let work:[String:Any]=["title":"数字图书馆开放获取研究（演示）","doi":"https://doi.org/10.1234/demo.24",
            "id":"https://openalex.org/W1234567890","authorships":[["author":["display_name":"A. Example"]]],
            "publication_year":2024,"type":"article","primary_location":["source":["display_name":"文献研究示例","type":"journal"]],
            "open_access":["is_oa":true],"cited_by_count":12]
        return [["engine":"crossref","body":["message":["items":[doc,other]]]],["engine":"alex","body":["results":[work]]]]
    }
    try await Task.sleep(for:.milliseconds(100))
    try await verify("""
        document.getElementById('scholarQuery').value='demo@example.org';
        document.getElementById('scholarSubmit').click();true
        ""","Local query rejection")
    try await Task.sleep(for:.milliseconds(150))
    guard !used else{throw AIError("Sensitive query sent")}
    try await verify("""
        document.getElementById('message').hidden=true;
        document.getElementById('scholarQuery').value='开放获取';
        document.getElementById('scholarSubmit').click();true
        ""","Scholar search via isolated native bridge")
    for _ in 0..<80{
        try await Task.sleep(for:.milliseconds(50))
        if try await web.evaluateJavaScript("!!document.getElementById('scholarAdd')") as? Bool==true{break}
    }
    try await verify("""
        document.querySelectorAll('#scholarList button').length===2 && document.querySelectorAll('.schSource').length===2
        ""","DOI merge and per-source display")
    try await screenshot("MacScholar")
    try await verify("""
        document.getElementById('scholarOa').click();document.querySelectorAll('#scholarList button').length===1
        ""","Local OA filter")
    try await verify("document.getElementById('scholarAdd').click(); true","Add a selected paper")
    try await Task.sleep(for:.milliseconds(450))
    let after=try service.call("json") as! String
    guard after.contains("10.1234/demo.24"),!after.contains("10.1234/demo.23"),!after.contains("demo@example.org") else{
        throw AIError("Unselected data persisted")
    }
    try await verify("""
        document.querySelector('[data-do=tab][data-id=privacy]').click();
        !document.getElementById('privacyConsent').checked && !document.getElementById('privacyPhone').value
        ""","New privacy visit needs consent")
}
