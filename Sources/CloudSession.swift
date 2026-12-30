import Foundation
import Security
import CryptoKit
import Darwin

/// No password or bearer token in defaults or the project database. A refresh
/// record is scoped to this user's login keychain and the installed bundle.
struct CloudSession {
    private let marker:URL
    private let service="top.shengbomax.puer.desktop.session"
    private let account:String
    private let installation:String

    init(directory:URL) {
        marker=directory.appendingPathComponent("signout.pending")
        let bundle=Bundle.main.bundleURL.resolvingSymlinksInPath()
        let attrs=(try? FileManager.default.attributesOfItem(atPath:bundle.path)) ?? [:]
        let inode=(attrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        let created=(attrs[.creationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let slot="\(getuid())/\(bundle.path)/\(directory.path)"
        account=Self.hash(slot)
        installation=Self.hash("\(slot)/\(inode)/\(created)")
    }
    private static func hash(_ text:String)->String {
        SHA256.hash(data:Data(text.utf8)).map{String(format:"%02x",$0)}.joined()
    }
    private var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,
         kSecAttrAccount as String:account,kSecAttrSynchronizable as String:false]
    }
    func read() throws -> String? {
        if FileManager.default.fileExists(atPath:marker.path) {
            try save(nil)
            try FileManager.default.removeItem(at:marker)
            return nil
        }
        var q=query
        q[kSecReturnData as String]=true
        q[kSecMatchLimit as String]=kSecMatchLimitOne
        var object:CFTypeRef?
        let status=SecItemCopyMatching(q as CFDictionary,&object)
        if status==errSecItemNotFound{return nil}
        guard status==errSecSuccess,let data=object as? Data else {throw AIError("请解锁系统钥匙串后重试。")}
        guard let value=try? JSONDecoder().decode([String:String].self,from:data),
              value["installation"]==installation,let refresh=value["refresh"] else {
            try save(nil)
            return nil
        }
        return refresh
    }
    func save(_ token:String?) throws {
        let q=query as CFDictionary
        if let token {
            guard token.utf8.count<=8192 else {throw AIError("无效的登录状态。")}
            let bytes=try JSONEncoder().encode(["installation":installation,"refresh":token])
            let update=[kSecValueData as String:bytes]
            var status=SecItemUpdate(q,update as CFDictionary)
            if status==errSecItemNotFound {
                var item=query
                item[kSecAttrLabel as String]="普尔查 · 登录状态"
                item[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                item[kSecValueData as String]=bytes
                status=SecItemAdd(item as CFDictionary,nil)
            }
            guard status==errSecSuccess else {throw AIError("无法安全保存登录状态，请检查系统凭据存储。")}
        } else {
            let status=SecItemDelete(q)
            guard status==errSecSuccess || status==errSecItemNotFound else {throw AIError("未能清除登录状态。")}
        }
    }
}
