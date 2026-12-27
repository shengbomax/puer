import Foundation

// Ranking uses fixed candidates only. OpenAlex identifiers in this fixture are synthetic.
// No test labels or candidate lists are consulted by the search client.
struct BenchTask:Decodable {
    struct Row:Decodable {let url,title,engine:String;let fork:Bool?}
    let partition,category,word,scope,task:String
    let targets,distractors:[Row]
    let order:[[Int]]
    static func tasks()throws->[BenchTask]{
        try JSONDecoder().decode([Self].self,from:Data(contentsOf:URL(fileURLWithPath:"Tests/Fixtures/Ranking.json")))
    }
}
@MainActor func rankChecks()throws {
    let tasks=try BenchTask.tasks()
    precondition(tasks.count==24)
    for group in ["development","held-out"] {
        let subset=tasks.filter{$0.partition==group}
        var wins=0
        for task in subset {
            let all=task.targets+task.distractors
            let success=task.order.allSatisfy{ order in
                let inputs:[WebHit]=order.map { pos in
                    let row=all[pos]
                    let source:SearchEngine=row.engine=="alex" ? .alex : row.engine=="github" ? .github : row.engine=="duck" ? .duck : .bing
                    let evidence=MatchEvidence(engine:source,term:task.word,level:NameMatch.compare(row.title,term:task.word))
                    var item=WebHit(title:row.title,snippet:"",url:URL(string:row.url)!,id:row.url,evidence:[evidence])
                    #if !BASELINE
                    item.trustedWork=source == .alex
                    item.isFork=row.fork ?? false
                    #endif
                    return item
                }
                let merged=SearchFocus().ranking(WebHit.merge(inputs))
                #if BASELINE
                let ranked=merged
                #else
                let ranked=ResearchRuntime.ranked(merged,task:task.task,terms:[task.word],scope:task.scope)
                #endif
                return task.targets.allSatisfy { goal in ranked.prefix(5).contains { $0.url.absoluteString==goal.url } }
            }
            if success {wins+=1} else {print("Ranking miss",group,task.word)}
        }
        print("Ranking",group,wins,"of",subset.count)
        #if !BASELINE
        precondition(wins>=10 && subset.count==12)
        #endif
    }
}

#if !BASELINE
func sourceChecks()throws{
    struct Fixture:Decodable{
        struct Limit:Decodable {let status,retryAfter:Int}
        let key,ok,empty,invalid:String
        let limited:Limit
    }
    let raw=try Data(contentsOf:URL(fileURLWithPath:"Tests/Fixtures/Sources.json"))
    let items=try JSONDecoder().decode([Fixture].self,from:raw)
    precondition(items.count==6)
    let works=(1...11).map{["id":"https://openalex.org/W\($0)","display_name":"Paper \($0)"]}
    let ten=try AcademicIndex.page(JSONSerialization.data(withJSONObject:["results":works]),term:"Paper")
    precondition(ten.hits.count==10 && ten.hits[8].title=="Paper 9")
    precondition(AcademicIndex.url("Paper",browser:false).absoluteString.contains("per_page=10"))
    precondition((try? AcademicIndex.page(Data(#"{"results":[{"id":"invalid"}]}"#.utf8),term:"Paper"))==nil)
    let req=SearchRequest(engine:.github,term:"Example",repositories:.keyword)
    precondition(req.query=="Example in:name is:public")
    print("OK ten academic candidates, malformed links and name-focused public repository plan")
    for item in items {
        let engine=SearchEngine.allCases.first{$0.key==item.key}!
        let ok=try engine.page(Data(item.ok.utf8),term:"Swift")
        let empty=try engine.page(Data(item.empty.utf8),term:"Swift")
        precondition(ok.hits.count==1 && empty.hits.isEmpty,engine.key)
        precondition((try? engine.page(Data(item.invalid.utf8),term:"Swift"))==nil)
        let response=HTTPURLResponse(url:engine.url("Swift"),statusCode:item.limited.status,httpVersion:nil,
                                     headerFields:["Retry-After":String(item.limited.retryAfter)])!
        do {try engine.checkResponse(response);preconditionFailure(engine.key)}
        catch SearchError.rate(let date) {precondition(date.timeIntervalSinceNow>43)}
        print("OK hit, empty, rate-limited, format change",engine.key)
    }
}
#endif
