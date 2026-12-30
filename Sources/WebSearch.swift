import Foundation

enum SearchEngine: String, CaseIterable, Sendable {
    case bing = "必应"
    case duck = "DuckDuckGo"
    case github = "GitHub"
    case alex = "OpenAlex"
    case crossref = "Crossref"
    // Crossref is queried only in the academic workspace. Retain its attribution
    // when a user reopens a project source in the general web viewer.
    static let allCases:[SearchEngine]=[.bing,.duck,.github,.alex,.baidu,.so,.google]
    static let attribution=allCases+[.crossref]
    case baidu = "百度"
    case so = "360 搜索"
    case google = "Google 搜索"
    var key:String {
        switch self {
        case .bing:return "bing"
        case .duck:return "duck"
        case .alex:return "alex"
        case .crossref:return "crossref"
        case .baidu:return "baidu"
        case .so:return "so"
        case .github:return "github"
        case .google:return "google"
        }
    }

    static let standard: Set<Self> = [.bing,.duck,.alex,.baidu,.so]
    var isDomesticWeb: Bool {self == .baidu || self == .so}
    var isWeb: Bool {self != .github && self != .alex && self != .crossref}

    var origin: Origin {
        switch self {
        case .bing: return .bing
        case .duck: return .duck
        case .github: return .github
        case .alex: return .alex
        case .crossref: return .crossref
        case .baidu: return .baidu
        case .so: return .so
        case .google: return .google
        }
    }

    func url(_ term: String, browser: Bool = false, exact: Bool = true, qualifier:String = "") -> URL {
        let tail = qualifier.isEmpty ? "" : " "+qualifier
        if self == .alex {return AcademicIndex.url(term+tail,browser:browser)}
        if self == .github {
            let base = browser ? "https://github.com/search?type=users" : "https://api.github.com/search/users?per_page=10"
            let q = "\"\(term)\" in:login,name"
            return URL(string: base + "&q=" + q.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)!
        }
        let address:String
        switch self {
        case .baidu: address = "https://www.baidu.com/s"
        case .so: address = "https://www.so.com/s"
        case .google: address = "https://www.google.com/search"
        case .bing: address = "https://www.bing.com/search"
        default: address = browser ? "https://duckduckgo.com/" : "https://html.duckduckgo.com/html/"
        }
        var components = URLComponents(string: address)!
        let encoded = term.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        let phrase = exact ? "%22" + encoded + "%22" : encoded
        let suffix = tail.addingPercentEncoding(withAllowedCharacters:.alphanumerics)!
        let field = self == .baidu ? "wd=" : "q="
        components.percentEncodedQuery = (self == .bing && !browser ? "format=rss&" : "") + field + phrase + suffix
        return components.url!
    }

    func accepts(_ url: URL) -> Bool {
        let hosts:[String]
        switch self {
        case .alex: hosts=["api.openalex.org"]
        case .crossref: return false
        case .github: hosts=["api.github.com"]
        case .google: hosts=["www.google.com"]
        case .bing: hosts=["www.bing.com","cn.bing.com"]
        case .baidu: hosts=["www.baidu.com","baidu.com"]
        case .so: hosts=["www.so.com","so.com"]
        case .duck: hosts=["html.duckduckgo.com","duckduckgo.com"]
        }
        return url.scheme == "https" && hosts.contains(url.host?.lowercased() ?? "")
            && (url.port ?? 443) == 443 && url.user == nil && url.password == nil
    }

    func search(_ term: String, exact: Bool = true, academicKey:String = "", qualifier:String = "", repositories:RepositoryScope? = nil) async throws -> SearchPage {
        guard self != .crossref else {throw SearchError.unavailable}
        // The Google option opens its official UI. No parsing or background scraping.
        if self == .google {
            let page=url(term,browser:true,exact:exact,qualifier:qualifier)
            return SearchPage(hits:[WebHit(title:"在 Google 搜索「\(term)」",snippet:"打开官方结果页，可在右侧选择公开网页。",url:page,id:page.absoluteString,evidence:[.init(engine:self,term:term,level:.candidate)])])
        }
        let config = URLSessionConfiguration.ephemeral
        // 360 may start with a same-URL redirect and an anonymous session cookie.
        // Use a fresh in-memory jar for this one request, never the browser's jar.
        config.httpShouldSetCookies = self == .so
        if self != .so {config.httpCookieStorage=nil}
        config.urlCredentialStorage = nil
        config.urlCache = nil
        // Long requests already consumed the wait budget. Keep completed results
        // available, and leave any further attempt to the user's retry action.
        config.timeoutIntervalForResource = isDomesticWeb ? 32 : 22
        let session = URLSession(configuration: config, delegate: RedirectPolicy(self), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        guard repositories == nil || (self == .github && (repositories == .keyword || RepositoryScope.validOwner(term))) else {throw SearchError.unavailable}
        var request = URLRequest(url: repositories?.url(term,browser:false) ?? url(term, exact: exact, qualifier:qualifier))
        if isDomesticWeb {
            request.setValue(AppRelease.current.webAgent+" (macOS)",forHTTPHeaderField:"User-Agent")
            request.setValue("zh-CN,zh;q=0.9",forHTTPHeaderField:"Accept-Language")
        }
        if self == .alex {
            request.setValue(AppRelease.current.webAgent,forHTTPHeaderField:"User-Agent")
            if !academicKey.isEmpty {request.setValue("Bearer "+academicKey,forHTTPHeaderField:"Authorization")}
        }
        if self == .github {
            request.setValue(AppRelease.current.webAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        }
        let (stream, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw SearchError.unavailable }
        try checkResponse(http)
        var data = Data()
        do {
            for try await byte in stream {
                guard data.count < (isDomesticWeb ? 4_000_000 : 1_000_000) else { throw SearchError.unavailable }
                data.append(byte)
            }
        } catch let error as URLError where isDomesticWeb && [.timedOut,.networkConnectionLost].contains(error.code) {
            try Task.checkCancellation()
            // A truncated footer should not discard already complete result elements.
            if let partial=try ChineseWebIndex.partial(data,engine:self,term:term) {return partial}
            throw error
        }
        try Task.checkCancellation()
        let parsing=ProcessInfo.processInfo.systemUptime
        var result=try repositories != nil ? RepositoryScope.page(data,owner:term,keyword:repositories == .keyword) : page(data,term:term)
        result.parseMS=Int((ProcessInfo.processInfo.systemUptime-parsing)*1000)
        return result
    }

    func checkResponse(_ http:HTTPURLResponse)throws {
        if isDomesticWeb && (300...399).contains(http.statusCode) {throw SearchError.verify}
        if http.statusCode == 429 || (http.statusCode==403 && http.value(forHTTPHeaderField:"X-RateLimit-Remaining")=="0") {
            let value=http.value(forHTTPHeaderField:"Retry-After") ?? ""
            let formatter=DateFormatter()
            formatter.locale=Locale(identifier:"en_US_POSIX")
            formatter.dateFormat="EEE',' dd MMM yyyy HH':'mm':'ss z"
            let reset=http.value(forHTTPHeaderField:"X-RateLimit-Reset").flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
            let until=Double(value).map{Date().addingTimeInterval($0)} ?? formatter.date(from:value) ?? reset ?? Date().addingTimeInterval(60)
            throw SearchError.rate(until)
        }
        if self == .alex && [401,403].contains(http.statusCode) {throw SearchError.authorization}
        if [202,403,429].contains(http.statusCode) { throw SearchError.verify }
        if (500...599).contains(http.statusCode) { throw SearchError.temporary }
        guard http.statusCode == 200 else { throw SearchError.unavailable }
    }

    func page(_ data: Data, term: String) throws -> SearchPage {
        if self == .alex {return try AcademicIndex.page(data,term:term)}
        if isDomesticWeb {return try ChineseWebIndex.read(data,engine:self,term:term)}
        if self != .github { return SearchPage(hits: try parseWeb(data, term: term)) }
        struct Response: Decodable {
            struct Profile: Decodable { let login, html_url, type: String }
            let incomplete_results: Bool
            let items: [Profile]
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        let hits = try response.items.prefix(10).map { profile -> WebHit in
            guard ["User", "Organization"].contains(profile.type),
                  profile.login.range(of: #"^[a-zA-Z0-9-]{1,39}$"#, options: .regularExpression) != nil,
                  profile.html_url == "https://github.com/" + profile.login,
                  let url = URL(string: profile.html_url) else { throw SearchError.unavailable }
            // User search can match a display name that is absent from the returned summary.
            let level = max(.candidate, NameMatch.compare(profile.login, term: term, isLogin: true))
            return WebHit(title: profile.login, snippet: "", url: url, id: profile.html_url,
                          evidence: [MatchEvidence(engine: self, term: term, level: level)],
                          profile: profile.type == "Organization" ? "组织" : "个人")
        }
        return SearchPage(hits: hits, partial: response.incomplete_results)
    }

    private func parseWeb(_ data: Data, term: String) throws -> [WebHit] {
        guard let source = String(data: data, encoding: .utf8),
              !source.localizedCaseInsensitiveContains("<!ENTITY")
        else { throw SearchError.unavailable }
        if source.contains("anomaly-modal") || source.contains("challenge-form") { throw SearchError.verify }
        var options: XMLNode.Options = [.nodeLoadExternalEntitiesNever]
        if self == .duck { options.insert(.documentTidyHTML) }
        // Pass decoded UTF-8 text so HTML without a charset retains Chinese titles.
        guard let doc = try? XMLDocument(xmlString: source, options: options) else { throw SearchError.unavailable }
        func value(_ node: XMLNode, _ xpath: String) -> String {
            let raw = (try? node.nodes(forXPath: xpath).first?.stringValue) ?? ""
            return raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        }
        let nodes: [XMLNode]
        if self == .bing {
            guard let channel = try doc.nodes(forXPath: "/rss/channel").first else { throw SearchError.unavailable }
            nodes = try channel.nodes(forXPath: "./item")
            if nodes.isEmpty, !(try channel.nodes(forXPath:"./entry | ./result | ./items")).isEmpty {throw SearchError.unavailable}
        } else {
            nodes = try doc.nodes(forXPath: "//*[contains(concat(' ',normalize-space(@class),' '),' result__a ')]")
            if nodes.isEmpty && !source.contains("no-results") { throw SearchError.unavailable }
        }
        var hits = [WebHit]()
        for node in nodes.prefix(40) {
            let title = value(node, self == .bing ? "./title" : ".")
            let snippet = value(node, self == .bing ? "./description" :
                "ancestor::*[contains(concat(' ',normalize-space(@class),' '),' result ')][1]//*[contains(@class,'result__snippet')]")
            var link = value(node, self == .bing ? "./link" : "./@href")
            if self == .duck, let wrapper = URLComponents(string: link),
               ["duckduckgo.com","html.duckduckgo.com"].contains(wrapper.host ?? ""), wrapper.path == "/l/" {
                link = wrapper.queryItems?.first { $0.name == "uddg" }?.value ?? ""
            }
            guard let clean = Coverage.canonical(link), let original = URL(string: link) else { continue }
            let label = String(title.prefix(240)), excerpt = String(snippet.prefix(350))
            let fields = [label, clean.absoluteString.removingPercentEncoding ?? clean.absoluteString, excerpt]
            let level: NameMatch
            if SherlockIndex.match(clean,term:term) != nil {
                level = .profile
            } else {
                level = fields.map { NameMatch.compare($0, term: term) }.max() ?? .other
            }
            hits.append(WebHit(title: label, snippet: excerpt, url: original, id: clean.absoluteString,
                               evidence: [MatchEvidence(engine: self, term: term, level: level)]))
        }
        if !nodes.isEmpty && hits.isEmpty { throw SearchError.unavailable }
        return hits
    }
}

enum SearchError: Error { case unavailable, verify, temporary, quota, authorization, rate(Date) }
private final class RedirectPolicy: NSObject, URLSessionTaskDelegate {
    let engine: SearchEngine
    private var count=0
    init(_ engine: SearchEngine) { self.engine = engine }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        count += 1
        let isSearch = !engine.isDomesticWeb || request.url?.path == "/s"
        completionHandler(count<=3 && isSearch && request.url.map(engine.accepts) == true ? request : nil)
    }
}

struct SearchPage: Sendable {
    let hits: [WebHit]
    var partial = false
    var parseMS=0
}

enum NameMatch: Int, Comparable, Sendable {
    case other, candidate, variant, mention, profile, login
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    var label: String {
        switch self {
        case .login: return "登录名相同"
        case .profile: return "主页路径相同"
        case .mention: return "包含关键词"
        case .variant: return "分隔符变体"
        case .other: return "未直接匹配"
        case .candidate: return "平台候选，登录名不同"
        }
    }
    static func fold(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.folding(options: [.widthInsensitive, .caseInsensitive],
                                                           locale: Locale(identifier: "en_US_POSIX"))
    }
    static func compare(_ value: String, term: String, isLogin: Bool = false) -> Self {
        let text = fold(value), query = fold(term)
        guard !query.isEmpty else { return .other }
        if isLogin && text == query { return .login }
        if text.contains(query) { return .mention }
        // Only normalize separators inside name-like tokens. Never join words across URL paths.
        let separators = CharacterSet(charactersIn: " ._-·‐‑–—")
        let compact = query.components(separatedBy: separators).joined()
        guard compact.count >= 3 else { return .other }
        let tokens = text.components(separatedBy: CharacterSet.alphanumerics.union(separators).inverted)
        for token in tokens where token.components(separatedBy: separators).joined().contains(compact) {
            return .variant
        }
        return .other
    }
}

struct MatchEvidence: Hashable, Sendable {
    let engine: SearchEngine, term: String, level: NameMatch
}

struct WebObservation:Sendable {
    let event=UUID().uuidString
    let engine:SearchEngine,word:String,rank:Int,title:String,snippet:String,url:String
    var payload:[String:Any]{["event":event,"engine":engine.key,"word":word,"rank":rank,"title":title,"snippet":snippet,"url":url]}
}
struct WebHit: Identifiable, Sendable {
    let title: String
    var snippet: String
    let url: URL, id: String
    var evidence: [MatchEvidence]
    var profile: String? = nil
    var focus=FocusMatch()
    var observations=[WebObservation]()
    var trustedWork=false
    var repositoryID:String?
    var isFork=false
    var rankReasons=[String]()
    var rankScore=0
    var browserOnly:Bool {sources == [.google] && url.host?.lowercased()=="www.google.com"}
    var researchPayload:[String:Any]? {
        guard !evidence.isEmpty,!indirect,!browserOnly,!focus.privateURL,!focus.privatePhone else{return nil}
        return ["url":url.absoluteString,"title":title,"snippet":snippet,"trustedWork":trustedWork,"fork":isFork,
                "repositoryID":repositoryID ?? "","observations":observations.map(\.payload),"excluded":focus.rejected]
    }
    var recommended: Bool {level != .other && !focus.rejected && !focus.approximateOwner}
    var matchedTerms: [String] {
        var seen=Set<String>()
        return evidence.sorted{$0.level>$1.level}.compactMap {
            guard $0.level != .other || level == .other,seen.insert(NameMatch.fold($0.term)).inserted else {return nil}
            return $0.term
        }
    }
    var indirect:Bool {ChineseWebIndex.indirect(url)}
    var key: String { Coverage.key(id) }
    var host: String { url.host ?? id }
    var heading: String { title.isEmpty ? host : title }
    var sourceLabel: String {
        if evidence.isEmpty { return "输入的网址" }
        return SearchEngine.attribution.filter { sources.contains($0) }.map(\.rawValue).joined(separator:"、")
    }
    var matchLabel: String {
        if evidence.isEmpty {return "直接打开"}
        if profile=="公开仓库" {return "仓库所有者同名"}
        if sources == [.alex] || sources.contains(.crossref) {return matches ? "文献标题匹配":"文献索引候选"}
        return level.label
    }
    var sources: Set<SearchEngine> { Set(evidence.map(\.engine)) }
    var level: NameMatch { evidence.map(\.level).max() ?? .other }
    var matches: Bool { level >= .variant }

    static func merge(_ hits: [WebHit]) -> [WebHit] {
        var result = [WebHit]()
        for hit in hits {
            if let i = result.firstIndex(where: { Coverage.key($0.id) == Coverage.key(hit.id) }) {
                var combined = result[i].evidence
                for item in hit.evidence where !combined.contains(item) { combined.append(item) }
                let prior = result[i]
                if hit.level > prior.level || (hit.level == prior.level && hit.profile != nil) { result[i] = hit }
                result[i].profile = hit.profile ?? prior.profile
                result[i].observations=prior.observations+hit.observations
                result[i].trustedWork=prior.trustedWork || hit.trustedWork
                result[i].isFork=prior.isFork || hit.isFork
                result[i].repositoryID=prior.repositoryID ?? hit.repositoryID
                if prior.snippet.count > result[i].snippet.count { result[i].snippet = prior.snippet }
                if hit.snippet.count > result[i].snippet.count { result[i].snippet = hit.snippet }
                result[i].evidence = combined.sorted { $0.level > $1.level }
            } else { result.append(hit) }
        }
        return result.sorted {
            if ($0.sources == [.alex]) != ($1.sources == [.alex]) { return $1.sources == [.alex] }
            if $0.level != $1.level { return $0.level > $1.level }
            if $0.matchedTerms.count != $1.matchedTerms.count {return $0.matchedTerms.count > $1.matchedTerms.count}
            if $0.sources.count != $1.sources.count { return $0.sources.count > $1.sources.count }
            // A whole path segment is stronger evidence than a substring of another account.
            return $0.hasExactComponent && !$1.hasExactComponent
        }
    }

    private var hasExactComponent: Bool {
        let parts = url.pathComponents.dropFirst().map(NameMatch.fold)
        return evidence.contains { parts.contains(NameMatch.fold($0.term)) }
    }

    static func batch(_ selected: [WebHit]) -> Batch {
        var batch = Batch()
        for hit in selected where !hit.indirect && !hit.browserOnly {
            if hit.evidence.isEmpty { batch.put(hit.id, origin: .manual, kind: .local) }
            for engine in SearchEngine.attribution where hit.sources.contains(engine) {
                batch.put(hit.id, origin: engine.origin, kind: .web)
            }
        }
        batch.rows = batch.merged(with: []).list
        return batch
    }
}

import SwiftUI

struct SearchRequest: Hashable, Sendable {
    let engine: SearchEngine
    let term: String
    let exact: Bool
    let qualifier: String
    let repositories: RepositoryScope?
    init(engine: SearchEngine, term: String, exact: Bool = false, qualifier: String = "", repositories:RepositoryScope? = nil) {
        self.engine = engine
        self.term = term
        self.exact = engine == .github || (engine != .alex && exact)
        self.qualifier = engine == .github ? "" : qualifier
        self.repositories = engine == .github ? repositories : nil
    }
    var label:String {repositories == nil ? engine.rawValue:"GitHub 仓库"}
    var query: String {
        if let repositories { return repositories.query(term) }
        let head = exact && engine != .github ? "\"\(term)\"" : term
        return qualifier.isEmpty ? head : head+" "+qualifier
    }
    var browserURL: URL {
        repositories?.url(term,browser:true) ?? engine.url(term,browser:true,exact:exact,qualifier:qualifier)
    }
}

enum SearchStatus: Equatable, Sendable {
    case loading, done(Int, Int, Bool), failed(String), limited, quota, authorization, unreadable, stopped

    var label: String {
        switch self {
        case .loading: return tr("搜索中…")
        case let .done(count, relevant, partial):
            return (partial ? tr("部分结果 · ") : "") + (count == 0 ? tr("返回 0 条") : localized("匹配 \(relevant) / \(count) 条","\(relevant) / \(count) matches"))
        case .failed(let text): return tr(text)
        case .limited: return tr("需要验证或受限")
        case .quota: return tr("来源限流 · 请稍后再试")
        case .authorization: return tr("请检查密钥权限")
        case .unreadable: return tr("响应无法解析")
        case .stopped: return tr("已停止")
        }
    }
    func label(for key:SearchRequest)->String {
        if case .done=self,key.engine == .google {return tr("打开官方结果页")}
        if case let .done(count,relevant,partial)=self, key.engine == .alex && count>0 {
            return (partial ? tr("部分 · "):"")+localized("\(count) 篇文献，标题匹配 \(relevant) 篇","\(count) papers, \(relevant) title matches")
        }
        return label
    }
    static func failure(_ error: Error) -> Self {
        switch error {
        case SearchError.quota,SearchError.rate:return .quota
        case SearchError.authorization:return .authorization
        case SearchError.verify: return .limited
        case SearchError.temporary: return .failed("服务暂不可用")
        case let e as URLError:
            switch e.code {
            case .timedOut: return .failed("请求超时")
            case .secureConnectionFailed: return .failed("安全连接失败")
            case .notConnectedToInternet: return .failed("当前离线")
            default: return .failed("连接失败")
            }
        default: return .unreadable
        }
    }
}

@MainActor
final class SearchModel: ObservableObject {
    var guestOnly=false
    typealias Fetch = @Sendable (SearchRequest) async throws -> SearchPage
    private let fetch: Fetch?
    @Published var extras=ExtraSources()
    @Published private(set) var privateHits=[PrivateMatch]()
    @Published private(set) var privateStatus=[PrivateSource:String]()
    @Published private(set) var finished:Int?
    @Published private(set) var submittedTerms=[String]()
    func clearPrivate() {privateHits=[];privateStatus=[:]}
    @Published var input = ""
    @Published var alias = ""
    @Published var third = ""
    @Published var showRelated=false
    @Published var showClues=false
    @Published var details=LocalClues() {
        didSet {
            if oldValue.phoneConsent && !details.phoneConsent {
                appliedDetails.phone=""
                appliedDetails.phoneConsent=false
                // Keep protective exclusions on previously matched rows, but remove the ranking boost.
                for i in hits.indices where hits[i].focus.local.contains("电话") {
                    hits[i].focus.local.removeAll{$0=="电话"}
                    hits[i].focus.score-=18
                }
                if !hits.isEmpty { hits=ResearchRuntime.ranked(hits,task:submittedTask,terms:submittedTerms,scope:submittedOwner) }
            }
        }
    }
    @Published private(set) var appliedDetails=LocalClues()
    @Published var termFilter:String?
    @Published var direction = ""
    @Published private(set) var submittedDirection = ""
    @Published private(set) var focus = SearchFocus()
    var notes: String {direction.trimmingCharacters(in:.whitespacesAndNewlines)}
    var guided: Bool {!enteringAddress && !notes.isEmpty}
    var validDirection: Bool {direction.count <= 1000 && direction.utf8.count <= 5000}
    var brief: FocusBrief {FocusBrief(keyword:addressInput,direction:notes)}
    @Published var exact = false
    @Published var reviewing = false
    @Published var references = ""
    @Published var engines = SearchEngine.standard
    @Published var taskType="general"
    @Published var owner=""
    @Published private(set) var supplementCount=0
    var submittedTask="general",submittedOwner=""
    private var roundStart:TimeInterval=0
    private var startTime="",rateDates=[SearchEngine:Date]()
    private(set) var attempts=[[String:Any]]()
    var roundSink: (([String:Any])->Void)?
    private var observed=Set<String>()
    private var extraRequests=Set<SearchRequest>()
    private var baseRequests:[SearchRequest]{submitted.filter{!extraRequests.contains($0)}}
    @Published private(set) var hits = [WebHit]()
    @Published private(set) var status = [SearchRequest: SearchStatus]()
    @Published private(set) var submitted = [SearchRequest]()
    @Published private(set) var running = false
    @Published var showOthers = false
    @Published var selection = Set<String>()
    @Published var activeKey: String?
    @Published private(set) var address: URL?
    @Published private(set) var revision = 0
    @Published private(set) var past = [Snapshot]()
    @Published private(set) var future = [Snapshot]()
    private var retried = Set<SearchRequest>()
    private var job: Task<Void, Never>?

    init(fetch: Fetch? = nil) {
        self.fetch = fetch
    }
    convenience init(preview: [WebHit]) {
        self.init()
        input = "demo_user"
        alias = "示例"
        engines = Set(SearchEngine.allCases)
        submitted = requests
        submittedTerms=terms
        for request in submitted {
            apply(SearchPage(hits: preview.filter { hit in hit.evidence.contains { $0.engine == request.engine && $0.term == request.term } }), to: request)
        }
    }
    var terms: [String] {
        var seen=Set<String>()
        return [input,alias,third].map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
            .filter{!$0.isEmpty && seen.insert(NameMatch.fold($0)).inserted}
    }
    func relatedSlot(_ text:String)->Int? {
        let word=NameMatch.fold(text)
        return [alias,third].firstIndex{ NameMatch.fold($0.trimmingCharacters(in:.whitespacesAndNewlines))==word }
    }
    func toggleRelated(_ text:String) {
        let word=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !word.isEmpty,word.count<=80,!Self.looksLikeAddress(word),!LocalClues.resemblesNumber(word),
              NameMatch.fold(word) != NameMatch.fold(addressInput) else {return}
        if let i=relatedSlot(word) {if i==0 {alias=""} else {third=""}}
        else if alias.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {alias=word}
        else if third.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {third=word}
    }
    var addressInput: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func looksLikeAddress(_ text:String) -> Bool {
        return text.contains("://") || text.hasPrefix("//") || text.hasPrefix("/") || text.hasPrefix("~/") ||
            text.range(of: #"^[A-Za-z][A-Za-z0-9+.-]*:"#, options: .regularExpression) != nil
    }
    var enteringAddress: Bool {Self.looksLikeAddress(addressInput)}
    var directURL: URL? {
        guard !guestOnly,enteringAddress, let url = URL(string: addressInput), PreviewURL.permits(url),
              !addressInput.contains(where: \.isWhitespace) else { return nil }
        return url
    }
    var personalSearch: Bool {
        if enteringAddress && !guestOnly {return false}
        let parts=terms
        if parts.contains(where:LocalClues.restrictedGuestQuery) {return true}
        if parts.count>1 && LocalClues.restrictedGuestQuery(parts.joined(separator:" ")) {return true}
        return !notes.isEmpty && LocalClues.restrictedGuestQuery(notes)
    }
    var valid: Bool {
        if guestOnly && (!notes.isEmpty || details.count>0 || !extras.enabled.isEmpty) {return false}
        if (guestOnly || AccountBuild.cloud) && personalSearch {return false}
        if enteringAddress { return directURL != nil }
        return !addressInput.isEmpty && validDirection && details.error==nil && (!engines.isEmpty || !extras.enabled.isEmpty) && terms.allSatisfy {
            !$0.isEmpty && !Self.looksLikeAddress($0) && !LocalClues.resemblesNumber($0) && $0.count <= 80 && $0.utf8.count <= 320 &&
            $0.rangeOfCharacter(from: .controlCharacters) == nil && !$0.contains("\"")
        }
    }
    var requests: [SearchRequest] {requests(for:focus)}
    func requests(for plan:SearchFocus) -> [SearchRequest] {
        if (guestOnly || AccountBuild.cloud) && !valid {return []}
        guard !addressInput.isEmpty,!enteringAddress, !terms.contains(where:Self.looksLikeAddress),
              !terms.contains(where:LocalClues.resemblesNumber) else { return [] }
        var planRequests=SearchEngine.allCases.filter { engines.contains($0) }.flatMap { engine in
            terms.map { SearchRequest(engine: engine, term: $0, exact: exact, qualifier:plan.qualifier(for:engine),
                repositories:engine == .github && taskType=="repository" ? .keyword:nil) }
        }
        if taskType != "repository",let scope=plan.repositories,engines.contains(.github),RepositoryScope.validOwner(addressInput) {
            planRequests.append(SearchRequest(engine:.github,term:addressInput,repositories:scope))
        }
        return planRequests
    }
    var allVisible:[WebHit] {showOthers || address != nil ? hits : hits.filter(\.recommended)}
    var visible:[WebHit] {
        guard let termFilter else {return allVisible}
        return allVisible.filter{$0.matchedTerms.contains(termFilter)}
    }
    func filter(by term:String?) {
        termFilter=term
        if active==nil {activeKey=nil}
        selection.formIntersection(visible.map(\.key))
    }
    var progress:(complete:Int,total:Int) {
        let done=status.values.filter{$0 != .loading}.count + privateStatus.values.filter{$0 != "查询中…"}.count
        return (done,status.count+privateStatus.count)
    }
    var pendingLabel:String {
        let sources=SearchEngine.allCases.filter{engine in submitted.contains{ $0.engine==engine && status[$0] == .loading }}.map(\.rawValue)
        let waiting=sources + PrivateSource.allCases.filter{privateStatus[$0]=="查询中…"}.map(\.rawValue)
        switch waiting.count {
        case 0:return tr("正在合并网址与匹配线索")
        case 1:return tr("正在查询 ")+tr(waiting[0])
        default:return localized("正在查询 \(waiting.count) 个来源","Searching \(waiting.count) sources")
        }
    }
    var showingResults: Bool { !submittedTerms.isEmpty || address != nil }
    var active: WebHit? { visible.first { $0.key == activeKey } }
    var lead: WebHit? { active ?? visible.first }
    var edited: Bool {
        if let address { return directURL != address }
        return !submittedTerms.isEmpty && (taskType != submittedTask || owner != submittedOwner || baseRequests != requests || submittedTerms != terms || notes != submittedDirection || details != appliedDetails)
    }
    var presentedQuery: String {
        address?.absoluteString ?? submittedTerms.first ?? ""
    }
    func choose(_ hit: WebHit) { activeKey = hit.key }
    func move(by step: Int) {
        let list = visible
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.key == activeKey } ?? (step > 0 ? -1 : list.count)
        choose(list[max(0,min(list.count - 1,i + step))])
    }
    func setOthers(_ on: Bool) {
        showOthers = on
        selection.formIntersection(visible.map(\.key))
        if active == nil { activeKey = nil }
    }

    // Only keep small in-memory result snapshots. Back/forward never resubmit a query.
    struct Snapshot {
        let requests: [SearchRequest]
        let terms: [String]
        let direction: String
        let focus: SearchFocus
        let address: URL?
        let hits: [WebHit]
        let status: [SearchRequest: SearchStatus]
        let retried: Set<SearchRequest>
        let showOthers: Bool
        let selection: Set<String>
        let activeKey: String?
        let task:String,owner:String,extra:Set<SearchRequest>
    }
    private func snapshot() -> Snapshot {
        Snapshot(requests: submitted, terms:submittedTerms, direction:submittedDirection, focus:focus,
                 address: address, hits: hits, status: status, retried: retried,
                 showOthers: showOthers, selection: selection, activeKey: activeKey,task:submittedTask,owner:submittedOwner,extra:extraRequests)
    }
    private func restore(_ page: Snapshot) {
        clearPrivate()
        details=LocalClues()
        showClues=false;showRelated=false
        appliedDetails=LocalClues()
        termFilter=nil
        submittedTerms=page.terms
        direction=page.direction
        submittedDirection=page.direction
        focus=page.focus
        submitted = page.requests
        taskType=page.task;submittedTask=page.task;owner=page.owner;submittedOwner=page.owner
        extraRequests=page.extra;supplementCount=page.extra.count;observed=Set(page.hits.flatMap{$0.observations.map(\.event)})
        address = page.address
        hits = page.hits
        status = page.status
        retried = page.retried
        showOthers = page.showOthers
        selection = page.selection
        activeKey = page.activeKey
        input = presentedQuery
        alias = submittedTerms.dropFirst().first ?? ""
        third = submittedTerms.dropFirst(2).first ?? ""
        if !submitted.isEmpty {
            engines = Set(submitted.map(\.engine))
            exact = submitted.first { $0.engine != .github && $0.engine != .alex }?.exact ?? false
        }
        revision += 1
    }
    func travel(back: Bool) {
        guard let next = back ? past.last : future.last else { return }
        stop()
        if back { if address==nil && (!submitted.isEmpty || !showingResults) {future.append(snapshot())};past.removeLast() }
        else { if address==nil && (!submitted.isEmpty || !showingResults) {past.append(snapshot())};future.removeLast() }
        restore(next)
    }
    private func beginPage() {
        stop()
        if !submitted.isEmpty || !showingResults {past.append(snapshot())}
        if past.count > 16 { past.removeFirst() }
        future = []
        submitted = []
        clearPrivate()
        submittedTerms=[]
        showClues=false;showRelated=false
        termFilter=nil
        appliedDetails=LocalClues()
        submittedDirection=""
        focus=SearchFocus()
        status = [:]
        address = nil
        activeKey = nil
        hits = []
        selection = []
        retried = []
        attempts=[];observed=[];supplementCount=0;extraRequests=[]
        showOthers = false
        revision += 1
    }
    func revisit(_ source:[String:Any],url:URL) {
        guard !guestOnly else{return}
        let record=(source["observations"] as? [[String:Any]])?.first
        let engines=SearchEngine.attribution.filter{ candidate in (source["observations"] as? [[String:Any]])?.contains{($0["engine"] as? String)==candidate.key}==true }
        let title=source["title"] as? String ?? url.host ?? ""
        beginPage()
        input=record?["word"] as? String ?? title
        alias="";third="";direction=""
        submittedTerms=[input]
        let hit=WebHit(title:title,snippet:source["snippet"] as? String ?? "",url:url,id:url.absoluteString,
                       evidence:engines.map{.init(engine:$0,term:input,level:.candidate)},trustedWork:source["trustedWork"] as? Bool ?? false)
        hits=[hit];choose(hit)
    }
    func home() {
        if showingResults { beginPage() }
        input = ""
        alias = ""
        third = ""
        details=LocalClues()
        showClues=false;showRelated=false
        direction = ""
    }
    var chosen: [WebHit] { visible.filter { !$0.indirect && !$0.browserOnly && selection.contains($0.key) } }
    var retryable: [SearchRequest] {
        submitted.filter { request in
            guard !retried.contains(request), case .failed = status[request] else { return false }
            return !submitted.contains { $0.engine == request.engine && [.limited,.quota,.authorization].contains(status[$0]) }
        }
    }
    func start(plan:SearchFocus? = nil) {
        guard valid else { return }
        let destination = directURL
        beginPage()
        if let url = destination {
            direction=""
            details=LocalClues();alias="";third=""
            address = url
            let clean = Coverage.canonical(url.absoluteString) ?? url
            let hit = WebHit(title: url.host ?? "", snippet: "", url: url, id: clean.absoluteString, evidence: [])
            hits = [hit]
            choose(hit)
        } else {
            submittedDirection=notes
            submittedTask=taskType;submittedOwner=owner
            appliedDetails=details
            if guided && !engines.isEmpty {focus=plan ?? SearchFocus.local(notes)}
            submitted = requests
            submittedTerms=terms
            launch(submitted,withExtras:!guestOnly)
        }
    }
    func retry() {
        let pending = retryable
        guard !running, !pending.isEmpty, !edited, baseRequests == requests else { return }
        retried.formUnion(pending)
        launch(pending)
    }
    private func apply(_ page: SearchPage, to key: SearchRequest) {
        status[key] = .done(page.hits.count, page.hits.filter(\.matches).count, page.partial)
        let observed=page.hits.enumerated().map{index,value -> WebHit in
            var row=value
            row.observations=[WebObservation(engine:key.engine,word:key.term,rank:index+1,title:value.title,snippet:value.snippet,url:value.url.absoluteString)]
            return row
        }
        let merged=focus.ranking(WebHit.merge(hits+observed),details:appliedDetails)
        hits=ResearchRuntime.ranked(merged,task:submittedTask,terms:submittedTerms,scope:submittedOwner)
        if key.engine == .google,activeKey==nil,let first=observed.first {choose(first)}
    }
    private func queryPrivate(_ source:PrivateSource, _ plan:ExtraSources, terms:[String]) async {
        var count=0
        for term in terms {
            guard !Task.isCancelled else {return}
            do {
                let req=try plan.request(source,term:term)
                let data=try await ServiceLink.receive(req)
                let found=try ExtraSources.parse(source,data:data)
                guard !Task.isCancelled else {return}
                count+=found.count
                privateHits.append(contentsOf:found)
            } catch {
                if !Task.isCancelled {privateStatus[source]=count>0 ? "部分返回":"不可用，请检查设置"}
                return
            }
        }
        if !Task.isCancelled {privateStatus[source]="\(count) 条"}
    }
    func supplement(_ request:SearchRequest) {
        guard !guestOnly,!running,supplementCount<2,!submitted.contains(request),!edited,engines.contains(request.engine),
              !request.term.isEmpty,request.term.count<=80,!Self.looksLikeAddress(request.term),
              !LocalClues.resemblesNumber(request.term),!request.term.contains(where:\.isNewline) else{return}
        submitted.append(request)
        extraRequests.insert(request);supplementCount+=1
        launch([request])
    }
    var supplements:[SearchRequest] {
        guard !guestOnly else{return []}
        guard !running,!edited,address==nil,supplementCount<2,let first=submittedTerms.first else{return []}
        var offered=[SearchRequest]()
        let repoOwner=first
        if engines.contains(.github),RepositoryScope.validOwner(repoOwner),!hits.contains(where:{$0.profile=="公开仓库"}){
            offered.append(SearchRequest(engine:.github,term:repoOwner,repositories:.organization))
        }
        if let engine=SearchEngine.allCases.first(where:{engines.contains($0) && $0.isWeb && $0 != .google}) {
            offered.append(SearchRequest(engine:engine,term:first,qualifier:"官方网站"))
        }
        return offered.filter{!submitted.contains($0)}
    }
    private func recordRound(_ pending:[SearchRequest],supplement:Bool) {
        let newHits=hits.compactMap { item -> [String:Any]? in
            guard var row=item.researchPayload else{return nil}
            let list=item.observations.filter{!observed.contains($0.event)}
            if list.isEmpty{return nil}
            observed.formUnion(list.map(\.event))
            row["observations"]=list.map(\.payload)
            return row
        }
        if !pending.isEmpty {
            roundSink?(["task":submittedTask,"scope":submittedOwner,"rows":newHits,"words":submittedTerms,
                        "attempts":attempts,"started":startTime,"supplement":supplement])
        }
    }
    private func launch(_ pending: [SearchRequest],withExtras:Bool=false) {
        let plan=extras,words=submittedTerms
        if withExtras {for src in plan.enabled {privateStatus[src]="查询中…"}}
        running = true
        attempts=[]
        roundStart=ProcessInfo.processInfo.systemUptime
        startTime=ISO8601DateFormatter().string(from:Date())
        for key in pending { status[key] = .loading }
        // Schedule public and private sources together. One worker per host.
        var groups=[String:([SearchRequest],[PrivateSource])]()
        for key in pending {
            let host=key.engine.url(key.term).host ?? key.engine.key
            groups[host,default:([],[])].0.append(key)
        }
        if withExtras {
            for src in plan.enabled {
                let host=(try? plan.request(src,term:"test").url?.host) ?? src.rawValue
                groups[host,default:([],[])].1.append(src)
            }
        }
        let queues=groups.keys.sorted().compactMap{groups[$0]}
        job = Task {
            await withTaskGroup(of: Void.self) { group in
                for (index,queue) in queues.enumerated() {
                    if index>=4 {_ = await group.next()}
                    if Task.isCancelled {break}
                    group.addTask {
                        await self.run(queue.0)
                        for src in queue.1 where !Task.isCancelled {await self.queryPrivate(src,plan,terms:words)}
                    }
                }
            }
            if !Task.isCancelled {
                recordRound(pending,supplement:!withExtras)
                running = false; job = nil; if withExtras {finished=revision}
            }
        }
    }
    private func run(_ queue: [SearchRequest]) async {
        for key in queue {
            guard !Task.isCancelled else { return }
            var previous:TimeInterval?
            for attempt in 1...2 {
                let start=ProcessInfo.processInfo.systemUptime
                var sent=false
                func record(_ count:Int,ok:Bool=false,local:Int=0) {
                    let label=status[key]?.label(for:key) ?? ""
                    let end=ProcessInfo.processInfo.systemUptime
                    var entry:[String:Any]=["engine":key.engine.key,"word":key.query,"status":label,"count":count,"attempt":attempt,
                      "offset":Int((start-roundStart)*1000),"elapsed":max(0,Int((end-start)*1000)-local),"sent":sent,
                      "ok":ok,"local":local,"when":ISO8601DateFormatter().string(from:Date())]
                    if let previous {entry["wait"]=Int((start-previous)*1000)}
                    previous=end
                    attempts.append(entry)
                }
                do {
                    if let date=rateDates[key.engine],date>Date(){throw SearchError.rate(date)}
                    sent=key.engine != .google
                    let page:SearchPage
                    if let fetch {page=try await fetch(key)}
                    else {page=try await key.engine.search(key.term,exact:key.exact,academicKey:key.engine == .alex ? extras.alexToken:"",qualifier:key.qualifier,repositories:key.repositories)}
                    guard !Task.isCancelled else { return }
                    let received=ProcessInfo.processInfo.systemUptime
                    apply(page,to:key)
                    record(key.engine == .google ? 0:page.hits.count,ok:true,local:page.parseMS+Int((ProcessInfo.processInfo.systemUptime-received)*1000))
                    break
                } catch {
                    guard !Task.isCancelled else { return }
                    if case SearchError.rate(let date)=error {rateDates[key.engine]=date}
                    let failure = SearchStatus.failure(error)
                    status[key] = failure;record(0)
                    if [.limited,.quota,.authorization].contains(failure) {
                        for other in queue where status[other] == .loading { status[other] = .stopped }
                        return
                    }
                    let transient:Bool
                    switch error {
                    case SearchError.temporary:transient=true
                    case let e as URLError:transient=[.timedOut,.networkConnectionLost,.cannotConnectToHost].contains(e.code)
                    default:transient=false
                    }
                    guard transient,attempt==1,ProcessInfo.processInfo.systemUptime-start<12 else{break}
                    status[key] = .loading
                    do{try await Task.sleep(for:.milliseconds(fetch==nil ? 850:10))}catch{return}
                }
            }
        }
    }
    func stop() {
        job?.cancel()
        if running {recordRound(submitted,supplement:false)}
        job = nil
        running = false
        for key in submitted where status[key] == .loading { status[key] = .stopped }
        for src in PrivateSource.allCases where privateStatus[src] == "查询中…" {privateStatus[src]="已停止"}
    }
}

/// References never enter SearchRequest. Only compare links after receiving results.
struct Coverage {
    struct Item: Identifiable {
        let id: String
        let hit: WebHit?
        let incomplete: Bool
        var label: String {
            guard let hit else { return incomplete ? "暂未返回" : "未返回" }
            let source = hit.sources.map(\.rawValue).sorted().joined(separator: "、")
            return source + (hit.recommended ? " · 已返回" : " · 默认隐藏")
        }
    }
    let items: [Item]
    let invalid: Int
    let completed: Int
    let requests: Int
    let partial: Bool
    var returned: Int { items.filter { $0.hit != nil }.count }
    var displayed: Int { items.compactMap(\.hit).filter(\.recommended).count }
    var summary: String {
        if items.isEmpty { return tr("核对已知主页") }
        if requests == 0 { return localized("已选 \(items.count) 个样本","\(items.count) samples") }
        if completed == 0 { return tr("暂无法评估") }
        let count = "\(returned) / \(items.count)"
        if partial { return tr("部分结果 · 找回 ") + count }
        return tr("样本召回 ") + count
    }

    init(references: String, hits: [WebHit], status: [SearchRequest: SearchStatus]) {
        let successes = status.values.compactMap { value -> Bool? in
            guard case .done(_, _, let partial) = value else { return nil }
            return partial
        }
        requests = status.count
        completed = successes.count
        let incomplete = successes.count != status.count || successes.contains(true) || status.isEmpty
        partial = incomplete
        var unique = Set<String>()
        var output = [Item]()
        var skipped = 0
        let map = Dictionary(grouping: hits, by: { Self.key($0.id) })
        for line in references.split(whereSeparator: \.isNewline) {
            let link = line.trimmingCharacters(in: .whitespaces)
            guard !link.isEmpty else { continue }
            guard let clean = Self.canonical(link) else { skipped += 1; continue }
            let key = Self.key(clean.absoluteString)
            guard unique.insert(key).inserted else { continue }
            output.append(Item(id: clean.absoluteString, hit: map[key]?.first, incomplete: incomplete))
        }
        items = output
        invalid = skipped
    }

    // Only remove well-known tracking fields from otherwise bare homepages.
    // Do not turn arbitrary query-only links into the site root.
    static func canonical(_ link: String) -> URL? {
        if let clean = Report.clean(link) { return clean }
        guard link.utf8.count < 3000, !link.contains(where: \.isWhitespace),
              var parts = URLComponents(string: link),
              let query = parts.queryItems, !query.isEmpty,
              query.allSatisfy({ $0.name.lowercased().hasPrefix("utm_") ||
                  ["gclid", "fbclid"].contains($0.name.lowercased()) }) else { return nil }
        parts.query = nil
        return parts.string.flatMap(Report.clean)
    }
    static func key(_ link: String) -> String {
        // GitHub login names are case-insensitive. Other paths may be case-sensitive.
        guard let url = URL(string: link), url.host == "github.com",
              (2...3).contains(url.pathComponents.count), url.query == nil else { return link }
        return link.hasSuffix("/") ? String(link.dropLast()).lowercased():link.lowercased()
    }
}
