import AppKit
import WebKit
import Foundation
import SQLite3

/// Isolated end-to-end check. Only synthetic identities, an anonymous scratch directory
/// and the offline example repository are used. Never print web content or secrets.
@MainActor func verifyAccountWindow(_ owner:Delegate, directory:URL) async {
    guard AccountBuild.enabled,let app=owner.accounts,
          directory.lastPathComponent.hasPrefix("PuerAccountQA-") else {exit(21)}
    var stage="startup"
    func wait(_ label:String,_ predicate:()async throws->Bool) async throws {
        stage=label
        for _ in 0..<180 {
            if (try? await predicate()) == true {return}
            try await Task.sleep(for:.milliseconds(50))
        }
        throw AIError("timed out")
    }
    func check(_ label:String,_ predicate:Bool)throws {
        stage=label
        if !predicate {throw AIError("failed")}
        print("OK",label)
    }
    func web(_ label:String,_ test:String="true") async throws -> WKWebView {
        try await wait(label) {
            guard let v=app.openScreen else {return false}
            let js="document.body?.dataset.ready==='true' && !document.querySelector('[aria-busy=true]') && Boolean("+test+")"
            return try await v.evaluateJavaScript(js) as? Bool == true
        }
        guard let v=app.openScreen else {throw AIError("missing window")}
        return v
    }
    func snap(_ v:WKWebView,_ name:String) async throws {
        try await Task.sleep(for:.milliseconds(140))
        let image=try await v.takeSnapshot(configuration:nil)
        let png=NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
        try png.write(to:directory.appendingPathComponent(name+".png"))
    }
    func run(_ label:String,_ script:String,_ args:[String:Any]=[:]) async throws {
        let v=try await web(label)
        _=try await v.callAsyncJavaScript(script+";return true",arguments:args,in:nil,contentWorld:.page)
    }
    func click(_ a:String)async throws {
        try await run("click "+a,"document.querySelector('[data-action=\""+a+"\"]').click()")
    }
    func enter(_ email:String,_ password:String,create:Bool=true)async throws {
        if create {
            try await click("register")
            try await run("request local mail","document.getElementById('email').value=email;document.querySelector('[data-action=send-code]').click()",["email":email])
            _=try await web("mailbox available","!document.getElementById('mailbox').hidden")
            try await click("read-code")
            _=try await web("verification inserted","document.getElementById('code').value.length===6")
        }
        try await run("submit account","""
            document.getElementById('email').value=email
            document.getElementById('password').value=secret
            if(document.getElementById('repeat')) document.getElementById('repeat').value=secret
            document.querySelector('#authForm button[type=submit]').click()
            """,["email":email,"secret":password])
        try await wait("native workspace after authentication") {app.member != nil && app.research != nil && owner.model.accountLabel==email && owner.available}
        try check("Signed in to an isolated project store",app.projects.path.hasPrefix(directory.path+"/Projects/"))
    }
    func openAccount(_ path:String="watches")async throws {
        app.present(path)
        _=try await web("account center","document.querySelector('.account') && document.querySelector('[aria-current=page]').dataset.action==='"+path+"'")
    }
    func logout()async throws {
        try await click("logout")
        try await run("confirm sign out","document.querySelector('#dialogForm [type=submit]').click()")
        try await wait("sign out") {app.signingIn && app.member==nil}
        _=try await web("sign-in page after logout","document.getElementById('authForm')")
    }
    func submitDialog(_ label:String,_ values:[String:String]=[:],confirm:Bool=false)async throws {
        try await run(label,"""
            for (const [key,value] of Object.entries(values)) document.getElementById(key).value=value
            if(agreed) document.getElementById('confirm').click()
            document.querySelector('#dialogForm [type=submit]').click()
            """,["values":values,"agreed":confirm])
    }
    func checkSecurity(_ email:String,_ pass:String,project:URL)async throws {
        let replacement=UUID().uuidString, fresh=UUID().uuidString
        try await click("security")
        _=try await web("account controls","document.querySelector('[data-action=change-password]')")
        try await click("change-password")
        try await submitDialog("confirm both passwords",["current":pass,"password":replacement,"repeat":fresh])
        _=try await web("mismatched confirmation","document.querySelector('dialog .error').textContent.includes('不一致')")
        try await submitDialog("save password",["current":pass,"password":replacement,"repeat":replacement])
        _=try await web("password changed","!document.querySelector('dialog').open && document.getElementById('notice').textContent.includes('已修改')")
        try await click("recovery")
        try await submitDialog("old password",["current":pass])
        _=try await web("previous password refused","document.querySelector('dialog .error').textContent.includes('不正确')")
        print("OK Password confirmation, rotation and refusal of previous password")
        try await submitDialog("create recovery code",["current":replacement])
        let recovery=try await web("recovery created","document.querySelector('dialog code')")
        guard let key=try await recovery.evaluateJavaScript("document.querySelector('dialog code').textContent") as? String,
              key.count>30 else {throw AIError("missing recovery code")}
        try await click("dismiss")
        _=try await web("recovery not displayed twice","!document.querySelector('code')")
        try await logout()
        app.stop()
        app.showLogin()
        _=try await web("private service restarted","document.getElementById('authForm')")
        func reset(_ next:String) async throws {
            try await click("reset")
            try await run("submit recovery","""
                document.getElementById('email').value=email
                document.getElementById('recovery').value=proof
                document.getElementById('password').value=secret
                document.getElementById('repeat').value=secret
                document.querySelector('#authForm [type=submit]').click()
                """,["email":email,"secret":next,"proof":key])
        }
        try await reset(fresh)
        _=try await web("recovery reset","document.querySelector('[data-action=register]')")
        try await reset(UUID().uuidString)
        _=try await web("replay refused","document.querySelector('.error').textContent.includes('已使用')")
        try await click("login")
        try await enter(email,fresh,create:false)
        let restored=try await app.research?.act("view",[:]) as? [String:Any]
        try check("One-time recovery preserved account, projects and access after service restart",
                  app.projects==project && (restored?["projects"] as? [Any])?.count==1)
        try await openAccount("security")
        try await click("close-account")
        try await submitDialog("unconfirmed test deletion",["current":fresh])
        _=try await web("checkbox required","document.querySelector('dialog .error').textContent.includes('勾选')")
        try await submitDialog("verified synthetic deletion",["current":fresh],confirm:true)
        try await wait("deleted QA profile"){app.signingIn && app.member==nil}
        _=try await web("new sign in","document.getElementById('authForm')")
        try await enter(email,UUID().uuidString)
        let empty=try await app.research?.act("view",[:]) as? [String:Any]
        try check("Re-registration isolates retained local files from the deleted test account",
            app.projects != project && (empty?["projects"] as? [Any])?.isEmpty==true && FileManager.default.fileExists(atPath:project.path))
        try await openAccount()
        _=try await web("new account cannot see the old inbox","document.querySelector('[data-action=example]')")
        try await logout()
    }
    func find(_ v:NSView?) -> WKWebView? {
        if let w=v as? WKWebView {return w}
        for child in v?.subviews ?? [] {if let w=find(child){return w}}
        return nil
    }
    func nativeShot(_ name:String) async throws {
        try await Task.sleep(for:.milliseconds(300))
        guard let home=owner.window.contentView,let rep=home.bitmapImageRepForCachingDisplay(in:home.bounds) else {throw AIError("capture")}
        home.layoutSubtreeIfNeeded()
        home.cacheDisplay(in:home.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])?.write(to:directory.appendingPathComponent(name+".png"))
    }
    func guestLimits(_ current:PuerAccounts)async throws {
        guard let research=current.research,let model=research.model else{throw AIError("missing search")}
        try check("Only public keyword search is available",model.guestOnly && model.roundSink==nil && owner.model.guestOnly)
        for query in ["+1 202-555-0123","８.８.８.８","2606:4700:4700::1111","[2001:db8::1]","我的 IP","https://api64.ipify.org","%38.8.8.8","call 555-0123","my ip","8。8。8。8","138 0000 0000","phone lookup","IP 地址 查询","查手机号","what is my IPv6","IP 归属地","010－12345678","１·３·８·００００·００００"] {
            model.input=query
            guard !model.valid && model.requests.isEmpty else {throw AIError("guest filter")}
        }
        model.input="open source"
        model.alias="8.8.8.8"
        try check("Disallowed related term rejected",!model.valid && model.requests.isEmpty)
        model.alias=""
        try check("Ordinary guest keyword works",model.valid && !model.requests.isEmpty)
        let local=SearchModel { request in
            guard request.term=="open source" && request.engine == .bing else {throw AIError("unexpected request")}
            let feed=Data("<rss><channel><item><title>open source</title><link>https://example.org/opensource/</link></item></channel></rss>".utf8)
            return try SearchEngine.bing.page(feed,term:request.term)
        }
        local.guestOnly=true
        local.engines=[.bing]
        local.input="open source"
        local.start()
        try await wait("guest search response"){!local.running}
        try check("Guest sees public results without a project",local.hits.count==1 && local.hits.first?.url.host=="example.org" && local.privateHits.isEmpty && local.roundSink==nil)
        local.input="8.8.8.8"
        local.start()
        try check("Restricted input never replaces the previous public search",!local.running && local.submittedTerms==["open source"])
        model.input=""
        owner.newList();owner.pasteLinks();owner.search();owner.model.example()
        try check("Guest menu, paste and local lists denied",owner.model.web && !owner.model.paste && owner.model.rows.isEmpty)
        for op in ["personalOpen","personalMine","personalPhone","personalAnalyse","personalReveal","view","scholarBegin","pickFile","prepareAI"] {
            var denied=false
            do {_=try await research.act(op,["consent":true,"acknowledgeRecord":true,"confirmed":true])}
            catch {denied=true}
            guard denied else{throw AIError("unexpected access")}
        }
        try check("Guest bridge rejected private operations without creating a project store",
                  !FileManager.default.fileExists(atPath:current.projects.path))
        try await nativeShot("guest")
    }
    func workspaceLanguages() async throws {
        guard let controller=app.research,controller.accountTest,app.member != nil else {throw AIError("missing fixture")}
        controller.open("sources")
        try await wait("workspace opened") {
            guard let v=find(owner.window.attachedSheet?.contentView) else{return false}
            return try await v.evaluateJavaScript("document.body?.dataset.ready==='true' && document.documentElement.lang==='en'") as? Bool==true
        }
        let v=find(owner.window.attachedSheet?.contentView)!
        for page in ["sources","relations","claims","subscriptions","privacy","scholar"] {
            _=try await v.evaluateJavaScript("document.querySelector('#tabs [data-id=\""+page+"\"]').click();true")
            try await wait("select "+page) {
                try await v.evaluateJavaScript("document.querySelector('#tabs .on')?.dataset.id==='\(page)'") as? Bool==true
            }
            try await snap(v,page+"-en")
            let untranslated=try await v.evaluateJavaScript(#"""
                (()=>{
                  const root=document.body.cloneNode(true)
                  root.querySelectorAll('[translate=no],[data-language],textarea,pre,code,option,script,[hidden]').forEach(el=>el.remove())
                  return root.innerText.split(/[\r\n]/).filter(s=>/[\u4e00-\u9fff]/u.test(s)).join(' ').replace(/[^\u4e00-\u9fff ]/gu,'').trim().slice(0,160)
                })()
                """#) as? String ?? ""
            try check("English interface on "+page,untranslated.isEmpty)
            let fits=try await v.evaluateJavaScript("document.querySelector('header').scrollWidth<=document.documentElement.clientWidth+2") as? Bool==true
            try check("Workspace tab "+page+" fits",fits)
            if page=="privacy" {
                let stable=try await v.evaluateJavaScript("""
                  (()=>{
                    const form=document.querySelector('#privacyPhone')
                    const region=document.querySelector('#privacyCountry')
                    const preview=document.createElement('div')
                    preview.innerHTML='<span translate="no">研究项目</span><textarea>隐私保护协议</textarea>'
                    document.body.append(preview)
                    region.value='US'
                    form.value='2025550123'
                    window.PuerLocale.select('zh')
                    const a=region.value==='US' && region.selectedOptions[0].textContent.includes('美国')
                    window.PuerLocale.select('en')
                    const b=region.value==='US' && region.selectedOptions[0].textContent.includes('United States') &&
                      form.value==='2025550123' && preview.firstChild.textContent==='研究项目' && preview.lastChild.value==='隐私保护协议' &&
                      document.querySelector('#accountFilter').options[2].value==='待核对'
                    preview.remove()
                    return a&&b
                  })()
                """) as? Bool==true
                try check("Switching languages preserves typed content, region and filter values",stable)
            }
        }
        _=try await v.evaluateJavaScript("document.querySelector('[data-do=exit]').click();true")
        try await wait("closed translated workspace"){owner.available && !controller.presented}
    }
    func auditTest()async throws {
        stage="offline personal lookup fixtures"
        guard let controller=app.research,let uid=app.member,controller.accountTest else {throw AIError("missing test")}
        controller.personalFixture={operation,_ in
            if operation=="mine" {return "8.8.4.4"}
            return #"{"success":true,"ip":"8.8.4.4","country":"United States","country_code":"US","city":"Example City","connection":{"asn":15169,"isp":"Example Provider"},"timezone":{"id":"America/Chicago"}}"#
        }
        var denied=false
        do {_=try await controller.act("personalOpen",["consent":true])}catch{denied=true}
        try check("Consent explicitly includes local receipt",denied)
        controller.open("identity")
        try await wait("personal lookup UI") {
            guard let view=find(owner.window.attachedSheet?.contentView) else{return false}
            return try await view.evaluateJavaScript("!!(document.querySelector('#piConsent') && document.querySelector('#piRecord') && document.querySelector('#piFields').disabled)") as? Bool==true
        }
        let v=find(owner.window.attachedSheet?.contentView)!
        try await snap(v,"consent")
        _=try await v.evaluateJavaScript("document.querySelector('#langToggle').click();true")
        try await wait("study language switch") {try await v.evaluateJavaScript("document.documentElement.lang==='en'") as? Bool==true}
        try await snap(v,"consent-en")
        _=try await v.evaluateJavaScript("document.querySelector('#piConsent').click();true")
        try await wait("consent confirmed") {try await v.evaluateJavaScript("!document.querySelector('#piFields').disabled") as? Bool==true}
        _=try await v.evaluateJavaScript("""
            document.querySelector('#piRegion').value='US'
            document.querySelector('#piPhone').value='+1 202-555-0123'
            document.querySelector('#piPhone').dispatchEvent(new Event('input'))
            document.querySelector('#piRun').click()
            true
            """)
        try await wait("phone and IP lookup finished") {
            try await v.evaluateJavaScript("document.getElementById('piBody').innerText.includes('Example City') && !document.querySelector('#piFields').disabled") as? Bool==true
        }
        try await snap(v,"report-en")
        _=try await v.evaluateJavaScript("document.querySelector('#langToggle').click();true")
        try await wait("study language restored") {try await v.evaluateJavaScript("document.documentElement.lang==='zh-CN'") as? Bool==true}
        _=try await v.evaluateJavaScript("document.querySelector('#piClear').click();document.querySelector('[data-do=exit]').click();true")
        do {try await wait("identity closed") {owner.available && controller.presented==false}}
        catch {
            let diag=try? await v.evaluateJavaScript("JSON.stringify({alive:!!document.querySelector('#piRecord'),error:!document.querySelector('#message').hidden,field:!!document.querySelector('#piFields')})")
            print("Private window flags",owner.available,controller.presented,owner.window.attachedSheet != nil,app.research===controller,diag as? String ?? "-")
            throw error
        }
        stage="receipt fixture database"
        guard let actual=realpath(directory.path,nil) else {throw AIError("fixture path")}
        defer {free(actual)}
        let file=URL(fileURLWithPath:String(cString:actual),isDirectory:true).appendingPathComponent("Service/accounts.sqlite")
        var db:OpaquePointer?,statement:OpaquePointer?
        guard sqlite3_open_v2(file.path,&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_NOFOLLOW,nil)==SQLITE_OK else {throw AIError("fixture storage")}
        defer {sqlite3_finalize(statement);sqlite3_close_v2(db)}
        let sql="SELECT owner,kind,masked,outcome FROM lookup_receipts ORDER BY kind"
        guard sqlite3_prepare_v2(db,sql,-1,&statement,nil)==SQLITE_OK else {throw AIError("fixture read")}
        var rows=[[String]]()
        while sqlite3_step(statement)==SQLITE_ROW {
            rows.append((0..<4).map{String(cString:sqlite3_column_text(statement,Int32($0)))})
        }
        try check("Exact two masked records from verified native journey, no full values",
                  rows==[[uid,"ipv4","8.8.•••.•••","analysed"],[uid,"phone","+1 20••••23","matched"]])
        let raw=try Data(contentsOf:file)
        try check("Lookup secrets never written to account database",
                  ["202-555-0123","2025550123","8.8.4.4","Example City"].allSatisfy{raw.range(of:Data($0.utf8))==nil})
    }
    func review()async throws {
        try await click("review")
        try await run("open local review","document.querySelector('#dialogForm [type=submit]').click()")
        try await wait("project sheet") {
            guard let surface=find(owner.window.attachedSheet?.contentView) else {return false}
            return try await surface.evaluateJavaScript("document.body?.dataset.ready==='true' && document.querySelector('[data-id=subscriptions].on')!=null") as? Bool==true
        }
        guard let surface=find(owner.window.attachedSheet?.contentView) else {throw AIError("missing project")}
        let v=try await surface.evaluateJavaScript("document.body.innerText.includes('版本说明已修改') && document.body.innerText.includes('影响已确认结论 1 条')")
        try check("Revised release links to the one affected claim",v as? Bool==true)
        try await snap(surface,"review")
        _=try await surface.evaluateJavaScript("document.querySelector('[data-do=goClaim]').click();true")
        try await wait("affected conclusion") {try await surface.evaluateJavaScript("document.body.innerText.includes('待复核') && document.body.innerText.includes('v1.0 支持离线导出')") as? Bool==true}
        print("OK Local evidence retained and flagged for human review")
        _=try await surface.evaluateJavaScript("document.querySelector('[data-do=exit]').click();true")
        try await wait("return from study") {owner.available && app.research?.presented==false}
    }
    do {
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        print("QA",directory.path)
        let a="first@example.test", b="second@example.test", pass=UUID().uuidString, other=UUID().uuidString
        let initial=try await web("first login","document.getElementById('authForm')")
        try await snap(initial,"login")
        try await run("type before switching","document.getElementById('email').value='qa@example.test'")
        try await click("language")
        _=try await web("English login with preserved input","document.querySelector('h1').textContent==='Sign in to Puer' && document.getElementById('email').value==='qa@example.test'")
        try await snap(initial,"login-en")
        try await click("register")
        try await snap(initial,"register-en")
        try await click("language")
        _=try await web("Chinese register after toggle","document.querySelector('h1').textContent==='注册普尔查账号'")
        try await click("login")
        try check("Menu actions locked before login",!owner.available && app.member==nil)
        owner.window.setContentSize(NSSize(width:950,height:640))
        try await click("register")
        let register=try await web("register page","document.getElementById('code')")
        try await snap(register,"register")
        try await click("login")
        try await enter(a,pass)
        let projectA=app.projects
        let user=app.member
        app.stop()
        app.showLogin()
        try await wait("automatic login after helper and window restart") {
            app.member==user && !app.signingIn && app.projects==projectA && app.research != nil
        }
        try check("Automatic sign-in restores this account after restart",app.member==user)
        owner.setLanguage("en")
        try await nativeShot("home-en")
        try await workspaceLanguages()
        try await openAccount("security")
        if let surface=app.openScreen {try await snap(surface,"security-en")}
        try await click("language")
        try await click("back")
        try await wait("return from account"){owner.available}
        try await auditTest()
        try await Task.sleep(for:.milliseconds(300))
        if let home=owner.window.contentView,let rep=home.bitmapImageRepForCachingDisplay(in:home.bounds) {
            home.layoutSubtreeIfNeeded()
            home.cacheDisplay(in:home.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])?.write(to:directory.appendingPathComponent("home.png"))
        }
        try await openAccount()
        try await click("example")
        try await run("subscription consent","document.getElementById('confirm').click();document.querySelector('#dialogForm button[type=submit]').click()")
        _=try await web("baseline","document.querySelector('[data-action=demo]')")
        try await click("demo")
        _=try await web("new version","document.body.innerText.includes('模拟改写')")
        try await click("demo")
        _=try await web("modified version","!document.querySelector('[data-action=demo]')")
        try check("Two offline notifications",owner.model.accountUnread==2)
        try await click("notices")
        let inbox=try await web("two notices","document.querySelectorAll('article.entry').length===2")
        try await snap(inbox,"inbox")
        try await review()
        try await openAccount("security")
        try await logout()
        try check("Saved data retained at logout",FileManager.default.fileExists(atPath:projectA.path))
        try await run("invalid login","document.getElementById('email').value=email;document.getElementById('password').value=secret;document.querySelector('#authForm button[type=submit]').click()",["email":a,"secret":other])
        _=try await web("wrong password","document.querySelector('.error').textContent.includes('不正确')")
        try check("Wrong password stayed outside workspace",app.signingIn)
        try await enter(b,other)
        let projectB=app.projects
        let bView=try await app.research?.act("view",[:]) as? [String:Any]
        try check("No cross-account local projects",projectB != projectA && (bView?["projects"] as? [Any])?.isEmpty==true)
        try await openAccount()
        _=try await web("isolated inbox","document.querySelector('[data-action=example]')")
        try await logout()
        try await click("guest")
        try await wait("guest workspace"){!app.signingIn && app.research != nil && owner.available}
        try check("Independent guest profile",app.member==nil && app.projects != projectA && app.projects != projectB)
        try await guestLimits(app)
        app.present()
        try await enter(a,pass,create:false)
        let restored=try await app.research?.act("view",[:]) as? [String:Any]
        try check("Account restored original research",app.projects==projectA && (restored?["projects"] as? [Any])?.count==1)
        try await openAccount("notices")
        _=try await web("retained reminders","document.querySelectorAll('article.entry').length===2")
        try await click("mark")
        _=try await web("no unread","document.querySelectorAll('[data-action=mark]').length===0")
        try check("Read status cleared",owner.model.accountUnread==0)
        try await checkSecurity(a,pass,project:projectA)
        stage="account service offline"
        app.stop()
        // A directory in place of the account database simulates a failed startup
        // without changing any existing user files or the functioning QA database.
        let isolated=directory.appendingPathComponent("Offline",isDirectory:true)
        try FileManager.default.createDirectory(at:isolated.appendingPathComponent("Service/accounts.sqlite",isDirectory:true),
                                                withIntermediateDirectories:true)
        let offline=PuerAccounts(owner:owner,root:isolated)
        owner.accounts=offline
        offline.showLogin()
        _=try await web("service not available","document.querySelector('[data-action=retry]')")
        try await click("guest")
        try await wait("offline guest workspace"){!offline.signingIn && offline.research != nil && owner.available}
        try await guestLimits(offline)
        offline.stop()
        print("PASS native account window, local service, projects, reminders, guest and recovery")
        try await Task.sleep(for:.milliseconds(300))
        exit(0)
    } catch {
        print("FAIL native account window at",stage)
        if let v=app.openScreen {
            let info=try? await v.evaluateJavaScript("JSON.stringify({ready:document.body?.dataset.ready||'-',form:!!document.getElementById('authForm'),dialog:!!document.querySelector('dialog[open]'),error:!!document.querySelector('.error:not(:empty)'),busy:!!document.querySelector('[aria-busy=true]')})") as? String
            print("UI flags",info ?? "inactive")
        }
        app.stop()
        exit(22)
    }
}
