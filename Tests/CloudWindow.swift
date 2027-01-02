import AppKit
import WebKit
import SQLite3
import Foundation

@MainActor func verifyCloudWindow(_ owner:Delegate,directory:URL) async {
    guard AccountBuild.cloud, let app=owner.accounts, directory.lastPathComponent.hasPrefix("PuerAccountQA-") else {exit(23)}
    var stage="initial"
    print("QA",directory.path)
    func check(_ name:String,_ test:@escaping () async throws -> Bool) async throws {
        stage=name
        for _ in 0..<120 {
            if (try? await test())==true {print("OK",name);return}
            try await Task.sleep(for:.milliseconds(70))
        }
        throw AIError("timed out")
    }
    func web(_ label:String,_ expr:String)async throws{
        try await check(label) {
            guard let w=app.openScreen else{return false}
            return try await w.evaluateJavaScript("Boolean(document.body.dataset.ready==='true' && !document.querySelector('[aria-busy=true]') && ("+expr+"))") as? Bool == true
        }
    }
    func click(_ key:String)async throws {
        guard let v=app.openScreen else {throw AIError("window")}
        _=try await v.evaluateJavaScript("document.querySelector('[data-action="+key+"]').click();true")
    }
    func snap(_ name:String)async throws{
        guard let v=app.openScreen else {throw AIError("window")}
        try await Task.sleep(for:.milliseconds(100))
        let image=try await v.takeSnapshot(configuration:nil)
        let png=NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
        try png.write(to:directory.appendingPathComponent(name+".png"))
    }
    do{
        try await web("online account window","document.querySelector('#email') && document.body.innerText.includes('云端账号') && !document.body.innerText.includes('本机测试')")
        try await snap("SignIn")
        try await click("language")
        try await web("English login","document.documentElement.lang==='en' && document.body.innerText.includes('Sign in') && !/[一-龥]/.test(document.body.innerText.replaceAll('中文','').replaceAll('普尔查',''))")
        try await snap("English")
        try await click("register")
        try await web("real registration, no local inbox","document.querySelector('#code') && document.querySelector('#repeat') && !document.querySelector('[data-action=read-code]') && !/本机测试|一键填入/.test(document.body.innerText)")
        try await click("language")
        try await web("Chinese registration","document.documentElement.lang==='zh-CN' && document.body.innerText.includes('注册普尔查账号')")
        try await snap("SignUp")
        try await click("send-code")
        try await web("invalid address blocked","document.querySelector('.error').textContent.includes('邮箱')")
        try await click("login")
        try await web("return to sign in","document.querySelector('[data-action=reset]')")
        try await click("reset")
        try await web("email recovery","document.querySelector('#code') && !document.querySelector('#recovery') && document.body.innerText.includes('重设密码')")
        try await click("login")
        try await web("guest choice","document.querySelector('[data-action=guest]')")
        try await click("guest")
        try await check("guest privileges") {app.member==nil && !app.signingIn && owner.model.guestOnly && owner.available}
        try await check("guest menu restricted") {!(NSApp.mainMenu?.items.first?.submenu?.items.contains{$0.title.contains("AI 连接")} ?? true)}
        try await check("sensitive search filter") {["１２７。０。０。１","202 555 0123","2001:db8::1","192%25252e0%25252e2%25252e1","202\u{200b}5550123","IP address lookup","我的 IP"].allSatisfy(LocalClues.restrictedGuestQuery)}
        try await check("independent project directories") {!FileManager.default.fileExists(atPath:app.projects.path)}
        stage="separate application storage"
        let oldFile=directory.appendingPathComponent("Fixture.sqlite")
        var sample:OpaquePointer?
        guard sqlite3_open(oldFile.path,&sample)==SQLITE_OK,
              sqlite3_exec(sample,"CREATE TABLE projects(id TEXT PRIMARY KEY,body TEXT NOT NULL);INSERT INTO projects VALUES('other','synthetic');",nil,nil,nil)==SQLITE_OK else {throw AIError("fixture")}
        sqlite3_close(sample)
        let original=try Data(contentsOf:oldFile)
        let accounts=ClientStorage.accounts(in: directory)
        let file=ClientStorage.workspace(in: directory)
        try await check("isolated account and project locations") {
            accounts.path.hasSuffix("/Puer/Client/Accounts") &&
            file.path.hasSuffix("/Puer/Client/Workspace/research-v3.sqlite") &&
            !FileManager.default.fileExists(atPath:file.path) &&
            !FileManager.default.fileExists(atPath:accounts.path)
        }
        try FileManager.default.createDirectory(at:accounts,withIntermediateDirectories:true)
        try Data("this installation".utf8).write(to:accounts.appendingPathComponent("probe"),options:.withoutOverwriting)
        try await check("no project import or changes to other installations") {
            (try? Data(contentsOf:oldFile))==original &&
            !FileManager.default.fileExists(atPath:file.path) &&
            !FileManager.default.fileExists(atPath:app.projects.path)
        }
        app.stop()
        print("PASS Puer cloud account desktop UI")
        exit(0)
    }catch{
        print("FAIL",stage)
        exit(26)
    }
}
