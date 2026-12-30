import Foundation
func runChecks(_ d:Desk) {
    func check(_ condition:Bool,_ title:String){
        if !condition {print("FAIL",title);exit(10)}
        print("OK",title)
    }
    check(d.rows.count==8 && d.rows.first?.origins.count==3 && d.rows.filter{$0.kind == .conflict}.count==1,"14 -> 8 + conflict")
    let sample=Report.read(Report.csv(d.rows))
    check(sample.allSatisfy(\.isSample) && sample[1].kind == .conflict,"demo roundtrip")
    d.kind = .conflict
    check(d.visible.count==1,"conflict filter")
    let csv="username,name,url_main,url_user,exists,http_status,error_reason\nunit,\"Desk, test\",,https://unit.invalid/alpha/?utm_source=r,Available,404,"
    let json=#"{"Two":{"url_user":"https://two.invalid/alpha","status":{"username":"unit","status":"Claimed"}}}"#
    let ndjson=#"{"sitename":"Three","status":{"url":"https://three.invalid/alpha","username":"unit","status":"Claimed"}}"#+"\n"+#"{"sitename":"Four","url_user":"https://four.invalid/alpha","status":{"username":"unit","status":"Unknown"}}"#
    var b=Batch()
    b.parse(csv,ext:"csv")
    b.parse("unit, Desk, https://unit.invalid/alpha",ext:"txt")
    b.parse(json,ext:"json");b.parse(ndjson,ext:"ndjson")
    b.parse("https://github.com/demo_user?session=remove\nhttps://github.com/demo_user\njavascript:bad\nhttps://u:p@example.invalid/q\nhttps://example.invalid/profiles?id=1\nhttps://example.invalid/profiles?id=2")
    d.ingest(b)
    check(d.rows.count==7 && !d.demo,"append canonical / duplicate / distinct ids")
    check(d.rows[0].kind == .conflict && d.rows[0].name=="Desk, test","DetectDee + Maigret CSV")
    check(d.rows[1].kind == .found && d.rows[2].name=="Three" && d.rows[3].kind == .other,"simple JSON + NDJSON")
    let github=d.rows[4]
    check(github.site.origins.count==4 && github.kind == .local && github.user=="demo_user" && !github.link.contains("?"),"all 4 directories, no inferred status")
    check(Report.read("<A HREF=\"https://github.com/demo_user\">test</A>",bookmarks:true).count==1,"bookmarks")
    d.mark(github.id,.mine);d.ingest(b)
    check(d.rows.count==7 && d.rows[4].review == .mine && d.rows[0].evidence.count==2,"idempotent + keep manual label")
    let restored=Report.read(Report.csv(d.rows))
    check(restored.count==7 && restored[4].review == .mine && restored[0].evidence==d.rows[0].evidence,"CSV restore")
    d.origin = .wmn;d.query="demo";d.review = .mine
    check(d.visible.count==1,"combined search")
    check(Report.read("").isEmpty && Report.read("{broken").isEmpty && Report.read("javascript:xxx").isEmpty,"bad input")
    check(Report.csv(Report.read("=BAD, @test, https://unit.invalid/unsafe")).contains("'=BAD"),"spreadsheet formula protection")
    check(Index.templates.values.flatMap{$0}.count==418,"Sherlock compatibility")
    d.reset()
    d.mark(d.rows[0].id,.skip)
    d.undoMark()
    check(d.rows[0].review == .todo,"undo last review")
    let csvURL=FileManager.default.temporaryDirectory.appendingPathComponent("Wudengcha-"+String(ProcessInfo.processInfo.processIdentifier)+"-verify.csv")
    try! Report.csv(d.rows).write(to:csvURL,atomically:true,encoding:.utf8)
    let batch=Batch.files([csvURL])
    check(batch.failures.isEmpty && batch.rows.count==7 && batch.rows[0].kind == .conflict && batch.rows[4].review == .mine,"on-disk file export and import")
    let before=d.rows.count
    var mixed=Batch();mixed.rows=sample
    d.ingest(mixed)
    check(d.rows.count==before && !d.error.isEmpty,"protected live list")
    d.error="";d.message="清单已保留，示例不会混入实际资料。"
}

import SwiftUI

func checkGuide() {
    let desk = Desk()
    desk.openGuide(.intro)
    precondition(desk.help && desk.guideTopic == .intro)
    desk.tryExampleFromGuide()
    precondition(!desk.help && desk.demo && desk.rows.count == 8)
    print("OK guide opens example on an empty list")
    let review = Desk()
    var batch = Batch()
    batch.parse("https://unit.invalid/alice")
    review.ingest(batch)
    review.mark(review.rows[0].id, .mine)
    review.query = "alice"
    let original = Report.csv(review.rows)
    for page in GuideTopic.allCases {
        review.openGuide(page)
        review.tryExampleFromGuide()
        precondition(review.help && review.guideTopic == page && !review.demo && review.dirty)
        review.help = false
    }
    precondition(review.query == "alice" && original == Report.csv(review.rows))
    print("OK guide keeps existing data, filters and unsaved marks")
    let blank = Desk()
    for page in GuideTopic.allCases {
        blank.openGuide(page)
        let view = NSHostingView(rootView: UserGuide(d: blank))
        view.frame = NSRect(x: 0, y: 0, width: 716, height: 506)
        view.appearance = NSAppearance(named: page == .saving ? .darkAqua : .aqua)
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {exit(11)}
        view.cacheDisplay(in: view.bounds, to: rep)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("Wudengcha-"+String(ProcessInfo.processInfo.processIdentifier)+"-"+page.rawValue+".png")
        try! rep.representation(using: .png, properties: [:])!.write(to: path)
    }
    print("OK rendered all guide topics")
}

@MainActor func checkWebSearch() {
    let term = "test+示例&1"
    let query = URLComponents(url: SearchEngine.bing.url(term), resolvingAgainstBaseURL: false)!.queryItems!
    precondition(query.count == 2 && query.last?.value == "\"" + term + "\"")
    precondition(SearchEngine.bing.accepts(URL(string: "https://cn.bing.com/search")!))
    for value in ["https://www.bing.com.evil.invalid/", "http://cn.bing.com", "https://duckduckgo.com/", "https://www.bing.com:123/"] {
        precondition(!SearchEngine.bing.accepts(URL(string: value)!))
    }
    print("OK search encoding and redirect boundaries")
    let rss = """
    <rss><channel>
    <item><title>Another result</title><link>https://unit.invalid/unrelated</link></item>
    <item><title>Test &amp; Co</title><link>https://github.com/demo_user/?ref=first</link></item>
    <item><title>About</title><link>https://unit.invalid/about</link><description>DEMO_USER</description></item>
    <item><title>unsafe</title><link>javascript:bad</link></item>
    </channel></rss>
    """
    let html = """
    <!DOCTYPE html><html><body><div class="result web-result">
    <a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fgithub.com%2Fdemo_user">个人主页</a>
    <a class="result__snippet">测试</a></div></body></html>
    """
    let bing = try! SearchEngine.bing.page(Data(rss.utf8), term: "demo_user").hits
    let duck = try! SearchEngine.duck.page(Data(html.utf8), term: "demo_user").hits
    precondition(bing.count == 3 && duck.count == 1 && duck[0].title == "个人主页" && duck[0].snippet == "测试")
    let hits = WebHit.merge(bing + duck)
    precondition(hits.count == 3 && hits.filter(\.matches).count == 2 && hits[0].sources.count == 2 && !hits[2].matches)
    print("OK search feeds, HTML redirects, matches and dedup")
    let sample = Data(#"{"incomplete_results":false,"items":[{"login":"sample-person","html_url":"https://github.com/sample-person","type":"User"}]}"#.utf8)
    let candidates = try! SearchEngine.github.page(sample, term: "示例").hits
    precondition(candidates.count == 1 && candidates[0].level == .candidate && !candidates[0].matches)
    print("OK GitHub display-name candidates remain separate from direct matches")
    for (name, rows) in [("search", nil), ("hits", Optional(hits + candidates))] {
        let view = NSHostingView(rootView: SearchBrowser(desk: Desk(), model: rows.map { SearchModel(preview:$0) } ?? SearchModel()))
        view.frame = NSRect(x: 0, y: 0, width: 1120, height: 710)
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("Wudengcha-\(ProcessInfo.processInfo.processIdentifier)-\(name).png")
        try! rep.representation(using: .png, properties: [:])!.write(to: path)
    }
    for engine in SearchEngine.allCases {
        for bad in ["<html>verification</html>", "<html><form id='challenge-form'></form></html>", "<!ENTITY x>"] {
            precondition((try? engine.page(Data(bad.utf8), term: "demo_user")) == nil)
        }
    }
    let empty = try! SearchEngine.bing.page(Data("<rss><channel/></rss>".utf8), term: "demo_user").hits
    precondition(empty.isEmpty)
    print("OK empty vs blocked responses")
    let batch = WebHit.batch([hits[0]])
    let desk = Desk()
    desk.ingest(batch)
    precondition(desk.rows.count == 1 && desk.rows[0].review == .todo && desk.rows[0].kind == .web)
    desk.mark(desk.rows[0].id, .mine)
    desk.ingest(batch)
    desk.origin = .duck
    precondition(desk.visible.count == 1)
    let restored = Report.read(Report.csv(desk.rows))
    precondition(restored.count == 1 && restored[0].kind == .web && restored[0].review == .mine &&
                 restored[0].origins == [.bing, .duck])
    var report = Batch()
    report.put(hits[0].id, name:"Report", origin:.maigret, kind:.absent)
    desk.ingest(report)
    precondition(desk.rows[0].kind == .absent && desk.rows[0].review == .mine && desk.rows[0].origins.count == 3)
    print("OK web sources and reviews survive CSV, original report takes precedence")
}

private actor MockSearch {
    private var calls = [SearchRequest: Int]()
    func count(_ request: SearchRequest) -> Int { calls[request, default: 0] }
    func respond(_ key: SearchRequest) async throws -> SearchPage {
        calls[key, default: 0] += 1
        if key.engine == .duck { throw SearchError.verify }
        if key.engine == .bing && calls[key, default:0] <= 2 { throw URLError(.timedOut) }
        if key.engine == .github && key.term == "示例" { return SearchPage(hits: [], partial: true) }
        let data = Data(#"{"incomplete_results":false,"items":[{"login":"sample-name","html_url":"https://github.com/sample-name","type":"User"}]}"#.utf8)
        if key.engine == .github { return try key.engine.page(data, term: key.term) }
        return SearchPage(hits: [])
    }
}

@MainActor
func checkSearchState() async {
    let github = SearchEngine.github
    let url = github.url("测试 + 字")
    let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
    precondition(github.accepts(url) && !github.accepts(URL(string:"https://other.invalid")!))
    precondition(fields.first { $0.name == "q" }?.value == "\"测试 + 字\" in:login,name")
    let bad = Data(#"{"incomplete_results":false,"items":[{"login":"x","type":"User","html_url":"https://other.invalid/x"}]}"#.utf8)
    precondition((try? github.page(bad, term: "x")) == nil)
    print("OK GitHub search scope, encoding and profile URL validation")
    for value in ["样例 Ｍax", "样例_Max", "样例-Max", "样例.Max", "样例·Max"] {
        precondition(NameMatch.compare(value, term: "样例max") == .variant)
    }
    precondition(NameMatch.compare("样例ＭＡＸ", term: "样例max") == .mention)
    precondition(NameMatch.compare("样例/max", term: "样例max") == .other)
    precondition(NameMatch.compare("abc123", term: "abc", isLogin: true) == .mention)
    precondition(NameMatch.compare("Example", term: "样例") == .other)
    print("OK Unicode names, separators, substrings and path boundaries")
    let mock = MockSearch()
    let model = SearchModel { try await mock.respond($0) }
    model.input = "sample-name"
    model.alias = "ＳＡＭＰＬＥ-name"
    precondition(model.engines == SearchEngine.standard && model.requests.count == 5 && model.engines == [.bing,.duck,.alex,.baidu,.so])
    model.alias = "示例"
    model.engines = Set(SearchEngine.allCases)
    model.start()
    func settle() async {
        for _ in 0..<300 where model.running { try? await Task.sleep(nanoseconds: 10_000_000) }
        precondition(!model.running)
    }
    await settle()
    let exact = SearchRequest(engine: .github, term: "sample-name")
    let partial = SearchRequest(engine: .github, term: "示例")
    let stopped = SearchRequest(engine: .duck, term: "示例")
    precondition(model.status[exact] == .done(1, 1, false) && model.status[partial] == .done(0, 0, true))
    let n = await mock.count(stopped)
    precondition(model.status[stopped] == .stopped && n == 0 && model.retryable.count == 2)
    precondition(model.visible.count == 1 && model.visible.first?.level == .login)
    print("OK independent terms, partial results, throttling and withheld second request")
    let hit = model.visible[0]
    model.selection.insert(hit.id)
    model.retry()
    await settle()
    let githubCalls = await mock.count(exact)
    precondition(githubCalls == 1 && model.chosen.count == 1 && model.retryable.isEmpty)
    precondition(model.status[SearchRequest(engine: .bing, term: "示例")] == .done(0, 0, false))
    print("OK retry only transient failures, keep successful requests and selection")
    let data = Data("<rss><channel><item><title>sample-name</title><link>https://github.com/sample-name/</link></item><item><title>sample-name</title><link>https://unit.invalid/post</link></item></channel></rss>".utf8)
    let others = try! SearchEngine.bing.page(data, term: "sample-name").hits
    let merged = WebHit.merge(others.reversed() + [hit])
    precondition(merged.count == 2 && merged[0].level == .login && merged[0].evidence.count == 2)
    let restored = Report.read(Report.csv(WebHit.batch(merged).rows))
    precondition(restored[0].origins == [.bing, .github] && restored[0].review == .todo && restored[0].kind == .web)
    print("OK evidence ranking, distinct sites, sources and review round trip")
    let cancelled = SearchModel { _ in
        try? await Task.sleep(nanoseconds: 10_000_000)
        return SearchPage(hits: [hit])
    }
    cancelled.input = "sample-name"
    cancelled.start()
    await Task.yield()
    cancelled.stop()
    try? await Task.sleep(nanoseconds: 30_000_000)
    precondition(!cancelled.running && cancelled.hits.isEmpty && cancelled.status.values.first == .stopped)
    print("OK stopped requests cannot overwrite results")
}

@MainActor
func checkCoverage() {
    let term = "sample"
    let key = SearchRequest(engine: .bing, term: term)
    let second = SearchRequest(engine: .github, term: term)
    let raw = """
    <rss><channel>
    <item><title>Site</title><link>https://home.invalid/?utm_source=feed</link></item>
    <item><title>Sample</title><link>https://github.com/Sample/</link></item>
    <item><title>Sample repo</title><link>https://github.com/sample/repo</link></item>
    <item><title>Unrelated query</title><link>https://home.invalid/?view=private</link></item>
    </channel></rss>
    """
    let hits = try! SearchEngine.bing.page(Data(raw.utf8), term: term).hits
    let refs = "https://home.invalid/\nhttps://github.com/sample\nhttps://github.com/SAMPLE/\nfile:///invalid"
    let full = Coverage(references: refs, hits: hits, status: [key: .done(3,2,false)])
    precondition(hits.count == 3 && full.items.count == 2 && full.invalid == 1 && full.returned == 2 && full.displayed == 1)
    precondition(!full.partial && Coverage.canonical("https://home.invalid/?foo=bar") == nil)
    precondition(Coverage.key("https://unit.invalid/Case") != Coverage.key("https://unit.invalid/case"))
    print("OK known URL recall, hidden results, safe tracking cleanup and case handling")
    let down = Coverage(references: refs, hits: [], status: [key: .failed("请求超时")])
    let mixed = Coverage(references: refs, hits: [hits[0]], status: [key: .done(1,0,false), second: .limited])
    let incomplete = Coverage(references: refs, hits: [], status: [second: .done(0,0,true)])
    let empty = Coverage(references: refs, hits: [], status: [key: .done(0,0,false)])
    precondition(down.summary == "暂无法评估" && mixed.partial && mixed.returned == 1)
    precondition(incomplete.partial && !empty.partial && empty.summary == "样本召回 0 / 2")
    print("OK no responses, partial responses and complete empty results are distinct")
    let model = SearchModel()
    model.engines = Set(SearchEngine.allCases)
    model.input = "alpha+测试"
    let before = model.requests
    model.references = refs
    precondition(before == model.requests)
    precondition(!model.exact)
    model.exact = true
    precondition(model.requests.filter{$0.engine != .alex}.allSatisfy(\.exact))
    model.exact = false
    for key in model.requests {
        let url = key.engine.url(key.term, exact: key.exact)
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == (key.engine == .alex ? "search":key.engine == .baidu ? "wd":"q") }!.value!
        precondition(key.engine == .github ? query.hasPrefix("\"alpha+测试\"") : query == "alpha+测试")
        precondition(!url.absoluteString.contains("home.invalid"))
    }
    print("OK local-only references, broad query encoding and unchanged GitHub scope")
}

@MainActor func checkBrowserRelease() {
    let gh=SearchEngine.github
    let sample=Data(#"{"incomplete_results":false,"items":[{"login":"swiftlang-1","type":"User","html_url":"https://github.com/swiftlang-1"},{"login":"swiftlang","type":"Organization","html_url":"https://github.com/swiftlang"}]}"#.utf8)
    let hits=try! gh.page(sample,term:"swiftlang").hits
    let rss=Data("<rss><channel><item><title>Swift</title><link>https://github.com/SwiftLang/</link><description>Group</description></item></channel></rss>".utf8)
    let webpage=try! SearchEngine.bing.page(rss,term:"swiftlang").hits[0]
    let merged=WebHit.merge(hits+[webpage])
    precondition(merged.count==2 && merged[0].profile=="组织" && merged[0].sources.count==2 &&
                 merged[0].snippet=="Group" && merged[0].level == .login && merged[0].sherlockSite=="GitHub")
    precondition(!gh.url("swiftlang").absoluteString.contains("type%3Auser"))
    print("OK organizations, exact login first, combined sources and snippet")
    precondition(SherlockIndex.match(URL(string:"https://www.reddit.com/user/Example/")!,term:"example") != nil)
    precondition(SherlockIndex.match(URL(string:"https://github.com/ex/repo")!,term:"ex") == nil)
    precondition(SherlockIndex.match(URL(string:"https://github.com.evil.invalid/ex")!,term:"ex") == nil)
    precondition(SherlockIndex.match(URL(string:"https://github.com/topics")!,term:"topics") == nil)
    var b=Batch()
    b.put("https://github.com/SWIFTLANG",user:"swiftlang",origin:.sherlock,kind:.found,review:.mine)
    let match=WebHit.batch([merged[0]]).merged(with:b.rows).list
    precondition(match.count==1 && match[0].kind == .found && match[0].review == .mine)
    precondition(SherlockIndex.reportMatches(match,terms:["SWIFTlang"]).count==1)
    print("OK Sherlock exact profiles, local reports and preserved review")
    let m=SearchModel()
    m.input="https://github.com/swiftlang?ref=sample"
    precondition(m.valid && m.requests.isEmpty)
    m.start()
    precondition(m.active?.host=="github.com" && !m.running && m.submitted.isEmpty)
    precondition(EvidenceSet(m.hits,incomplete:false).items.isEmpty)
    m.home()
    precondition(m.past.count==1 && m.active==nil)
    for candidate in ["http://example.com/","https://user:pass@example.com","file:///tmp/file", "https://127.0.0.1",
                      "https://192.168.1.3","https://localhost","https://intra.local/","https://[::1]/",
                      "https://example.com:333/","data:text/plain,test","javascript:alert(1)"] {
        m.input=candidate
        precondition(!m.valid && m.requests.isEmpty)
    }
    print("OK direct URL separated from search, previews reject unsafe destinations")
    let p=SearchModel(preview:merged.map{hit in
        var item=hit
        item.evidence=[MatchEvidence(engine:.github,term:"demo_user",level:hit.level)]
        return item
    })
    p.move(by:1);let first=p.activeKey;p.move(by:1)
    precondition(first != nil && first != p.activeKey)
    p.selection.insert(first!)
    p.home()
    p.travel(back:true)
    precondition(p.hits.count==2 && p.selection.contains(first!) && !p.running)
    p.travel(back:false)
    precondition(!p.showingResults && !p.running)
    print("OK navigation history, keyboard movement and no network replay")
    let papers=Data(#"{"results":[{"id":"https://openalex.org/W123","display_name":"A SwiftLang Study","publication_year":2026,"cited_by_count":17,"doi":"https://doi.org/10.1/example"},{"id":"https://wrong.example.org/x","display_name":"x"}]}"#.utf8)
    let page=try! AcademicIndex.page(papers,term:"swiftlang")
    precondition(page.partial && page.hits.count==1 && page.hits[0].snippet.contains("17"))
    precondition(WebHit.merge(page.hits+merged).last?.sources == [.alex])
    precondition(SearchStatus.failure(SearchError.quota) == .quota)
    print("OK OpenAlex work parsing, safe IDs, quota and evidence order")
    var links=ExtraSources()
    links.khoj=ServiceLink(enabled:true,origin:"https://notes.example.com",token:"")
    let request=try! links.request(.khoj,term:"a + 中文&b")
    precondition(request.url!.path=="/api/search" && request.url!.absoluteString.contains("%2B"))
    let note=try! ExtraSources.parse(.khoj,data:Data(#"[{"additional":{"heading":"test"},"entry":"private-note-01"}]"#.utf8))
    let contact=try! ExtraSources.parse(.monica,data:Data(#"{"data":[{"attributes":{"name":"private-name-01","nickname":"nick","phone":"discarded"}}]}"#.utf8))
    precondition(note.first?.excerpt=="private-note-01" && contact.first?.excerpt=="nick")
    precondition(!ServiceLink(enabled:true,origin:"http://remote.example.org").valid)
    precondition(ServiceLink(enabled:true,origin:"http://127.0.0.1:5002").valid)
    precondition(!ServiceLink(enabled:true,origin:"https://example.org?anything=1").valid)
    print("OK Khoj and Monica request boundaries and private response fields")
    let redacted=PrivacyMask.local("测试 someone@example.com +86 13812345678 192.168.1.20")
    precondition(!redacted.contains("someone") && !redacted.contains("1381") && !redacted.contains("192."))
    let filtered=try! PrivacyMask.mask("✨张三xyz",spans:[.init(start:1,end:3,entity_type:"PERSON"),.init(start:2,end:3,entity_type:"PERSON")])
    precondition(filtered=="✨【已遮盖】xyz")
    precondition((try? PrivacyMask.mask("x",spans:[.init(start:0,end:4,entity_type:"OTHER")]))==nil)
    print("OK Presidio offsets, overlapping masks and invalid range rejection")
    let common=EvidenceSet(merged,incomplete:true)
    let requestBody=common.prompt(goal:"")
    precondition(!requestBody.contains("private-note") && !requestBody.contains("private-name") && requestBody.contains("未完整返回"))
    let user=AIConnection(kind:.api,service:.custom,baseURL:"https://api.example.com/v1",model:"cloud-model")
    precondition(user.endpoint?.absoluteString=="https://api.example.com/v1/chat/completions")
    precondition(AIConnection(kind:.api,baseURL:"https://example.com?secret=1",model:"x").endpoint==nil)
    let good=try! CloudAPI.decode(Data(#"{"choices":[{"message":{"content":"summary [1]"}}]}"#.utf8),code:200)
    precondition(good=="summary [1]" && (try? CloudAPI.decode(Data(),code:302))==nil)
    precondition(!String(decoding:try! JSONEncoder().encode(user),as:UTF8.self).lowercased().contains("secret"))
    let test=AnalysisReport(evidence:common,provider:"云端",body:"## 证据\nExample <note> & [99]",date:Date())
    let docs=ReportDocument.parts(test)
    precondition(test.warning != nil && docs.count==5 && docs.values.allSatisfy{(try? XMLDocument(xmlString:$0)) != nil})
    print("OK API endpoints, no saved key, untrusted XML escaping and report citations")
    let current=AppRelease(version:"3.0",build:7)
    precondition(AppRelease(version:"3.10",build:1).newer(than:.init(version:"3.9",build:7)))
    precondition(!AppRelease(version:"2.9",build:12).newer(than:current))
    precondition(!AppRelease(version:"3.0.0",build:7).newer(than:current))
    precondition(!AppRelease(version:"3a",build:8).newer(than:current))
    if AccountBuild.local {
        precondition((try? LocalUpgrade.inspect(Bundle.main.bundleURL)) == nil)
    } else {
        let package=try! LocalUpgrade.inspect(Bundle.main.bundleURL)
        precondition(package.release == AppRelease.current && (try? package.validate(against:package)) == nil)
    }
    var feedback=FeedbackDraft()
    precondition(!feedback.valid)
    feedback.content="sample feedback"
    precondition(feedback.valid && !feedback.formatted.contains("macOS") && !feedback.formatted.contains("swiftlang"))
    precondition(Bundle.main.url(forResource:"SearchCredits",withExtension:"txt") != nil)
    print("OK update signature and version checks, feedback minimization and licenses")
}

@MainActor
func checkDirectedSearch() async {
    let keyword="swiftlang"
    let direction="优先找 Swift 编程语言的官方组织和源码，排除教程"
    let page=Data("""
    <rss><channel>
      <item><title>swiftlang news</title><link>https://sample.invalid/news</link></item>
      <item><title>swiftlang 官方组织</title><link>https://github.com/swiftlang</link></item>
      <item><title>swiftlang 源码</title><link>https://sample.invalid/source</link></item>
      <item><title>swiftlang 教程</title><link>https://sample.invalid/learn</link></item>
      <item><title>Unrelated</title><link>https://sample.invalid/other</link></item>
    </channel></rss>
    """.utf8)
    let model=SearchModel { request in
        if request.engine == .bing {return try SearchEngine.bing.page(page,term:request.term)}
        return SearchPage(hits:[])
    }
    func settle() async {
        for _ in 0..<150 where model.running {try? await Task.sleep(for:.milliseconds(10))}
        precondition(!model.running)
    }
    func descendants(_ view:NSView)->[NSView] {[view]+view.subviews.flatMap {descendants($0)}}
    let desk=Desk()
    let empty=render(SearchBrowser(desk:desk,model:model),"smallHome",950,640)
    let fields=descendants(empty)
    guard let notes=fields.first(where:{$0 is NotesView}) as? NotesView else {preconditionFailure("missing direction editor")}
    precondition(notes.bounds.height >= 59 && notes.bounds.width > 450 && !notes.isRichText)
    precondition(DetectiveTheme.scene != nil && fields.contains(where:{$0 is NSTextField}))
    print("OK detective artwork and both input areas at minimum window size")
    var nextField=false
    let field=AddressField(text:Binding(get:{model.input},set:{model.input=$0}),focused:.constant(true),request:0,
                           size:16,send:{model.start()},nextField:{nextField=true},move:{_ in},stop:{})
    let callback=field.makeCoordinator()
    let control=NSTextField(string:keyword)
    let editor=NSTextView()
    precondition(callback.control(control,textView:editor,doCommandBy:#selector(NSResponder.insertTab(_:))) && nextField)
    precondition(callback.control(control,textView:editor,doCommandBy:#selector(NSResponder.insertNewline(_:))))
    await settle()
    precondition(model.submittedTerms==[keyword] && model.submitted.count==5 && model.visible.count==4 && model.focus.empty)
    precondition(model.visible[0].sherlockSite=="GitHub")
    let baseline=model.submitted
    print("OK Return submits keywords without notes and Tab reaches the optional field")
    model.home()
    model.input=keyword
    model.direction=direction
    _=render(SearchBrowser(desk:desk,model:model),"withNotes",1190,760)
    precondition(callback.control(control,textView:editor,doCommandBy:#selector(NSResponder.insertNewline(_:))))
    await settle()
    precondition(model.submitted==baseline && !model.edited && !model.focus.fromAI && model.focus.reportGoal.isEmpty)
    precondition(model.focus.exclude.contains("教程") && model.visible.count==3)
    precondition(model.visible[0].sherlockSite=="GitHub" && model.visible[1].heading.hasSuffix("源码"))
    precondition(model.hits.last?.focus.rejected==true && model.visible.last?.heading.hasSuffix("news")==true)
    precondition(!EvidenceSet(model.visible,incomplete:false).prompt(goal:"").contains(direction))
    precondition(!Report.csv(WebHit.batch(model.visible).rows).contains("排除教程"))
    print("OK local clues reorder and exclude while private notes stay out of requests, CSV and reports")
    model.setOthers(true)
    let excluded=model.hits.first(where:{$0.focus.rejected})!
    model.choose(excluded)
    model.selection=[excluded.key]
    model.setOthers(false)
    precondition(model.activeKey==nil && model.selection.isEmpty)
    let coverage=Coverage(references:excluded.id,hits:model.hits,status:model.status)
    precondition(coverage.returned==1 && coverage.displayed==0)
    print("OK hidden evidence can be reviewed and hidden selections cannot persist")
    let response=#"{"web":"Swift official GitHub","academic":"Swift programming language","prefer":["源码","source code","源码","官方","教程"],"exclude":["教程","tutorial"]}"#
    var plan=try! SearchFocus.decode(response)
    precondition(plan.prefer==["源码","source code","官方"] && plan.exclude.count==2 && plan.reportGoal.isEmpty)
    plan.repositories = .organization
    plan.guideReport=true
    model.exact=true
    model.alias="第二名称"
    model.engines=[.bing,.duck,.github,.alex]
    let queries=model.requests(for:plan)
    precondition(queries.count==9 && queries.filter{$0.repositories != nil}.count==1)
    for query in queries {
        let parts=URLComponents(url:query.browserURL,resolvingAgainstBaseURL:false)!
        let value=parts.queryItems!.first{$0.name==(query.engine == .alex ? "search":"q")}!.value!
        if query.repositories != nil {precondition(value=="org:swiftlang is:public")}
        else if query.engine == .github {precondition(value=="\"\(query.term)\" in:login,name")}
        else {precondition(value==query.query && value.contains(query.term) && !value.contains("排除"))}
    }
    print("OK reviewed terms only, exact phrase boundaries, independent aliases and one public owner query")
    for bad in ["https://sample.invalid/x","site:other","someone@example.com","line | next","a -unsafe",String(repeating:"超",count:49)] {
        precondition((try? SearchFocus.reviewed(web:bad,academic:"",prefer:[],exclude:[]))==nil)
    }
    for bad in ["a\n{}","{}","[]","{\"web\":\"x\"}",#"{"web":"","academic":"","prefer":[],"exclude":[]}"#] {
        precondition((try? SearchFocus.decode(bad))==nil)
    }
    let brief=FocusBrief(keyword:keyword,direction:"已知 https://example.com/path /Users/example/private a@b.com 192.168.0.7")
    for bad in ["example.com","/Users/","private","a@b","192.168.0"] {precondition(!brief.prompt.contains(bad))}
    precondition(brief.prompt.contains(keyword) && brief.prompt.contains("已遮盖"))
    print("OK planner rejects URLs, operators, malformed JSON and obscures sensitive input")
    let repo=#"{"incomplete_results":false,"items":[{"full_name":"swiftlang/swift","html_url":"https://github.com/swiftlang/swift","description":"The Swift Programming Language","language":"C++","stargazers_count":1200,"visibility":"public"}]}"#
    let valid=try! RepositoryScope.page(Data(repo.utf8),owner:keyword)
    precondition(valid.hits.count==1 && valid.hits[0].sherlockSite==nil && valid.hits[0].profile=="公开仓库")
    precondition((try? RepositoryScope.page(Data(repo.utf8),owner:"other"))==nil)
    precondition((try? RepositoryScope.page(Data(repo.replacingOccurrences(of:"public",with:"private").utf8),owner:keyword))==nil)
    precondition(!RepositoryScope.validOwner("a--b") && !RepositoryScope.validOwner("a/b") && !RepositoryScope.validOwner("中文"))
    let near=WebHit(title:"swiftlang-user",snippet:"",url:URL(string:"https://github.com/swiftlang-user")!,
                    id:"https://github.com/swiftlang-user",evidence:[.init(engine:.github,term:keyword,level:.mention)],profile:"个人")
    let ranked=plan.ranking([near]+valid.hits)
    precondition(ranked.filter(\.recommended).count==1 && ranked.first?.profile=="公开仓库" && near.recommended)
    print("OK owner-focused search separates similar handles without discarding them")
    print("OK public repository validation, owner, visibility and Sherlock profile boundaries")
    model.start(plan:plan)
    await settle()
    precondition(model.focus==plan && model.submitted==queries && !model.edited)
    precondition(model.focus.reportGoal.contains("源码") && !model.focus.reportGoal.contains(direction))
    _=render(SearchBrowser(desk:desk,model:model),"directed",950,640)
    _=render(FocusSheet(model:model,connection:AIConnection(),automatic:true,search:{_ in},configure:{}),"plan",680,554)
    let done=model.finished
    model.home()
    precondition(model.direction.isEmpty && model.focus.empty)
    model.travel(back:true)
    precondition(model.submitted==queries && model.focus==plan && model.notes==direction && model.exact && !model.edited)
    precondition(model.finished==done && !model.running && model.alias=="第二名称")
    model.direction+="。补充线索"
    precondition(model.edited)
    model.travel(back:true)
    precondition(!model.focus.fromAI && model.notes==direction && model.submitted==baseline && model.alias.isEmpty)
    print("OK search history restores notes and plans without contacting AI or repeating queries")
    model.home()
    model.input=keyword
    let fresh=render(SearchBrowser(desk:desk,model:model),"keyword",950,640)
    let text=descendants(fresh).first(where:{$0 is NotesView}) as! NotesView
    let initial=model.revision
    text.handleReturn(.shift)
    precondition(model.revision==initial && text.string.contains("\n"))
    model.direction=direction
    text.handleReturn([])
    await settle()
    precondition(model.revision==initial+1 && model.submitted==baseline)
    model.direction=String(repeating:"字",count:1001)
    precondition(!model.valid)
    model.direction=""
    model.alias="file:///private"
    precondition(!model.valid && model.requests.isEmpty)
    model.alias=""
    model.input="https://example.org/"
    model.direction=direction
    precondition(model.directURL != nil && model.requests.isEmpty && !model.guided)
    print("OK optional editor Return, Shift-Return, length limits and direct address privacy")
    let work=Data(#"{"results":[{"id":"https://openalex.org/W1234567890","display_name":"Swift","publication_year":2024}]}"#.utf8)
    let papers=try! AcademicIndex.page(work,term:"Swift").hits
    let evidence=EvidenceSet(papers,incomplete:false)
    precondition(evidence.items.first?.url=="https://openalex.org/W1234567890")
    precondition(PrivacyMask.local("1234567890") != "1234567890")
    let session=ReportSession()
    session.analyzePublic(papers,partial:false,focus:plan)
    precondition(!session.busy && session.automatic==nil && session.evidence.items.isEmpty)
    print("OK canonical OpenAlex IDs remain citable while ordinary numbers stay masked and automatic AI defaults off")
}

@MainActor
func render<V:View>(_ root:V, _ name:String, _ width:CGFloat, _ height:CGFloat) -> NSView {
    let view=NSHostingView(rootView:root.environment(\.colorScheme,.dark))
    view.appearance=NSAppearance(named:.darkAqua)
    view.frame=NSRect(x:0,y:0,width:width,height:height)
    view.layoutSubtreeIfNeeded()
    let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
    view.cacheDisplay(in:view.bounds,to:rep)
    let temp=FileManager.default.temporaryDirectory
    let url=temp.appendingPathComponent("Wudengcha-\(ProcessInfo.processInfo.processIdentifier)-\(name).png")
    try! rep.representation(using:.png,properties:[:])!.write(to:url)
    return view
}
