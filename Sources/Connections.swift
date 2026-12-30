import SwiftUI

/// Profile shapes from the bundled Sherlock catalogue. Matching a shape means
/// only that the search index returned that path; no registration checks occur.
enum SherlockIndex {
    static let patternCount=Index.templates.values.reduce(0){$0+$1.count}
    static func match(_ url:URL, term:String) -> String? {
        guard !term.isEmpty, !term.contains("/"), let host=url.host?.lowercased() else {return nil}
        let domain=host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let user=NameMatch.fold(term)
        let path=NameMatch.fold(url.path.removingPercentEncoding ?? url.path)
        guard !path.contains("//"), !path.contains("\\") else {return nil}
        if domain=="github.com" && ["about","topics","explore","login","signup","search","settings","features","pricing","marketplace","orgs","users","issues","pulls","sponsors","collections","trending","contact"].contains(user) {return nil}
        for row in Index.templates[domain] ?? [] where row[2].contains("{}") {
            let expected=NameMatch.fold(row[2].replacingOccurrences(of:"{}",with:term))
            if path==expected || path==expected+"/" {return row[0]}
        }
        return nil
    }
    static func reportMatches(_ rows:[Entry], terms:[String])->[Entry] {
        let names=Set(terms.map(NameMatch.fold))
        return rows.filter { !$0.isSample && $0.origins.contains(.sherlock) &&
            !$0.user.isEmpty && names.contains(NameMatch.fold($0.user)) }
    }
}
extension WebHit {
    var sherlockSite:String? {
        for item in evidence where item.engine != .alex {
            if let site=SherlockIndex.match(url,term:item.term) {return site}
        }
        return nil
    }
}

/// Native equivalent of PyAlex Works().search(term).get(per_page=10).
/// The API key, if supplied, is sent as a header only to api.openalex.org.
enum AcademicIndex {
    static func url(_ term:String,browser:Bool)->URL {
        var parts=URLComponents(string:browser ? "https://openalex.org/works" : "https://api.openalex.org/works")!
        let encoded=term.addingPercentEncoding(withAllowedCharacters:.alphanumerics)!
        parts.percentEncodedQuery="search="+encoded+(browser ? "" : "&per_page=10&select=id,display_name,publication_year,cited_by_count,doi")
        return parts.url!
    }
    static func page(_ data:Data,term:String)throws -> SearchPage {
        struct Work:Decodable {let id:String; let display_name:String?;let publication_year,cited_by_count:Int?;let doi:String?}
        struct Page:Decodable {let results:[Work]}
        let entries=try JSONDecoder().decode(Page.self,from:data).results
        let hits=entries.prefix(10).compactMap { item -> WebHit? in
            guard let title=item.display_name,!title.isEmpty,
                  item.id.range(of:#"^https://openalex\.org/W[1-9][0-9]{0,19}$"#,options:.regularExpression) != nil,
                  let url=URL(string:item.id) else {return nil}
            let meta=[item.publication_year.map{"\($0) 年"},item.cited_by_count.map{"被引 \($0) 次"},item.doi]
                .compactMap{$0}.joined(separator:"  ·  ")
            let match=NameMatch.compare(title,term:term)
            return WebHit(title:String(title.prefix(240)),snippet:String(meta.prefix(300)),url:url,id:item.id,
                          evidence:[MatchEvidence(engine:.alex,term:term,level:match == .other ? .candidate:match)],trustedWork:true)
        }
        if !entries.isEmpty && hits.isEmpty {throw SearchError.unavailable}
        return SearchPage(hits:hits,partial:hits.count < min(10,entries.count))
    }
}

enum PrivateSource:String,CaseIterable,Identifiable,Sendable {
    case khoj="Khoj",monica="Monica"
    var id:String {rawValue}
}
// Deliberately distinct from WebHit and never accepted by the report or CSV path.
struct PrivateMatch:Identifiable,Sendable {
    let id=UUID()
    let source:PrivateSource
    let title:String
    let excerpt:String
}
struct ServiceLink:Sendable {
    var enabled=false
    var origin=""
    var token=""
    var address:URL? {
        guard let url=URL(string:origin),url.user==nil,url.password==nil,url.query==nil,url.fragment==nil,
              origin.utf8.count<720,!origin.contains(where:\.isWhitespace) else {return nil}
        if ["localhost","127.0.0.1","[::1]"].contains(url.host ?? "") && ["http","https"].contains(url.scheme ?? "") {return url}
        return PreviewURL.permits(url) ? url:nil
    }
    var valid:Bool { !enabled || (address != nil && !token.contains(where:\.isWhitespace)) }
    func request(_ path:String,items:[URLQueryItem]=[])throws -> URLRequest {
        guard enabled,valid,let address else {throw AIError("连接地址或令牌格式无效。")}
        var c=URLComponents(url:address.appendingPathComponent(path),resolvingAgainstBaseURL:false)!
        if !items.isEmpty {
            c.queryItems=items
            c.percentEncodedQuery=c.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        }
        guard let url=c.url else {throw AIError("地址格式错误。")}
        var r=URLRequest(url:url,timeoutInterval:16)
        r.setValue("application/json",forHTTPHeaderField:"Accept")
        if !token.isEmpty {r.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")}
        return r
    }
    static func receive(_ request:URLRequest) async throws -> Data {
        let config=URLSessionConfiguration.ephemeral
        config.httpCookieStorage=nil;config.urlCache=nil;config.urlCredentialStorage=nil
        config.httpShouldSetCookies=false;config.timeoutIntervalForResource=20
        let session=URLSession(configuration:config,delegate:NoRedirect(),delegateQueue:nil)
        defer{session.invalidateAndCancel()}
        let (stream,response)=try await session.bytes(for:request)
        guard let http=response as? HTTPURLResponse,http.statusCode==200 else {
            throw AIError("服务未响应或拒绝访问，请核对地址和权限。")
        }
        var data=Data()
        for try await byte in stream {
            guard data.count < 1_500_000 else {throw AIError("响应超过大小限制。")}
            data.append(byte)
        }
        return data
    }
}
struct ExtraSources:Sendable {
    var alexToken=""
    var khoj=ServiceLink()
    var monica=ServiceLink()
    var vault=""
    var presidio=ServiceLink()
    var language="en"
    var enabled:[PrivateSource] {PrivateSource.allCases.filter {($0 == .khoj ? khoj:monica).enabled}}
    var valid:Bool {
        let slug=vault.range(of:#"^[A-Za-z0-9_-]{1,150}$"#,options:.regularExpression) != nil
        return khoj.valid && monica.valid && presidio.valid && !alexToken.contains(where:\.isWhitespace) &&
            (!monica.enabled || (slug && !monica.token.isEmpty))
    }
    func request(_ source:PrivateSource,term:String)throws->URLRequest {
        switch source {
        case .khoj:return try khoj.request("api/search",items:[.init(name:"q",value:term),.init(name:"n",value:"5")])
        case .monica:
            guard valid else {throw AIError("请检查 Monica 资料库和访问权限。")}
            return try monica.request("api/v1/vaults/\(vault)/contacts",items:[.init(name:"query",value:term)])
        }
    }
    static func parse(_ source:PrivateSource,data:Data)throws->[PrivateMatch] {
        switch source {
        case .khoj:
            struct Result:Decodable {
                struct Info:Decodable {let heading,compiled,file:String?}
                let entry:String?
                let additional:Info?
            }
            return try JSONDecoder().decode([Result].self,from:data).prefix(5).compactMap { row in
                guard let text=row.entry ?? row.additional?.compiled,!text.isEmpty else {return nil}
                let file=row.additional?.file.map{($0 as NSString).lastPathComponent}
                let title=[row.additional?.heading,file].compactMap{$0}.first{!$0.isEmpty} ?? "知识库片段"
                return PrivateMatch(source:.khoj,title:String(title.prefix(130)),excerpt:String(text.prefix(480)))
            }
        case .monica:
            struct Reply:Decodable {
                struct Contact:Decodable {
                    struct Attributes:Decodable {let name,first_name,last_name,nickname:String?}
                    let attributes:Attributes
                }
                let data:[Contact]
            }
            return try JSONDecoder().decode(Reply.self,from:data).data.prefix(8).compactMap { person in
                let a=person.attributes
                let full=[a.first_name,a.last_name].compactMap{$0}.joined(separator:" ")
                guard let name=[a.name,full,a.nickname].compactMap({$0}).first(where:{!$0.isEmpty}) else {return nil}
                return PrivateMatch(source:.monica,title:String(name.prefix(120)),excerpt:String((a.nickname ?? "").prefix(120)))
            }
        }
    }
}

/// Presidio EmailRecognizer and IpRecognizer patterns, adapted to ICU, with
/// additional local phone, identifier and secret masks. See SearchCredits.txt.
enum PrivacyMask {
    private static let patterns:[NSRegularExpression]=[
        #"(?i)[\w.!#$%&'*+/=?^{}|~-]+@[\w-]+(?:\.[\w-]+)+"#,
        #"(?<![0-9])(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)(?![0-9])"#,
        #"(?<!\d)(?:\+?\d[\s().-]?){10,19}[Xx]?(?!\d)"#,
        #"(?i)(?:sk-|ghp_|github_pat_|AKIA)[A-Za-z0-9_-]{10,}"#,
        #"(?i)(?:api[_-]?key|access[_-]?token|password|secret|bearer)\s*[:= ]\s*\S+"#,
        #"(?i)(https?://[^\s?#]+)[?#][^\s]+"#
    ].map{try! NSRegularExpression(pattern:$0)}
    static func local(_ text:String)->String {
        var value=text
        for rule in patterns {
            value=rule.stringByReplacingMatches(in:value,range:NSRange(value.startIndex...,in:value),withTemplate:"【已遮盖】")
        }
        return value
    }
    struct Span:Decodable {let start,end:Int;let entity_type:String}
    // Presidio offsets are Unicode code points. UTF-16 indices corrupt text after emoji.
    static func mask(_ text:String,spans:[Span])throws->String {
        let chars=Array(text.unicodeScalars)
        var cursor=0,output=String.UnicodeScalarView()
        for range in spans.sorted(by:{$0.start<$1.start}) {
            guard range.start>=0,range.end>range.start,range.end<=chars.count else {
                throw AIError("脱敏范围无效，已停止分析。")
            }
            guard range.end>cursor else {continue}
            if range.start>=cursor {
                output.append(contentsOf:chars[cursor..<range.start])
                output.append(contentsOf:"【已遮盖】".unicodeScalars)
            }
            cursor=range.end
        }
        output.append(contentsOf:chars[cursor...])
        return String(output)
    }
    static func selected(_ texts:[String],link:ServiceLink,language:String) async throws->[String] {
        guard link.enabled else {return texts}
        let separator="\u{1F}"
        guard texts.allSatisfy({!$0.contains(separator)}) else{throw AIError("原文包含控制符，已停止发送。")}
        let joined=texts.joined(separator:separator)
        var req=try link.request("analyze")
        req.httpMethod="POST"
        req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        req.httpBody=try JSONSerialization.data(withJSONObject:["text":joined,"language":language,"score_threshold":0.4])
        let bytes=try await ServiceLink.receive(req)
        let spans=try JSONDecoder().decode([Span].self,from:bytes)
        let masked=try mask(joined,spans:spans).components(separatedBy:separator)
        guard masked.count==texts.count else {throw AIError("脱敏响应异常，已停止分析。")}
        return masked
    }
    static func apply(_ evidence:EvidenceSet,link:ServiceLink,language:String) async throws->EvidenceSet {
        guard link.enabled else {return evidence}
        let separator="\u{1F}"
        let joined=evidence.items.flatMap{[$0.title,$0.summary]}.joined(separator:separator)
        var req=try link.request("analyze")
        req.httpMethod="POST"
        req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        req.httpBody=try JSONSerialization.data(withJSONObject:["text":joined,"language":language,"score_threshold":0.4])
        let bytes=try await ServiceLink.receive(req)
        let spans=try JSONDecoder().decode([Span].self,from:bytes)
        let masked=try mask(joined,spans:spans).components(separatedBy:separator)
        guard masked.count==evidence.items.count*2 else {throw AIError("无法安全分隔脱敏后的内容。")}
        var value=evidence
        for i in value.items.indices {value.items[i].title=masked[i*2];value.items[i].summary=masked[i*2+1]}
        return value
    }
}

struct SourceSettings:View {
    @ObservedObject var model:SearchModel
    @Environment(\.dismiss) private var dismiss
    @State private var form:ExtraSources
    @State private var page=0
    init(model: SearchModel) {
        self.model=model
        _form=State(initialValue:model.extras)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Text(tr("检索与隐私")).font(.title2.bold())
            Picker(tr("服务"),selection:$page) {
                Text("Sherlock").tag(0)
                Text("OpenAlex").tag(1)
                Text("Khoj").tag(2)
                Text("Monica").tag(3)
                Text("Presidio").tag(4)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
            VStack(alignment:.leading,spacing:12) {
                switch page {
                case 0:
                    Label(tr("用户名优先"),systemImage:"person.crop.circle.badge.checkmark").font(.headline)
                    Text(localized("每次查询都用 Sherlock 的 \(SherlockIndex.patternCount) 条网址模板核对公开结果。先看登录名或主页路径相同的结果，再看普通提及和论文。","Sherlock compares each result with \(SherlockIndex.patternCount) URL patterns. Matching usernames and profiles appear before mentions and papers."))
                    Text(tr("导入 Sherlock CSV 后，本机报告中同名的记录单独列出。只匹配索引和已有报告，不会逐站探测账号。"))
                    Link(tr("查看 Sherlock 项目"),destination:URL(string:"https://github.com/sherlock-project/sherlock")!)
                case 1:
                    Text(tr("学术文献 · PyAlex 查询方式")).font(.headline)
                    Text(tr("勾选 OpenAlex 后，每个关键词查询前 5 篇作品，返回标题、年份、被引次数和 DOI。匿名额度由同一出口网络共享。"))
                    SecureField(tr("OpenAlex API 密钥（可选，仅本次运行）"),text:$form.alexToken)
                    Link(tr("查看 OpenAlex 额度与认证"),destination:URL(string:"https://help.openalex.org/api/authentication/")!)
                case 2:
                    fields(tr("Khoj 知识库"),link:$form.khoj)
                    Text(tr("调用你自己连接的 Khoj /api/search，最多展示 5 条匹配片段。"))
                case 3:
                    fields(tr("Monica 通讯录"),link:$form.monica)
                    TextField(tr("资料库名称或 ID"),text:$form.vault)
                        .onChange(of:form.vault){_,_ in form.monica.token=""}
                    Text(tr("使用 Monica v1 的资料库联系人查询，只显示姓名和昵称。填写资料库后再填令牌。"))
                default:
                    Label(tr("内置脱敏规则已启用"),systemImage:"checkmark.shield").font(.headline)
                    Text(tr("发送前先遮盖常见邮箱、电话号码、IPv4 和密钥模式。无法保证识别所有隐私。"))
                    fields(tr("额外使用 Presidio Analyzer"),link:$form.presidio)
                    Picker(tr("分析语言"),selection:$form.language) {
                        Text(tr("英语 en")).tag("en");Text(tr("中文 zh")).tag("zh")
                    }.frame(width:200)
                    Text(tr("启用后将公开结果的标题和摘要发到此服务的 /analyze。服务不可用时停止发送给 AI。"))
                }
            }.fixedSize(horizontal:false,vertical:true).controlSize(.large)
            Spacer(minLength:0)
            Text(tr("只填写受信任服务的根地址。除本机回环地址外须使用 HTTPS。启用 Khoj 或 Monica 后，每次检索会向它们发送查询词，私人结果仅在本机显示。地址和令牌退出即清除。"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            HStack {
                if !form.valid {Text(tr("请检查启用项的地址、令牌或资料库。")).foregroundStyle(.orange)}
                Spacer()
                Button(tr("取消")){dismiss()}.keyboardShortcut(.cancelAction)
                Button(tr("应用到本次运行")){
                    if !form.khoj.enabled {form.khoj.token=""}
                    if !form.monica.enabled {form.monica.token=""}
                    if !form.presidio.enabled {form.presidio.token=""}
                    model.extras=form;model.clearPrivate();dismiss()
                }
                    .buttonStyle(.borderedProminent).disabled(!form.valid || model.running)
            }.controlSize(.large)
        }.padding(24).frame(width:600,height:480).tint(teal)
    }
    private func fields(_ label:String,link:Binding<ServiceLink>) -> some View {
        VStack(alignment:.leading,spacing:10) {
            Toggle(label,isOn:link.enabled).font(.headline)
            TextField(tr("服务根地址"),text:link.origin).onChange(of:link.wrappedValue.origin){_,_ in link.wrappedValue.token=""}
            SecureField(tr("访问令牌（仅本次运行）"),text:link.token)
        }
    }
}
