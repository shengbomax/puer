import Foundation
import CryptoKit

/// For the release maintainer. Only operate on a throwaway duplicate in a new test folder.
/// The online path fetches a Mac package only after the explicit --published flag.
func checkPackage(_ installed:URL,_ image:URL,online:Bool) async throws {
    let files=FileManager.default
    let directory=files.temporaryDirectory.appendingPathComponent("PuerQA-"+UUID().uuidString)
    try files.createDirectory(at:directory,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    defer {try? files.removeItem(at:directory)}
    let destination=directory.appendingPathComponent("普尔查.app")
    try files.copyItem(at:installed,to:destination)
    let original=try LocalUpgrade.inspect(destination)
    let expected=try Data(contentsOf:image)
    let release:PublishedUpdate
    let bytes:Data
    if online {
        release=try await PublishedUpdate.latest()
        bytes=try await release.download(progress:{_ in })
        precondition(bytes==expected)
    } else {
        bytes=expected
        let version=AppRelease.current.version
        let digest=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
        let era=AppRelease(version:version,build:1).newer(than:.init(version:"0.6.3",build:1)) ? "universal2" : "universal"
        let name="Puer-"+version+"-macOS-"+era+".dmg"
        let file:[String:Any]=["name":name,"size":bytes.count,"digest":"sha256:"+digest,"state":"uploaded",
                             "browser_download_url":PublishedUpdate.page.absoluteString+"/download/"+version+"/"+name]
        let object:[String:Any]=["tag_name":version,"draft":false,"prerelease":false,"assets":[file]]
        release=try PublishedUpdate.parse(JSONSerialization.data(withJSONObject:object))
    }
    precondition(release.verified(bytes) && release.isNewer(than:original.release))
    var changed=bytes
    changed[0] ^= 1
    precondition((try? StagedUpdate.unpack(changed,from:release,over:destination)) == nil)
    let stage=try StagedUpdate.unpack(bytes,from:release,over:destination)
    let saved=try stage.candidate.install(over:destination)
    let backup=try LocalUpgrade.inspect(saved)
    let updated=try LocalUpgrade.inspect(destination)
    precondition(backup.signature==original.signature && backup.release==original.release)
    precondition(updated.signature==stage.candidate.signature && updated.release==AppRelease.current)
    precondition((try? stage.candidate.install(over:destination))==nil)
    print("PASS Mac package",online ? "public":"local",original.release.label,"->",updated.release.label,
          "tamper rejection, mount, detach, atomic swap, backup and reinstall prevention")
}
