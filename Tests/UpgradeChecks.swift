import SwiftUI

@MainActor
func checkUpgradePaths() async {
    let cli=CloudClient.deepSeek
    precondition(cli.loginCommand==nil && cli.arguments == ["--profile","headless","--permission-mode","read-only","--approval-policy","never","-"])
    precondition(HarnessCheck.arguments==["--profile","headless","--help"])
    precondition(!HarnessCheck.supports("missing profile") && HarnessCheck.supports("--approval-policy never --permission-mode"))
    if cli.executable != nil {
        let plan=AIConnection(kind:.client,client:cli)
        let session=ReportSession(),check=ConnectionCheck()
        check.check(plan,key:"",session:session) {current,prompt,secret in
            precondition(current.client == .deepSeek && prompt==ConnectionCheck.message && secret.isEmpty)
            return "WUDENGCHA_OK\n"
        }
        for _ in 0..<80 where check.busy {try? await Task.sleep(for:.milliseconds(15))}
        precondition(check.success==plan.normalized && session.known(plan))
    }
    print("OK DeepSeek desktop route, isolated capability probe contract and simulated verification")
    let digest="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    let name="Wudengcha-0.10-macOS-arm64.dmg"
    let url="https://github.com/shengbomax/wudengcha/releases/download/0.10/"+name
    func sample(tag:String="0.10",address:String=url,hash:String=digest,size:Int=3,
                draft:Bool=false,preview:Bool=false,count:Int=1)->PublishedUpdate? {
        let asset:[String:Any]=["name":name,"browser_download_url":address,"state":"uploaded","digest":"sha256:"+hash,"size":size]
        let raw:[String:Any]=["tag_name":tag,"draft":draft,"prerelease":preview,"assets":Array(repeating:asset,count:count)]
        return try? PublishedUpdate.parse(JSONSerialization.data(withJSONObject:raw))
    }
    let result=sample()!
    precondition(result.version=="0.10" && result.isNewer(than:.init(version:"0.9",build:55)))
    precondition(!result.isNewer(than:.init(version:"0.10.0",build:1)))
    precondition(result.verified(Data("abc".utf8)) && !result.verified(Data("abd".utf8)) && !result.verified(Data("abc!".utf8)))
    precondition(sample(tag:"0.10-rc1")==nil && sample(tag:"0.10\n")==nil && sample(tag:"0.2")==nil)
    precondition(sample(hash:"")==nil && sample(size:-1)==nil && sample(size:Int.max)==nil)
    precondition(sample(preview:true)==nil && sample(draft:true)==nil && sample(count:0)==nil && sample(count:2)==nil)
    for address in [url+"?x",url+"/..",url.replacingOccurrences(of:"github.com",with:"github.com.example.org"),
                    url.replacingOccurrences(of:"shengbomax",with:"other"),url.replacingOccurrences(of:"macOS-arm64.dmg",with:"Windows-x64.exe")] {
        precondition(sample(address:address)==nil)
    }
    precondition(ReleaseRedirect.allowed(URL(string:"https://release-assets.githubusercontent.com/file?x=y")!))
    for unsafe in ["http://release-assets.githubusercontent.com/f","https://release-assets.githubusercontent.com.example.com/f",
                   "https://other@objects.githubusercontent.com/f","https://objects.githubusercontent.com:8443/f","file:///tmp/unsafe"] {
        precondition(!ReleaseRedirect.allowed(URL(string:unsafe)!))
    }
    _=render(UpdateSheet(online:false),"update",510,335)
    print("OK stable releases only, asset origin, redirects, digest, byte cap, wrong platform and tamper rejection")
}
