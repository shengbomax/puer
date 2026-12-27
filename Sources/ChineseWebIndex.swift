import Foundation

/// Only read the search index. A result is never visited just to resolve a redirect.
enum ChineseWebIndex {
    static func indirect(_ url:URL) -> Bool {
        guard let host=url.host?.lowercased() else {return false}
        return ["www.baidu.com","baidu.com","www.so.com","so.com"].contains(host)
            && ["/link","/link/","/s","/url"].contains(url.path)
    }
    static func partial(_ data:Data,engine:SearchEngine,term:String) throws -> SearchPage? {
        guard engine.isDomesticWeb else {return nil}
        let marker=Data((engine == .so ? "</li>":"</div>").utf8)
        guard let ending=data.range(of:marker,options:.backwards) else {return nil}
        do {
            let result=try read(data.subdata(in:0..<ending.upperBound),engine:engine,term:term)
            return result.hits.isEmpty ? nil:SearchPage(hits:result.hits,partial:true)
        } catch SearchError.verify {throw SearchError.verify}
        catch {return nil}
    }
    static func read(_ data:Data,engine:SearchEngine,term:String) throws -> SearchPage {
        guard engine.isDomesticWeb,data.count < 4_000_000,
              let html=String(data:data,encoding:.utf8),!html.localizedCaseInsensitiveContains("<!ENTITY")
        else {throw SearchError.unavailable}
        let lower=String(html.prefix(28_000)).lowercased()
        if ["百度安全验证","百度安全校验","360搜索安全验证","请输入验证码","访问验证","/ds_svcp.html","challenge-form",
            "访问过于频繁","<title>安全验证","<title>验证中心","<title>访问受限"].contains(where:lower.contains) {
            throw SearchError.verify
        }
        guard let doc=try? XMLDocument(xmlString:html,options:[.nodeLoadExternalEntitiesNever,.documentTidyHTML]) else {
            throw SearchError.unavailable
        }
        let lookup=engine == .baidu
            ? "//*[@id='content_left']//h3//a[@href] | //*[@mu]//h3//a[@href] | //h3[contains(concat(' ',normalize-space(@class),' '),' t ')]//a[@href]"
            : "//h3[contains(@class,'res-title')]//a[@href] | //li[contains(@class,'res-list')]//h3//a[@href]"
        let nodes=try doc.nodes(forXPath:lookup)
        if nodes.isEmpty {
            if ["没有找到与","没有找到相关","没有找到符合","未找到相关","抱歉，没有找到"].contains(where:html.contains) {
                return SearchPage(hits:[])
            }
            throw SearchError.unavailable
        }
        var hits=[WebHit]()
        func plain(_ value:String) -> String {value.split(whereSeparator:\.isWhitespace).joined(separator:" ")}
        for node in nodes.prefix(35) {
            guard let anchor=node as? XMLElement else {continue}
            let title=String(plain(node.stringValue ?? "").prefix(240))
            guard !title.isEmpty else {continue}
            let parentQuery=engine == .baidu ? "ancestor::div[@mu or @data-landurl or @data-log or contains(@class,'result')][1]" :
                "ancestor::li[contains(@class,'res-list')][1]"
            let block=(try? node.nodes(forXPath:parentQuery).first) as? XMLElement
            // Organic results can expose either the canonical URL, or just a short-lived jump link.
            var urls=[String]()
            for element in [anchor,block].compactMap({$0}) {
                if element.attribute(forName:"data-tuiguang") != nil {urls=[];break}
                for name in ["data-mdurl","mu","data-landurl","data-url","data-land-url"] {
                    if let value=element.attribute(forName:name)?.stringValue {urls.append(value)}
                }
                for name in ["data-log","data-tools","data-click"] {
                    guard let raw=element.attribute(forName:name)?.stringValue,raw.utf8.count < 12_000,
                          let map=try? JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any] else {continue}
                    for key in ["mu","url","landurl"] {if let value=map[key] as? String {urls.append(value)}}
                }
            }
            guard block?.attribute(forName:"data-tuiguang")==nil, anchor.attribute(forName:"data-tuiguang")==nil else {continue}
            if let value=anchor.attribute(forName:"href")?.stringValue {urls.append(value)}
            let possible=urls.compactMap { candidate -> URL? in
                let raw=candidate.hasPrefix("//") ? "https:"+candidate : candidate
                guard let url=URL(string:raw),let clean=Coverage.canonical(raw) else {return nil}
                if indirect(url) && (url.path != "/link" || url.query == nil || !engine.accepts(url)) {return nil}
                return PreviewURL.permits(url) || clean.scheme=="http" ? url:nil
            }
            guard let destination=possible.first(where:{!indirect($0)}) ?? possible.first,
                  let clean=Coverage.canonical(destination.absoluteString) else {continue}
            let excerptQuery=engine == .baidu ?
                ".//*[contains(@class,'abstract') or contains(@class,'content-summary') or contains(@class,'c-span-last') or contains(@class,'c-line-clamp')]" :
                ".//*[contains(@class,'res-list-summary') or contains(@class,'res-desc') or contains(@class,'res-comm-con')]"
            let summary=(try? block?.nodes(forXPath:excerptQuery).first?.stringValue) ?? ""
            let snippet=String(plain(summary).prefix(350))
            let identity=indirect(destination) ? destination.absoluteString : clean.absoluteString
            let fields=[title,snippet,indirect(destination) ? "":clean.absoluteString.removingPercentEncoding ?? clean.absoluteString]
            let match=SherlockIndex.match(clean,term:term) != nil ? NameMatch.profile :
                (fields.map{NameMatch.compare($0,term:term)}.max() ?? .other)
            hits.append(WebHit(title:title,snippet:snippet,url:destination,id:identity,
                               evidence:[MatchEvidence(engine:engine,term:term,level:match)]))
        }
        guard !hits.isEmpty else {throw SearchError.unavailable}
        return SearchPage(hits:WebHit.merge(hits))
    }
}
