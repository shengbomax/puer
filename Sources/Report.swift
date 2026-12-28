import Foundation

enum Kind: String, CaseIterable {
    case all="全部记录", conflict="结果冲突", found="检测到", absent="未发现", local="本地链接", web="网页线索", other="结果未知"
    var symbol:String {
        switch self {
        case .all:return "tray.full"
        case .found:return "checkmark.circle"
        case .absent:return "minus.circle"
        case .web:return "globe"
        case .local:return "link"
        case .other:return "questionmark.circle"
        case .conflict:return "exclamationmark.triangle"
        }
    }
    var code:String {
        switch self {case .found:return "Claimed"; case .absent:return "Available"; case .web:return "Web"; case .local:return "Local"; case .conflict:return "Conflict"; default:return "Unknown"}
    }
    static func parse(_ code:String)->Kind {
        switch code.lowercased() {
        case "true","claimed","yes","检测到":return .found
        case "false","available","no","未发现":return .absent
        case "web","网页线索":return .web
        case "local","本地链接":return .local
        case "conflict","结果冲突":return .conflict
        default:return .other
        }
    }
}
enum Review:String, CaseIterable {case todo="待核对", mine="我的账号", skip="已排除"}
enum Origin:String,CaseIterable {
    case sherlock="Sherlock", maigret="Maigret", dee="DetectDee", wmn="WhatsMyName", manual="本地资料", legacy="旧版报告", bing="必应搜索", duck="DuckDuckGo", github="GitHub 搜索", alex="OpenAlex 文献", crossref="Crossref 文献"
    case baidu="百度搜索",so="360 搜索",google="Google 搜索"
    static let tools:[Origin]=[.sherlock,.maigret,.dee,.wmn]
    var introduction:String {
        switch self {
        case .sherlock:return "CSV 结果与网址模板"
        case .maigret:return "CSV、JSON、NDJSON 与平台目录"
        case .dee:return "三列文本结果与平台类型"
        case .wmn:return "归档的域名分类，仅供参考"
        default:return "本地导入"
        }
    }
}
struct Evidence:Hashable {
    let origin:Origin, kind:Kind
    var code:String {origin.rawValue+"="+kind.code}
}
struct Site {
    var label="", categories=Set<String>(), origins=Set<Origin>()
    var category:String {categories.sorted().prefix(3).joined(separator:" · ")}
}
enum Index {
    static func rows(_ name:String)->[[String]] {
        guard let url=Bundle.main.url(forResource:name,withExtension:"json"), let d=try? Data(contentsOf:url),let t=try? JSONDecoder().decode([[String]].self,from:d) else{return []}
        return t.filter{$0.count==3}
    }
    static let templates=Dictionary(grouping:rows("templates")){$0[1]}
    static let labels=["art":"艺术","blog":"博客","business":"商业","coding":"开发","dating":"交友","finance":"金融","gaming":"游戏","health":"健康","hobby":"兴趣","images":"图片","misc":"综合","music":"音乐","news":"新闻","political":"时政","search":"搜索","shopping":"购物","social":"社交","tech":"科技","video":"视频","archived":"已归档","xx NSFW xx":"成人"]
    static let catalog:[String:Site] = {
        var map=[String:Site]()
        for o in [Origin.maigret,.dee,.wmn] {
            for row in rows(o.rawValue) {
                let host=row[0]
                var site=map[host] ?? Site()
                if site.label.isEmpty {site.label=row[1]}
                site.origins.insert(o)
                for cat in row[2].split(separator:",") {if let l=labels[String(cat)] {site.categories.insert(l)}}
                map[host]=site
            }
        }
        return map
    }()
    static func info(_ url:URL)->(Site,String) {
        var host=url.host?.lowercased() ?? ""
        if host.hasPrefix("www.") {host=String(host.dropFirst(4))}
        var site=catalog[host] ?? Site(label:host)
        var path=url.path
        if path.hasSuffix("/") {path.removeLast()}
        for t in templates[host] ?? [] {
            let halves=t[2].components(separatedBy:"{}")
            if halves.count != 2 || !path.hasPrefix(halves[0]) || !path.hasSuffix(halves[1]) || path.count <= halves[0].count+halves[1].count {continue}
            let user=String(path.dropFirst(halves[0].count).dropLast(halves[1].count))
            if !user.contains("/") && user.count<150 {
                site.origins.insert(.sherlock);site.label=t[0]
                return (site,user)
            }
        }
        return (site,"")
    }
}

struct Entry:Identifiable {
    let id=UUID()
    var name:String, user:String
    let link:String, site:Site
    var evidence:Set<Evidence>, review:Review
    var kind:Kind {
        let k=Set(evidence.map(\.kind))
        if k.contains(.conflict) || (k.contains(.found) && k.contains(.absent)) {return .conflict}
        return [.found,.absent,.other,.web,.local].first(where:k.contains) ?? .other
    }
    var origins:[Origin] {Origin.allCases.filter{ o in evidence.contains{$0.origin==o} }}
    var summary:String {origins.map(\.rawValue).joined(separator:" · ")}
    var isSample:Bool {user=="demo_user" && URL(string:link)?.host?.hasSuffix(".invalid")==true}
    func matches(_ o:Origin)->Bool {site.origins.contains(o) || evidence.contains{$0.origin==o}}
}
struct Batch {
    var rows=[Entry]()
    var skipped=0
    var failures=[String]()
    mutating func put(_ raw:String, name:String="", user:String="", origin:Origin, kind:Kind, review:Review = .todo, history:String="", bookmarks:Bool=false) {
        guard rows.count<30000,let url=Report.clean(raw) else {skipped+=1;return}
        let (site,handle)=Index.info(url)
        if bookmarks && site.origins.isEmpty {skipped+=1;return}
        var facts=Set<Evidence>()
        for code in history.split(separator:"|").prefix(24) {
            let p=code.split(separator:"=")
            if p.count==2, let o=Origin(rawValue:String(p[0])),o != .wmn {facts.insert(Evidence(origin:o,kind:Kind.parse(String(p[1]))))}
        }
        if facts.isEmpty {facts.insert(Evidence(origin:origin,kind:kind))}
        let n=String(name.prefix(160)), u=String(user.prefix(160))
        rows.append(Entry(name:n.isEmpty ? site.label:n,user:u.isEmpty ? handle:u,link:url.absoluteString,site:site,evidence:facts,review:review))
    }
    func merged(with existing:[Entry])->(list:[Entry],added:Int,combined:Int,rejected:Int) {
        var out=existing, combined=0, rejected=skipped
        var map=[String:Int]()
        for (i,r) in existing.enumerated() {map[Coverage.key(r.link)]=i}
        for item in rows {
            if let index=map[Coverage.key(item.link)] {
                let old=out[index]
                let before=old.kind
                out[index].evidence.formUnion(item.evidence)
                if old.user.isEmpty {out[index].user=item.user}
                if [.web,.local].contains(before) && ![.web,.local].contains(item.kind) {out[index].name=item.name}
                if old.review == .todo {out[index].review=item.review}
                if before != .conflict && out[index].kind == .conflict && old.review == .todo {out[index].review = .todo}
                combined+=1
            } else if out.count<10000 {
                map[Coverage.key(item.link)]=out.count;out.append(item)
            } else {rejected+=1}
        }
        return (out,out.count-existing.count,combined,rejected)
    }
    mutating func parse(_ source:String,ext:String="txt") {
        let s=source.trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:"\u{feff}")))
        guard !s.isEmpty else {return}
        if ["json","jsonl","ndjson"].contains(ext) || s.hasPrefix("{") || s.hasPrefix("[{") {
            func object(_ str:String)->Any? {try? JSONSerialization.jsonObject(with:Data(str.utf8))}
            typealias Dict=[String:Any]
            func record(_ raw:Dict,_ key:String="") {
                let status=raw["status"] as? Dict ?? [:]
                guard let url=(raw["url_user"] ?? status["url"]) as? String else {skipped+=1;return}
                let n=(raw["sitename"] ?? status["site_name"] ?? raw["name"]) as? String ?? key
                let u=(status["username"] ?? raw["username"]) as? String ?? ""
                let code=(status["status"] ?? raw["status"] ?? raw["exists"]) as? String ?? ""
                put(url,name:n,user:u,origin:.maigret,kind:Kind.parse(code))
            }
            if let all=object(s) as? Dict {
                if all["url_user"] != nil || all["status"] != nil {record(all)}
                else {for k in all.keys.sorted() {if let row=all[k] as? Dict {record(row,k)} else {skipped+=1}}}
            } else if let list=object(s) as? [Dict] {for item in list {record(item)}}
            else {for line in s.split(whereSeparator:\.isNewline) {if let item=object(String(line)) as? Dict {record(item)} else {skipped+=1}}}
            return
        }
        let bookmarks=["html","htm"].contains(ext)
        let lines=s.split(whereSeparator:\.isNewline)
        guard let first=lines.first else{return}
        let head=Report.fields(String(first.prefix(500))).map{$0.lowercased()}
        if !bookmarks,let idx=head.firstIndex(of:"url_user") {
            let src:Origin=head.contains("error_reason") ? .maigret:(head.contains("response_time_s") ? .sherlock:.legacy)
            for line in lines.dropFirst() {
                guard line.utf8.count<20000 else {skipped+=1;continue}
                let parts=Report.fields(String(line))
                func cell(_ key:String)->String {
                    guard let i=head.firstIndex(of:key),i<parts.count else{return ""}
                    return parts[i]
                }
                guard idx<parts.count else {skipped+=1;continue}
                put(parts[idx],name:cell("name"),user:cell("username"),origin:src,kind:Kind.parse(cell("exists")),review:Review(rawValue:cell("review")) ?? .todo,history:cell("desk_sources"))
            }
            return
        }
        if bookmarks {
            let rx=try! NSRegularExpression(pattern:#"(?i)<a\s+[^>]*?\bhref\s*=\s*["'](https?://[^"'<> \s]+)"#)
            for m in rx.matches(in:s,range:NSRange(s.startIndex...,in:s)) {
                if let r=Range(m.range(at:1),in:s) {put(String(s[r]).replacingOccurrences(of:"&amp;",with:"&"),origin:.manual,kind:.local,bookmarks:true)}
            }
            return
        }
        let rx=try! NSRegularExpression(pattern:#"(?i)https?://[^\s<>"']+"#)
        for line in lines {
            if line.hasPrefix("Total Websites Username Detected On") {continue}
            guard line.utf8.count<=16000 else {skipped+=1;continue}
            let text=String(line)
            let parts=text.split(separator:",",maxSplits:2).map{String($0).trimmingCharacters(in:.whitespacesAndNewlines)}
            if parts.count==3, !parts[0].contains("://"), !parts[1].contains("://"),parts[2].lowercased().hasPrefix("http") {
                let account=parts[0].contains("@") || parts[0].filter(\.isNumber).count>=8 ? "":parts[0]
                put(parts[2],name:parts[1],user:account,origin:.dee,kind:.found)
                continue
            }
            let matches=rx.matches(in:text,range:NSRange(text.startIndex...,in:text))
            if matches.isEmpty {skipped+=1}
            for m in matches {
                if let r=Range(m.range,in:text) {put(String(text[r]),origin:.manual,kind:.local)}
            }
        }
    }
}
enum Report {
    static func clean(_ value:String)->URL? {
        guard value.utf8.count<3000, !value.contains(where:{$0.isWhitespace}),var u=URLComponents(string:value),let scheme=u.scheme?.lowercased(),["https","http"].contains(scheme),let host=u.host?.lowercased(),host.contains("."),u.user==nil,u.password==nil else{return nil}
        u.scheme=scheme;u.host=host;u.fragment=nil
        if (scheme=="https" && u.port==443) || (scheme=="http" && u.port==80) {u.port=nil}
        var path=u.percentEncodedPath
        while path.hasSuffix("/") {path.removeLast()}
        u.percentEncodedPath=path
        // Article and work IDs are essential to local provenance. Keep order
        // and encoding, remove only tracking and credential-bearing fields.
        let root:Set<String>=["article","article_id","aid","id","uid","user","username","user_id","profile_id","member","handle","account","name","u","login","sid_user","p","post","doc","item","story","v","page","pid"]
        let pairs=(u.percentEncodedQuery ?? "").split(separator:"&").filter{ item in
            let head=String(item.prefix(while:{$0 != "="}))
            guard let key=head.removingPercentEncoding?.lowercased(),!key.isEmpty else{return false}
            if key.range(of:#"token|secret|password|passwd|signature|session|authoriz|credential|accesskey|apikey|api_key|private_key|auth_key|^(?:sid|key|auth|code|code_verifier|sig|email|phone|mobile|cookie|ticket|jwt|x-amz-.*|utm_.*|fbclid|gclid|spm|ref|mc_eid|mc_cid|igshid|msclkid|yclid|_hsenc)$"#,options:.regularExpression) != nil{return false}
            return !path.isEmpty || root.contains(key)
        }
        u.percentEncodedQuery=pairs.isEmpty ? nil:pairs.joined(separator:"&")
        if path.isEmpty && pairs.isEmpty && value.contains("?") {return nil}
        return u.url
    }
    static func fields(_ s:String)->[String] {
        var out=[String](),tmp="",inside=false
        var it=s.makeIterator()
        var ch=it.next()
        while let c=ch {
            ch=it.next()
            if c=="\"" {
                if inside && ch=="\"" {tmp.append(c);ch=it.next()} else {inside.toggle()}
            } else if c=="," && !inside {out.append(tmp);tmp=""} else {tmp.append(c)}
        }
        out.append(tmp)
        return out.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
    }
    static func read(_ source:String,bookmarks:Bool=false)->[Entry] {
        var batch=Batch();batch.parse(source,ext:bookmarks ? "html":"txt")
        return batch.merged(with:[]).list
    }
    static func csv(_ entries:[Entry])->String {
        func quote(_ text:String)->String {
            let s=text.components(separatedBy:.newlines).joined(separator:" ")
            let safe=("+@=-\t\r\n".contains(s.first ?? " ")) ? "'"+s:s
            return "\""+safe.replacingOccurrences(of:"\"",with:"\"\"")+"\""
        }
        var lines=["\u{feff}username,name,url_main,url_user,exists,review,desk_sources,category"]
        for r in entries {
            let root=URL(string:r.link).map{($0.scheme ?? "https")+"://"+($0.host ?? "")} ?? ""
            let origins=r.evidence.map(\.code).sorted().joined(separator:"|")
            lines.append([r.user,r.name,root,r.link,r.kind.code,r.review.rawValue,origins,r.site.category].map(quote).joined(separator:","))
        }
        return lines.joined(separator:"\r\n")
    }
}
