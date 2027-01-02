import SwiftUI
import WebKit
import UniformTypeIdentifiers

@MainActor final class ResearchController:ObservableObject {
    @Published var presented=false
    @Published var alerts=0
    @Published var name=""
    @Published var problem=""
    var profileLocation:URL?
    weak var accounts:PuerAccounts?
    private var canResearch:Bool {
        !AccountBuild.active || (accounts?.member != nil && accounts?.research === self)
    }
    var accountTest:Bool {AccountBuild.active && CommandLine.arguments.contains("--verify-accounts")}
    var hasTemporaryProject:Bool {
        guard let info=try? runtime?.call("state") as? [String:Any] else {return false}
        return (info["id"] as? String ?? "").isEmpty && (info["sources"] as? Int ?? 0)>0
    }
    func applyAccountReview(_ evidence:[String:Any]) throws {
        guard canResearch,profileLocation != nil,model?.running != true,checker?.running != true else {
            throw AIError("请等当前检索或订阅检查完成后再复核。")
        }
        try service().call("accountReview",evidence)
        try updateInfo()
    }
    private var runtime:ResearchRuntime?
    private var checker:ProjectChecker?
    weak var model:SearchModel?
    weak var analysis:ReportSession?
    private var schedule:Task<Void,Never>?
    private weak var reader:PageReader?
    private var captured:WebHit?
    private var nav=""
    private var route=""
    private var generation:Task<String,Error>?
    private var cloud:CloudRun?
    private var cloudPlan:AIConnection?
    private var generationKey=""
    private var sessionClues=Set<String>()
    private var scholarTasks=[String:Task<[[String:Any]],Never>]()
    private var scholarID=""
    var scholarFixture:(([[String:String]]) async -> [[String:Any]])?
    var isQA:Bool {CommandLine.arguments.contains("--verify") || Bundle.main.bundleIdentifier=="top.shengbomax.puer.mac.qa"}
    init(runtime:ResearchRuntime?=nil){
        self.runtime=runtime
        if let runtime {checker=ProjectChecker(runtime)}
    }
    private func service()throws->ResearchRuntime{
        guard canResearch else {throw AIError("访客只能进行公开关键词检索。")}
        if let runtime{return runtime}
        let url=isQA ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("research-v3.sqlite"):ResearchStore.location
        let fresh=try ResearchRuntime(url:profileLocation ?? url)
        runtime=fresh
        checker=ProjectChecker(fresh)
        return fresh
    }
    func attach(model:SearchModel,analysis:ReportSession){
        self.model=model;self.analysis=analysis
        guard canResearch else {model.roundSink=nil;return}
        model.roundSink={ [weak self] round in
            guard let self else{return}
            do{
                rememberClues()
                try service().call("record",round)
            }catch{problem=error.localizedDescription}
        }
        if isQA || accountTest || schedule != nil {return}
        schedule=Task { [weak self] in
            while !Task.isCancelled {
                if let self {
                    do {
                        _=try service()
                        if !presented,checker?.running != true {
                            _=try await checker?.check()
                            try updateInfo()
                        }
                    }catch{if !Task.isCancelled{problem=error.localizedDescription}}
                }
                do{try await Task.sleep(for:.seconds(90))}catch{return}
            }
        }
    }
    private func rememberClues(){
        guard let model else{return}
        for details in [model.appliedDetails,model.details] {
            for value in [details.region,details.organization,details.avoid] where !value.isEmpty {sessionClues.insert(value)}
        }
    }
    private var maskingClues:[String] {
        let numbers=[model?.details,model?.appliedDetails].compactMap { value -> String? in
            guard let value,value.phoneConsent,!value.phone.isEmpty else{return nil}
            return value.phone
        }
        return Array(sessionClues)+numbers
    }
    private func updateInfo()throws{
        guard let data=try service().desktop("view") as? [String:Any] else{return}
        let rows=data["projects"] as? [[String:Any]] ?? []
        alerts=rows.reduce(0){$0+($1["alerts"] as? Int ?? 0)}
        if let current=data["summary"] as? [String:Any]{
            name=(current["id"] as? String ?? "").isEmpty ? "":current["name"] as? String ?? ""
        }
    }
    func open(_ page:String=""){
        do {
            _=try service()
            if model?.running==true{throw AIError("请先停止当前检索或等待来源返回。")}
            route=page;presented=true
        }catch{problem=error.localizedDescription}
    }
    func extract(_ page:PageReader,_ hit:WebHit,_ mode:String) {
        guard canResearch else{return}
        guard model?.running != true else {problem="请等待检索完成或先停止，再提取原文。";return}
        Task{
            do{
                let offset=page.navigationID
                let value=try await page.extract(mode,hit:hit)
                guard let model,model.active?.key==hit.key,page.navigationID==offset else {throw AIError("选中页面已经变化，请重新选取。")}
                let service=try service()
                if hit.browserOnly,let link=page.web.url?.absoluteString{
                    let row:[String:Any]=["url":link,"title":page.web.title ?? page.url.host ?? "公开网页","engine":"google","word":hit.matchedTerms.first ?? ""]
                    try service.call("record",["words":hit.matchedTerms,"rows":[row]])
                }
                try service.call("capture",value)
                reader=page;captured=hit;nav=offset
                open()
            }catch{problem=error.localizedDescription}
        }
    }
    func dismiss(){
        cancelPersonal(clear:true)
        stopScholar()
        stopAI()
        reader=nil;captured=nil;nav=""
        _=try? runtime?.call("dismiss")
        try? updateInfo()
    }
    func stopAI(){
        generation?.cancel();generation=nil
        cloud?.cancel();cloud=nil;cloudPlan=nil;generationKey=""
    }
    func stop(){cancelPersonal(clear:true);schedule?.cancel();schedule=nil;stopAI();stopScholar()}
    private func stopScholar(){
        scholarID=""
        for task in scholarTasks.values {task.cancel()}
        scholarTasks.removeAll()
        _=try? runtime?.call("scholarClear")
    }
    private func scholarStep(_ action:String,_ data:[String:Any],_ service:ResearchRuntime)async throws->Any{
        if action=="scholarBegin"{
            stopScholar()
            if isQA && scholarFixture==nil {throw AIError("离线自检不访问学术来源。")}
            scholarID=UUID().uuidString
            return try service.call("scholarBegin",["token":scholarID,"query":data["query"] as? String ?? ""])
        }
        guard let token=data["token"] as? String,!token.isEmpty,token==scholarID else{throw AIError("本次检索已停止。")}
        if action=="scholarStop"{
            for task in scholarTasks.values {task.cancel()}
            scholarTasks.removeAll()
            return try service.call("scholarSnapshot",["token":token,"stop":true])
        }
        guard let engine=data["engine"] as? String,scholarTasks[engine]==nil else{throw AIError("来源正在检索。")}
        guard let request=try service.call("scholarTake",data) as? [String:String] else{
            return try service.call("scholarSnapshot",["token":token])
        }
        let qa=isQA,fixture=scholarFixture
        let task=Task { () -> [[String:Any]] in
            if qa {return await fixture?([request]) ?? []}
            return await ScholarIndex.search([request])
        }
        scholarTasks[engine]=task
        let responses=await task.value
        guard token==scholarID,!task.isCancelled else{throw AIError("本次检索已停止。")}
        scholarTasks[engine]=nil
        let response=responses.first{$0["engine"] as? String==engine} ?? ["engine":engine,"error":"未收到响应"]
        return try service.call("scholarOne",["token":token,"response":response])
    }
    private func files(_ op:String,_ data:[String:Any],_ service:ResearchRuntime)async throws->Any{
        if op=="pickFile" {
            let picker=NSOpenPanel()
            picker.allowedContentTypes=[.json,.commaSeparatedText]
            picker.allowsMultipleSelection=false
            picker.message="选择一个项目文件或旧版 CSV。预览后再决定是否导入。"
            guard await picker.begin() == .OK,let path=picker.url else{return NSNull()}
            let size=try path.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max
            guard size<=24_000_000,let raw=String(data:try Data(contentsOf:path),encoding:.utf8) else{throw AIError("请使用不超过 24 MB 的 UTF-8 文件。")}
            return try service.call("loadFile",["csv":path.pathExtension.lowercased()=="csv","text":raw])
        }
        let word=op=="exportWord"
        let picker=NSSavePanel(),ext=word ? "docx":"json"
        picker.allowedContentTypes=[UTType(filenameExtension:ext) ?? .data]
        picker.nameFieldStringValue="普尔查"+(word ? "核对报告":"研究项目")+"."+ext
        picker.message=word ? "导出已核对的内容和本机来源。":"项目文件含摘录、备注、订阅和报告，请妥善保管。"
        guard await picker.begin() == .OK,let path=picker.url else{return false}
        guard path.pathExtension.lowercased()==ext else {throw AIError("请保留文件扩展名。")}
        if word {
            guard let out=try service.call("word",data) as? [String:Any],let parts=out["parts"] as? [String:String],
                  let revision=out["revision"] as? Int,data["revision"] as? Int==revision else {throw AIError("项目已有变化，请重新预览报告。")}
            try ReportDocument.saveParts(parts,at:path)
            try service.call("archive",data)
        }else if let text=try service.call("json") as? String {
            try Data(text.utf8).write(to:path,options:.atomic)
        }else{throw AIError("无法导出当前项目。")}
        return true
    }
    private func ai(_ action:String,_ data:[String:Any],_ service:ResearchRuntime)async throws->Any{
        guard let analysis,let model,!analysis.busy,analysis.known(analysis.config) else{throw AIError("请先在检索页连接并选择云端 AI。")}
        let plan=analysis.config.normalized
        if action=="prepareAI" {
            stopAI();rememberClues()
            let key=UUID().uuidString
            cloudPlan=plan;generationKey=key
            let privacy=model.extras.presidio
            if privacy.enabled && data["presidio"] as? Bool != true {throw AIError("脱敏服务发生变化，请重新预览。")}
            guard let texts=try service.call("mask",["ids":data["ids"] as? [String] ?? [],"clues":maskingClues,"provider":key]) as? [String] else{throw AIError("未能读取选段。")}
            let clean:[String]
            do{clean=try await PrivacyMask.selected(texts,link:privacy,language:model.extras.language)}
            catch{throw AIError("脱敏失败，未发送给 AI，仍可手动核对。")}
            guard generationKey==key,plan==analysis.config.normalized else{throw AIError("连接已切换，请重新预览。")}
            return try service.call("ready",["texts":clean,"clues":maskingClues,"provider":key,"label":plan.destination])
        }
        guard cloudPlan==plan,generation==nil,data["confirmed"] as? Bool==true else {throw AIError("请重新检查发送内容。")}
        let key=generationKey
        guard let prompt=try service.call("send",["provider":key,"confirmed":true]) as? String else{throw AIError("请重新授权本次发送。")}
        let runner=CloudRun(),secret=analysis.key(for:plan)
        cloud=runner
        let job=Task {try await runner.generate(plan,prompt:prompt,secret:secret)}
        generation=job
        defer{if generationKey==key{stopAI()}}
        let answer=try await job.value
        guard generationKey==key,plan==analysis.config.normalized,analysis.known(plan) else{throw AIError("已取消或已切换服务。")}
        return try service.call("answer",["answer":answer,"provider":key])
    }
    // The renderer passes a session id and choices. It cannot specify the
    // address to look up, the AI prompt, or the document parts to write.
    private var personalID=""
    private var personalRun=""
    private var addressReceipt=""
    private var writingReceipt=""
    func endPrivateSession() {
        cancelPersonal(clear:true)
        if route=="identity" {presented=false}
    }
    private func checkedResult(_ result:Any, sid:String, kind:String, receiptID:String)async throws->Any {
        guard AccountBuild.active else{return result}
        let phone=kind=="matched"
        guard let accounts,let view=result as? [String:Any],
              let row=view[phone ? "num":"exit"] as? [String:Any],let masked=row["masked"] as? String,
              !receiptID.isEmpty,personalID==sid else {
            cancelPersonal(clear:true)
            throw AIError(AccountBuild.cloud ? "未能保存云端查询备案，请重试。":"未能保存本机查询备案，请重试。")
        }
        let type=phone ? "phone":(row["version"] as? Int==6 ? "ipv6":"ipv4")
        writingReceipt=receiptID
        defer {if writingReceipt==receiptID {writingReceipt=""}}
        do {
            try await accounts.authorizePersonal(self,receipt:[
                "id":receiptID,"kind":type,"masked":masked,"outcome":kind
            ])
        } catch {
            if personalID==sid {cancelPersonal(clear:true)}
            throw AIError(AccountBuild.cloud ? "云端未确认备案，已清空查询结果。请检查登录和网络后重试。":"未能保存本机查询备案，结果已清空。请检查登录和存储后重试。")
        }
        guard personalID==sid else{throw AIError("本次查询已清空。")}
        if kind=="detected" {addressReceipt=receiptID}
        return result
    }
    private var personalIP:Task<String,Error>?
    private var personalGeo:Task<[String:Any],Error>?
    var personalFixture:((String,String) async throws -> String)?
    private func cancelPersonal(clear:Bool){
        guard !personalID.isEmpty else{return}
        personalIP?.cancel();personalIP=nil;personalGeo?.cancel();personalGeo=nil;personalRun=""
        stopAI()
        _=try? runtime?.call(clear ? "personalClear":"personalCancel",["sid":personalID])
        if clear{personalID="";addressReceipt=""}
    }
    private func personal(_ action:String,_ data:[String:Any],_ service:ResearchRuntime)async throws->Any{
        if AccountBuild.active && !["personalClear","personalCancel"].contains(action) {
            guard let accounts,writingReceipt.isEmpty else {throw AIError("请稍候再试。")}
            if action=="personalOpen" {
                guard data["consent"] as? Bool==true,data["acknowledgeRecord"] as? Bool==true else {
                    throw AIError(AccountBuild.cloud ? "请先同意仅查询本人信息和云端脱敏备案。":"请先同意仅查询本人信息和本机脱敏备案。")
                }
            }
            try await accounts.authorizePersonal(self)
            guard canResearch,writingReceipt.isEmpty else {throw AIError("本次查询已清空。")}
        }
        if action=="personalOpen" {
            guard data["consent"] as? Bool==true else{throw AIError("请先阅读并确认免责声明。")}
            cancelPersonal(clear:true)
            personalID=UUID().uuidString
            return try service.call(action,["sid":personalID,"consent":true])
        }
        guard let sid=data["sid"] as? String,!sid.isEmpty,sid==personalID else{throw AIError("本次查询已清空。")}
        let base:[String:Any]=["sid":sid]
        switch action {
        case "personalClear","personalCancel":cancelPersonal(clear:action=="personalClear");return true
        case "personalPhone":
            stopAI()
            let number=data["number"] as? String ?? ""
            let result=try service.call(action,["sid":sid,"number":number,"region":data["region"] as? String ?? ""])
            if number.isEmpty {return result}
            return try await checkedResult(result,sid:sid,kind:"matched",receiptID:UUID().uuidString)
        case "personalReveal","personalState":return try service.call(action,base)
        case "personalMine","personalAnalyse":
            let fixture=(isQA || accountTest) ? personalFixture:nil
            guard data["confirmed"] as? Bool==true,(!(isQA || accountTest) || fixture != nil),
                  personalIP==nil,personalGeo==nil else{throw AIError("请先确认本次 IP 查询。")}
            stopAI()
            let run=UUID().uuidString
            personalRun=run
            var input:[String:Any]=["sid":sid,"run":run,"confirmed":true]
            defer{if personalRun==run{personalIP=nil;personalGeo=nil;personalRun=""}}
            if action=="personalMine" {
                addressReceipt=""
                try service.call("personalStart",input)
                let job=Task {
                    if let fixture{return try await fixture("mine","")}
                    return try await WorkbenchDiagnostics.check()
                }
                personalIP=job
                input["address"]=try await job.value
                guard !job.isCancelled,personalID==sid,personalRun==run else{throw AIError("检测已取消。")}
                let value=try service.call("personalFound",input)
                return try await checkedResult(value,sid:sid,kind:"detected",receiptID:run)
            }
            guard let address=try service.call("personalTarget",input) as? String,WorkbenchDiagnostics.valid(address)
                else{throw AIError("请先获取本次出口。")}
            let job=Task { () throws -> [String:Any] in
                if let fixture{
                    let json=try await fixture("lookup",address)
                    return (try JSONSerialization.jsonObject(with:Data(json.utf8)) as? [String:Any]) ?? [:]
                }
                return try await WorkbenchDiagnostics.lookup(address)
            }
            personalGeo=job
            input["result"]=try await job.value
            guard !job.isCancelled,personalID==sid,personalRun==run else{throw AIError("分析已取消。")}
            let value=try service.call("personalMatched",input)
            return try await checkedResult(value,sid:sid,kind:"analysed",receiptID:addressReceipt)
        case "personalPreview","personalSend":
            let fixture=(isQA || accountTest) ? personalFixture:nil
            let plan=analysis?.config.normalized
            if fixture==nil {
                guard !isQA,!accountTest,let analysis,let plan,!analysis.busy,analysis.known(plan) else{throw AIError("请先在首页接入并选中 AI。")}
            }
            let label=fixture==nil ? (plan?.destination ?? ""):"本机模拟 AI"
            if action=="personalPreview" {
                stopAI()
                generationKey=UUID().uuidString;cloudPlan=plan
                return try service.call(action,["sid":sid,"key":generationKey,"rev":data["rev"] as? Int ?? -1,"provider":label])
            }
            let key=generationKey
            guard !key.isEmpty,data["key"] as? String==key,data["confirmed"] as? Bool==true,
                  cloudPlan==plan,generation==nil else{throw AIError("请重新预览并确认本次发送。")}
            var input:[String:Any]=["sid":sid,"key":key,"confirmed":true,"provider":label]
            guard let prompt=try service.call(action,input) as? String else{throw AIError("请先预览本次发送内容。")}
            let runner=CloudRun()
            cloud=runner
            let job=Task { () throws -> String in
                if let fixture{return try await fixture("ai",prompt)}
                guard let analysis,let plan else{throw AIError("请检查 AI 连接。")}
                return try await runner.generate(plan,prompt:prompt,secret:analysis.key(for:plan))
            }
            generation=job
            defer{if generationKey==key{stopAI()}}
            do{input["answer"]=try await job.value}
            catch{throw AIError("AI 服务暂时不可用。已保留本机结果，可稍后重新预览。")}
            guard !job.isCancelled,sid==personalID,generationKey==key,plan==analysis?.config.normalized,
                  fixture != nil || (plan.map{analysis?.known($0)==true} ?? false) else{throw AIError("已取消或已切换服务。")}
            return try service.call("personalAnswer",input)
        case "personalExport":
            guard !isQA else{throw AIError("自检不打开文件对话框。")}
            let picker=NSSavePanel()
            picker.allowedContentTypes=[UTType(filenameExtension:"docx") ?? .data]
            picker.nameFieldStringValue="普尔查个人隐私查询报告.docx"
            picker.message="仅保存遮盖后的报告。导出文件包含大致区域等信息，请妥善保管。"
            guard await picker.begin() == .OK,let path=picker.url else{return false}
            guard path.pathExtension.lowercased()=="docx",sid==personalID,
                  let doc=try service.call("personalWord",data) as? [String:Any],
                  let parts=doc["parts"] as? [String:String] else{throw AIError("报告已变化，请重新生成。")}
            try ReportDocument.saveParts(parts,at:path)
            return true
        default:throw AIError("不支持此项隐私操作。")
        }
    }
    func act(_ action:String,_ data:[String:Any])async throws->Any {
        let service=try service()
        if action.hasPrefix("personal"){return try await personal(action,data,service)}
        switch action{
        case "language":
            guard AccountBuild.active,let value=data["code"] as? String,["zh","en"].contains(value) else {
                throw AIError("无法切换语言。")
            }
            AppLanguage.current.set(value)
            return true
        case "view":
            var view=try service.desktop("view") as? [String:Any] ?? [:]
            view["route"]=route
            if AccountBuild.active {view["localPreview"]=AccountBuild.local;view["recordLookups"]=true;view["cloudAccounts"]=AccountBuild.cloud}
            if data["directory"] as? Bool == true {view["directory"]=Index.rows("Maigret")}
            view["codes"]=Dictionary(uniqueKeysWithValues:CallingCode.list.map{($0.id,$0.code)})
            if let analysis,analysis.known(analysis.config) {view["provider"]=analysis.config.destination}
            if isQA && personalFixture != nil {view["provider"]="本机模拟 AI"}
            if let link=model?.extras.presidio,link.enabled{view["presidio"]=link.address?.host ?? "已配置的服务"}
            return view
        case "connections":return try service.call(action)
        case "runtimeStats":return WorkbenchDiagnostics.stats()
        case "exit":cancelPersonal(clear:true);stopScholar();presented=false;return true
        case "scholarBegin","scholarOne","scholarStop":return try await scholarStep(action,data,service)
        case "scholarCancel":stopScholar();return true
        case "scholarAdd":return try service.call(action,data)
        case "scholarOpen":
            guard let text=try service.call("scholarLink",data) as? String,
                  let url=URL(string:text),PreviewURL.permits(url),["doi.org","openalex.org"].contains(url.host ?? "") else {
                throw AIError("未找到可靠的文献链接。")
            }
            if !isQA && !NSWorkspace.shared.open(url){throw AIError("无法打开默认浏览器。")}
            return true
        case "pickFile","exportJSON","exportWord":return try await files(action,data,service)
        case "prepareAI","sendAI":return try await ai(action,data,service)
        case "stopAI":stopAI();return true
        case "checkNow":
            guard !isQA,let id=data["id"] as? String,!id.isEmpty,let checker else{throw AIError("当前无法发起该检查。")}
            return try await checker.check(id)
        case "external","revisit":
            guard let id=data["id"] as? String,let view=try service.desktop("view") as? [String:Any],
                  let p=view["project"] as? [String:Any],let rows=p["sources"] as? [[String:Any]],
                  let s=rows.first(where:{$0["id"] as? String==id}),let text=s["url"] as? String,
                  let url=URL(string:text),PreviewURL.permits(url) else{throw AIError("未找到可用的网址。")}
            if action=="revisit" {
                guard s["origin"] as? String=="public",let model else {throw AIError("请重新检索公开材料。")}
                model.revisit(s,url:url)
                presented=false
            }else if !isQA {NSWorkspace.shared.open(url)}
            return true
        case "keep":
            guard let reader,let captured,model?.active?.key==captured.key else{throw AIError("请重新打开原网页选取。")}
            var d=data
            d["guard"]=reader.guardData(captured,nav:nav)
            return try service.call("keep",d)
        default:return try service.desktop(action,data)
        }
    }
}

struct ResearchSurface:NSViewRepresentable {
    let controller:ResearchController
    @MainActor final class Bridge:NSObject,WKScriptMessageHandlerWithReply,WKNavigationDelegate,WKUIDelegate{
        let controller:ResearchController
        let entry=Bundle.main.url(forResource:"Research",withExtension:"html")
        init(_ controller:ResearchController){self.controller=controller}
        func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage,
                                   replyHandler:@escaping (Any?, String?)->Void) {
            guard let entry,message.frameInfo.isMainFrame,message.name=="studio",message.webView?.url?.standardizedFileURL==entry.standardizedFileURL,
                  let req=message.body as? [String:Any],let action=req["action"] as? String else {
                replyHandler(nil,"只能从本机工作台操作项目。");return
            }
            Task { @MainActor in
                do {
                    let result=try await controller.act(action,req["data"] as? [String:Any] ?? [:])
                    replyHandler(try ResearchRuntime.encode(["ok":true,"value":result]),nil)
                }catch{
                    let text=(error as? AIError)?.message ?? "操作未完成，已保留项目内容。"
                    replyHandler(["ok":false,"error":text],nil)
                }
            }
        }
        func webView(_ webView:WKWebView,runOpenPanelWith parameters:WKOpenPanelParameters,initiatedByFrame frame:WKFrameInfo,
                     completionHandler:@escaping ([URL]?)->Void){
            guard let entry,frame.isMainFrame,webView.url?.standardizedFileURL==entry.standardizedFileURL,
                  !parameters.allowsMultipleSelection,let window=webView.window else{completionHandler(nil);return}
            let panel=NSOpenPanel()
            panel.canChooseDirectories=false
            panel.allowsMultipleSelection=false
            panel.allowedContentTypes=[.plainText,.commaSeparatedText,.json]+["jsonl","ndjson"].compactMap{UTType(filenameExtension:$0)}
            panel.message="选择本人资料（TXT、CSV）或本人报告（CSV、JSON、JSONL、NDJSON）。仅在本机读取 UTF-8 文件，最大 1 MB。"
            panel.beginSheetModal(for:window){result in
                guard result == .OK,let file=panel.url,["txt","csv","json","jsonl","ndjson"].contains(file.pathExtension.lowercased()),
                      let flags=try? file.resourceValues(forKeys:[.isRegularFileKey]),flags.isRegularFile==true else {
                    completionHandler(nil);return
                }
                completionHandler([file])
            }
        }
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void) {
            guard let entry,action.targetFrame?.isMainFrame==true,action.request.url?.standardizedFileURL==entry.standardizedFileURL else{decisionHandler(.cancel);return}
            decisionHandler(.allow)
        }
    }
    func makeCoordinator()->Bridge{Bridge(controller)}
    func makeNSView(context:Context)->WKWebView{
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        AccountBuild.localize(config,"Study")
        config.userContentController.addScriptMessageHandler(context.coordinator,contentWorld:.page,name:"studio")
        let view=WKWebView(frame:.zero,configuration:config)
        view.navigationDelegate=context.coordinator;view.uiDelegate=context.coordinator
        view.setAccessibilityLabel("研究项目与原文核对")
        if let entry=context.coordinator.entry {
            view.loadFileURL(entry,allowingReadAccessTo:entry.deletingLastPathComponent())
        }
        return view
    }
    func updateNSView(_ view:WKWebView,context:Context){}
    static func dismantleNSView(_ view:WKWebView,coordinator:Bridge){
        view.configuration.userContentController.removeScriptMessageHandler(forName:"studio",contentWorld:.page)
        view.navigationDelegate=nil;view.uiDelegate=nil;view.stopLoading()
    }
}
