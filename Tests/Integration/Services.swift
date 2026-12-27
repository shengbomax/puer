import Foundation
@main struct Probe {
    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--welcome") {checkFirstWindow();return}
        let args=CommandLine.arguments
        if args.count==2,args[1]=="--retest-public" {try await publicRetest();return}
        if args.count==2,args[1]=="--search-matrix" {try await searchMatrix();return}
        if args.count==3,["--google-once","--public-pages"].contains(args[1]) {
            try await publicCheck(args[1],folder:URL(fileURLWithPath:args[2]))
            return
        }
        if args.count>=3,args[1]=="--research" {
            try await researchChecks(URL(fileURLWithPath:args[2]),windows:args.count>3 ? URL(fileURLWithPath:args[3]):nil)
            return
        }
        if args.count==4,["--package","--published"].contains(args[1]) {
            try await checkPackage(URL(fileURLWithPath:args[2]),URL(fileURLWithPath:args[3]),online:args[1]=="--published")
            return
        }
        let port=Int(ProcessInfo.processInfo.environment["WUDENGCHA_TEST_PORT"]!)!
        let loopback="http://127.0.0.1:\(port)"
        let link=ServiceLink(enabled:true,origin:loopback,token:"")
        var connectors=ExtraSources()
        connectors.khoj=link
        connectors.monica=link
        connectors.monica.token="synthetic"
        connectors.vault="fictional"
        connectors.presidio=link
        precondition(connectors.valid)
        let key="Example A+B 测试"
        let model=SearchModel { req in
            let url=URL(string:"https://example.org/test")!
            return SearchPage(hits:[WebHit(title:"Synthetic Example",snippet:"Example excerpt",url:url,id:url.absoluteString,
                evidence:[MatchEvidence(engine:req.engine,term:req.term,level:.mention)])])
        }
        model.extras=connectors;model.engines=[.bing];model.input=key;model.direction="本机筛选描述，不应发送"
        model.details=LocalClues(country:"US",phone:"202-555-0143",region:"local-only-city",organization:"local-only-org")
        model.start()
        while model.running {try await Task.sleep(for:.milliseconds(30))}
        guard model.privateHits.count==2,model.hits.count==1,model.privateStatus[.khoj]=="1 条",model.privateStatus[.monica]=="1 条" else {
            print("private-source error",model.privateStatus); exit(12)
        }
        print("OK simultaneous Khoj and Monica lookups via loopback with synthetic data")
        let publicOnly=EvidenceSet(model.hits,incomplete:false)
        let redacted=try await PrivacyMask.apply(publicOnly,link:link,language:"en")
        precondition(redacted.items.count==1 && redacted.items[0].title=="【已遮盖】 Example")
        let prompt=redacted.prompt(goal:"")
        let csv=Report.csv(WebHit.batch(model.hits).rows)
        for hidden in ["example-private-contact","example-private-note","本机筛选描述","local-only-city","local-only-org","202-555-0143","Synthetic Example"] {
            precondition(!prompt.contains(hidden) && !csv.contains(hidden))
        }
        print("OK Presidio HTTP response applied before assembling cloud request, no private entries or notes")
        let failure=ServiceLink(enabled:true,origin:loopback+"/broken",token:"")
        let stopped=try? await PrivacyMask.apply(publicOnly,link:failure,language:"en")
        precondition(stopped==nil)
        print("OK analyzer outage aborts masking with no unmasked fallback")
        let simulated=AIConnection(kind:.api,service:.custom,baseURL:"https://example.org/v1",model:"example")
        let request=try CloudAPI.request(simulated,prompt:prompt,secret:"synthetic")
        guard let body=request.httpBody, let json=(try JSONSerialization.jsonObject(with:body)) as? [String:Any],
              let messages=json["messages"] as? [[String:String]],messages.first?["content"]==prompt,
              request.url?.absoluteString=="https://example.org/v1/chat/completions" else {exit(4)}
        print("OK mock API request constructed entirely in memory, no outbound call")
        model.engines=[]
        model.direction=""
        model.start()
        while model.running {try await Task.sleep(for:.milliseconds(30))}
        precondition(model.hits.isEmpty && model.privateHits.count==2 && model.submitted.isEmpty)
        model.home()
        precondition(model.privateHits.isEmpty && model.privateStatus.isEmpty)
        print("OK private-only search never uses public fetch, clears transient results on home")
    }
}
