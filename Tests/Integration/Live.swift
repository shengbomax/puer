import AppKit
import WebKit

// Optional release QA only. No saved user configuration, project database, API key,
// live AI call, result-page bypass or background retry of a challenge.
@MainActor func publicCheck(_ mode:String,folder:URL)async throws {
    precondition(Bundle.main.bundleIdentifier=="top.shengbomax.puer.mac.qa")
    switch mode {
    case "--google-once":
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let mark=folder.appendingPathComponent("google-attempted.txt")
        try Data("swiftlang".utf8).write(to:mark,options:[.withoutOverwriting])
        let model=SearchModel()
        precondition(!model.engines.contains(.google) && !model.engines.contains(.github))
        model.input="swiftlang";model.engines=[.google];model.start()
        while model.running {try await Task.sleep(for:.milliseconds(50))}
        guard model.hits.count==1,let hit=model.hits.first,hit.browserOnly,
              hit.url.host=="www.google.com",URLComponents(url:hit.url,resolvingAgainstBaseURL:false)?.queryItems?.first(where:{$0.name=="q"})?.value=="swiftlang",
              EvidenceSet(model.hits,incomplete:false).items.isEmpty else {throw AIError("Google route mismatch")}
        try await livePage(hit:hit,folder:folder,google:true)
    case "--public-pages":
        let url=URL(string:"https://www.swift.org/blog/swiftlang-github/")!
        let hit=WebHit(title:"Swift",snippet:"",url:url,id:url.absoluteString,
                       evidence:[MatchEvidence(engine:.bing,term:"swiftlang",level:.mention)])
        try await livePage(hit:hit,folder:folder,google:false)
    default:throw AIError("Unknown public check")
    }
}

@MainActor private func livePage(hit:WebHit,folder:URL,google:Bool)async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:960,height:740),styleMask:[.titled],backing:.buffered,defer:false)
    let reader=PageReader(hit.url)
    window.contentView=reader.web;window.isReleasedWhenClosed=false;window.alphaValue=0.01;window.orderFrontRegardless()
    defer {reader.web.stopLoading();window.orderOut(nil)}
    reader.start()
    for _ in 0..<480 {
        if !reader.busy {break}
        try await Task.sleep(for:.milliseconds(100))
    }
    if google {
        let host=reader.url.host ?? ""
        let page=reader.url.path
        let verdict=try? await reader.web.evaluateJavaScript("""
        (()=>{
          if(document.querySelector('form#captcha-form, #captcha,iframe[src*="recaptcha"]') ||
             /unusual traffic|异常流量|人机验证|请完成验证/i.test(document.body.innerText))return "challenge"
          if(document.querySelector('#search,#rso,#result-stats'))return "results"
          if(/before you continue|在您继续之前/i.test(document.title))return "consent"
          return "unconfirmed"
        })()
        """) as? String
        let status=host=="consent.google.com" ? "consent" : page.contains("sorry") ? "challenge" :
            reader.error != nil || reader.busy ? "unavailable" : verdict ?? "unconfirmed"
        print("Google swiftlang · official route only ·",status,"loaded",reader.loaded,"right preview",host=="www.google.com")
        return
    }
    let file=folder.appendingPathComponent("public-check-\(UUID().uuidString).sqlite")
    let session=try ResearchRuntime(url:file)
    let repo="https://github.com/apple/swift-argument-parser"
    let rows=[["url":hit.id,"engine":"bing","word":"swiftlang","title":"Swift"],["url":repo,"engine":"github","word":"swift-argument-parser","title":"Swift Argument Parser"]]
    try session.call("record",["words":["swiftlang","swift-argument-parser"],"rows":rows])
    try session.desktop("save",["name":"公开网页验证","objective":"手动检查"])
    func project()throws->[String:Any]{
        let view=try session.desktop("view") as! [String:Any]
        return view["project"] as! [String:Any]
    }
    let sources=try project()["sources"] as! [[String:Any]]
    func source(_ url:String)->String {sources.first{$0["url"] as? String==url}!["id"] as! String}
    var ids=[String]()
    if reader.loaded && reader.error==nil && !reader.busy {
        do {
            let full=try await reader.extract("body",hit:hit)["text"] as? String ?? ""
            print("Official WebKit article",full.contains("swiftlang"),"chars",full.count)
            let selected=try await reader.web.evaluateJavaScript("""
            (()=>{const p=[...document.querySelectorAll('article p,main p')].find(p=>/swift-evolution|phases|swiftlang/i.test(p.innerText)&&p.innerText.length<590);
            if(!p)return false
            const r=document.createRange();r.selectNodeContents(p)
            getSelection().removeAllRanges();getSelection().addRange(r);return true})()
            """) as? Bool
            guard selected==true else {throw AIError("未匹配公开示例原句")}
            let value=try await reader.extract("selection",hit:hit)
            try session.call("capture",value)
            let quote=try session.call("keep",["guard":reader.guardData(hit,nav:reader.navigationID)]) as! String
            let item=try session.desktop("watch",["type":"web","source":source(hit.id),"quote":quote,"frequency":"manual","consent":true]) as! String
            ids.append(item)
            print("Official WebKit selection stored locally",quote)
        }catch let e as AIError{print("Official WebKit selection unavailable",e.message)}
        catch {print("Official WebKit selection unavailable")}
    }else{print("Public page unavailable or timed out")}
    ids.append(try session.desktop("watch",["type":"github","source":source(repo),"frequency":"manual","consent":true]) as! String)
    let checker=ProjectChecker(session)
    for id in ids {
        for n in 1...2 {
            var status=""
            let count=try await checker.check(id){job in
                let result=await ResearchProbe.fetch(job)
                status=result["status"] as? String ?? ""
                return result
            }
            let p=try project()
            let s=(p["subscriptions"] as! [[String:Any]]).first{$0["id"] as? String==id}!
            print("Live subscription",s["type"]!,n,status,s["lastState"]!, "checks",count,
                  "versioned",s["baseline"]!,"changes",(p["changes"] as! [Any]).count)
            if !["ok","notModified"].contains(status){break}
        }
    }
    if let quotes=try project()["quotes"] as? [[String:Any]],let q=quotes.first{print("Public selection state",q["state"]!)}
    print("No unrequested automatic checks",try (session.call("due") as! [Any]).isEmpty)
}

// One bounded search round per public project. No repeated requests to a host
// after verification, authorization or quota errors. Output contains counts only.
@MainActor func searchMatrix()async throws {
    let tasks=try BenchTask.tasks().filter{$0.partition=="held-out"}
    let model=SearchModel()
    precondition(model.extras.enabled.isEmpty && model.extras.alexToken.isEmpty)
    var sources=SearchEngine.standard.union([.github])
    func comparable(_ value:String)->String {
        let label=value.lowercased().replacingOccurrences(of:#"^https?://(www\.)?"#,with:"",options:.regularExpression)
        return String(label.prefix(while:{$0 != "?" && $0 != "#"})).trimmingCharacters(in:CharacterSet(charactersIn:"/"))
    }
    func paper(_ text:String)->String {
        text.lowercased().filter{$0.isLetter || $0.isNumber}
    }
    func run(_ name:String, task:String, owner:String)async throws {
        model.input=name;model.engines=sources;model.taskType=task;model.owner=owner
        precondition(model.valid)
        let start=Date()
        var first:Int?
        model.start()
        while model.running {
            if !model.hits.isEmpty && first==nil {first=Int(Date().timeIntervalSince(start)*1000)}
            try await Task.sleep(for:.milliseconds(30))
        }
        let elapsed=Int(Date().timeIntervalSince(start)*1000)
        let times=first ?? (model.hits.isEmpty ? -1:elapsed)
        var columns=[String]()
        for engine in SearchEngine.allCases where sources.contains(engine) {
            guard let status=model.status.first(where:{$0.key.engine==engine})?.value else{continue}
            if [.limited,.quota,.authorization].contains(status){sources.remove(engine)}
            if case let .done(count,_,partial)=status{columns.append(engine.key+"="+String(count)+(partial ? "*":""))}
            else {columns.append(engine.key+"="+status.label)}
        }
        print("Search",name,"first_ms",times,"total_ms",elapsed,columns.joined(separator:" "))
    }
    try await run("swiftlang",task:"organization",owner:"")
    for row in tasks {
        guard !sources.isEmpty else{break}
        try await Task.sleep(for:.seconds(7))
        try await run(row.word,task:"repository",owner:row.scope)
        let ranks=row.targets.enumerated().map{ n,goal -> Int in
            let index=model.hits.firstIndex{hit in
                if n==1 && row.category=="paper" {return hit.trustedWork && paper(hit.title)==paper(goal.title)}
                return !hit.indirect && comparable(hit.url.absoluteString)==comparable(goal.url)
            }
            return (index ?? -1)+1
        }
        print("Targets",row.word,ranks)
    }
    print("PASS completed public sample run; 0 indicates a missing target")
}

@MainActor func publicRetest()async throws {
    // Retry only the revised catalogue entry and the paper that fell beyond the first five.
    // No provider credentials or application settings are used.
    for task in try BenchTask.tasks() where ["React","PyTorch"].contains(task.word) {
        let model=SearchModel()
        model.input=task.word;model.engines=[.github,.alex];model.taskType="repository";model.owner=task.scope
        model.start()
        while model.running {try await Task.sleep(for:.milliseconds(40))}
        let matches=model.hits.filter{hit in
            let a=hit.title.lowercased().filter{$0.isLetter||$0.isNumber}
            let b=task.targets[1].title.lowercased().filter{$0.isLetter||$0.isNumber}
            return hit.url.absoluteString.lowercased()==task.targets[0].url.lowercased() || (task.category=="paper" && hit.trustedWork && a==b)
        }
        print("Retest",task.word,"matching targets",matches.count,"of",task.word=="React" ? 1:2,
              "sources",model.status.values.map(\.label))
    }
}
