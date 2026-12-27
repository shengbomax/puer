import Foundation

/// Read only a specific, approved public HTTPS target. Never follow a
/// redirection or reuse the preview window's login and cookie state.
enum ResearchProbe {
    static func text(_ html:String)throws->String {
        if html.range(of:#"<!ENTITY|captcha-container|challenge-form|百度安全验证|安全验证中|<title[^>]*>[^<]*(Access denied|Sign in to|Just a moment|验证码|登录|验证)"#,options:[.regularExpression,.caseInsensitive]) != nil {throw SearchError.verify}
        // Foundation's tidy HTML reader drops HTML5 semantic wrappers but
        // leaves their text in place. Preserve boundaries as neutral divs.
        let tags="nav|main|article|section|footer|aside|header|template"
        let normalized=html.replacingOccurrences(of:"(?i)<("+tags+")(?=[\\s>])",with:"<div data-wudengcha=\"$1\"",options:.regularExpression)
            .replacingOccurrences(of:"(?i)</("+tags+")\\s*>",with:"</div>",options:.regularExpression)
        let doc=try XMLDocument(xmlString:normalized,options:[.documentTidyHTML,.nodeLoadExternalEntitiesNever])
        let login="//input[@type='password']|//form[contains(@action,'/logout')]|//meta[@name='user-login' and string-length(@content)>0]"
        guard try doc.nodes(forXPath:login).isEmpty else {throw SearchError.verify}
        guard let root=try doc.nodes(forXPath:"//*[@data-wudengcha='article' or @data-wudengcha='main' or @role='main']").first ?? doc.nodes(forXPath:"//body").first else {throw SearchError.unavailable}
        let skip:Set<String>=["script","style","noscript","template","nav","footer","aside","iframe","form","textarea","button","input","select","svg","canvas"]
        let boundary:Set<String>=["p","li","tr","td","th","h1","h2","h3","h4","h5","h6","div","pre","blockquote","section","article","br"]
        var count=0,result=""
        func read(_ node:XMLNode,_ depth:Int) throws {
            count+=1
            guard depth<180,count<110000 else {throw SearchError.unavailable}
            if node.kind == .text {result+=node.stringValue ?? "";return}
            guard let el=node as? XMLElement else{return}
            let name=(el.attribute(forName:"data-wudengcha")?.stringValue ?? el.name ?? "").lowercased()
            if skip.contains(name) || el.attribute(forName:"hidden") != nil || el.attribute(forName:"aria-hidden")?.stringValue=="true" ||
                ["navigation","banner","dialog"].contains(el.attribute(forName:"role")?.stringValue ?? "") {return}
            let split=boundary.contains(name)
            if split {result+=" "}
            for child in el.children ?? [] {try read(child,depth+1)}
            if split {result+=" "}
        }
        try read(root,0)
        let value=result.split(whereSeparator:\.isWhitespace).joined(separator:" ")
        guard !value.isEmpty,value.utf16.count<=1500000 else{throw SearchError.unavailable}
        return value
    }
    static func fetch(_ job:[String:Any]) async->[String:Any] {
        guard let address=job["endpoint"] as? String,let url=URL(string:address),PreviewURL.permits(url),
              let type=job["type"] as? String,["github","web"].contains(type) else{return ["status":"unsafe"]}
        let github=type=="github"
        if github && address.range(of:#"\Ahttps://api\.github\.com/repos/[A-Za-z0-9-]+/[A-Za-z0-9_.-]+/releases\?per_page=100\z"#,options:.regularExpression)==nil {return ["status":"unsafe"]}
        let config=URLSessionConfiguration.ephemeral
        config.urlCredentialStorage=nil;config.urlCache=nil;config.httpShouldSetCookies=false;config.httpCookieStorage=nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForResource=22
        let session=URLSession(configuration:config,delegate:NoRedirect(),delegateQueue:nil)
        defer {session.invalidateAndCancel()}
        var request=URLRequest(url:url)
        request.setValue("Wudengcha-Mac/0.3",forHTTPHeaderField:"User-Agent")
        request.setValue(github ? "application/vnd.github+json":"text/html",forHTTPHeaderField:"Accept")
        for (key,field) in [("etag","If-None-Match"),("modified","If-Modified-Since")] {
            if let value=job[key] as? String,!value.isEmpty,!value.contains(where:\.isNewline) {request.setValue(value,forHTTPHeaderField:field)}
        }
        do {
            let (stream,response)=try await session.bytes(for:request)
            guard let http=response as? HTTPURLResponse else{return ["status":"network"]}
            switch http.statusCode {
            case 304:return ["status":"notModified"]
            case 300...399:return ["status":"redirect"]
            case 429:return ["status":"limited"]
            case 202,401,403:return ["status":"verify"]
            case 200:break
            default:return ["status":"network"]
            }
            var buffer=Data()
            for try await byte in stream {
                guard buffer.count<4_000_000 else{return ["status":"format"]}
                buffer.append(byte)
            }
            var result:[String:Any]=["status":"ok","etag":http.value(forHTTPHeaderField:"ETag") ?? "",
                                     "modified":http.value(forHTTPHeaderField:"Last-Modified") ?? ""]
            let mime=http.mimeType ?? ""
            if github {
                guard mime.contains("json"),let rows=try JSONSerialization.jsonObject(with:buffer) as? [[String:Any]] else{return ["status":"format"]}
                result["releases"]=rows
            } else {
                guard mime=="text/html",let html=String(data:buffer,encoding:.utf8) else{return ["status":"format"]}
                result["text"]=try text(html)
            }
            return result
        }catch let error as URLError{return ["status":error.code == .timedOut ? "timeout":"network"]}
        catch SearchError.verify {return ["status":"verify"]}
        catch{return ["status":"format"]}
    }
}

@MainActor final class ProjectChecker {
    let runtime:ResearchRuntime
    private(set) var running=false
    init(_ runtime:ResearchRuntime){self.runtime=runtime}
    func check(_ id:String="",probe:([String:Any])async->[String:Any]=ResearchProbe.fetch)async throws->Int {
        guard !running else{throw AIError("有订阅正在检查，请稍后再试。")}
        running=true
        defer{running=false}
        let jobs=try runtime.call("due",["id":id]) as? [[String:Any]] ?? []
        var cache=[String:[String:Any]](),count=0
        for job in jobs {
            try Task.checkCancellation()
            guard try runtime.call("pending",job) as? Bool==true else{continue}
            let name=["endpoint","etag","modified"].map{job[$0] as? String ?? ""}.joined(separator:"\n")
            if cache[name]==nil {cache[name]=await probe(job)}
            try Task.checkCancellation()
            guard let response=cache[name] else{continue}
            try runtime.call("checked",job.merging(response){_,new in new})
            count+=1
        }
        return count
    }
}
