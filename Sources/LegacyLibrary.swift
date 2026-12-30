import Foundation
import AppKit
import SQLite3
import Darwin

/// Snapshot only the previous public release's local library, after the
/// signed-in user positively confirms ownership. A copy is never uploaded.
enum LegacyLibrary {
    static func eligible(_ source:URL, _ destination:URL, _ marker:URL)->Bool {
        let fm=FileManager.default
        guard !fm.fileExists(atPath:marker.path),!fm.fileExists(atPath:destination.path),
              let attrs=try? fm.attributesOfItem(atPath:source.path),
              attrs[.type] as? FileAttributeType == .typeRegular,
              (attrs[.ownerAccountID] as? NSNumber)?.uint32Value==getuid(),
              (attrs[.size] as? NSNumber)?.int64Value ?? 0 > 0 else {return false}
        return true
    }
    static func copy(_ source:URL, _ destination:URL, _ marker:URL) throws {
        let fm=FileManager.default
        let trouble=AIError("未能复制旧版项目。旧版项目仍在原处。")
        guard eligible(source,destination,marker) else{throw trouble}
        let folder=destination.deletingLastPathComponent()
        // URL normalizes /private/var back to /var on macOS. SQLite's
        // NOFOLLOW also checks every ancestor, so use the POSIX path.
        func physical(_ dir:URL,_ name:String) throws ->String {
            guard let parent=realpath(dir.path,nil) else{throw trouble}
            defer{free(parent)}
            return String(cString:parent)+"/"+name
        }
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let tmp=folder.appendingPathComponent(".snapshot-"+UUID().uuidString)
        let old=try physical(source.deletingLastPathComponent(),source.lastPathComponent)
        let dest=try physical(folder,tmp.lastPathComponent)
        var input:OpaquePointer?,output:OpaquePointer?,statement:OpaquePointer?
        defer {
            if let statement{sqlite3_finalize(statement)}
            if let input{sqlite3_close(input)}
            if let output{sqlite3_close(output)}
            for ext in ["","-wal","-shm","-journal"]{try? fm.removeItem(atPath:tmp.path+ext)}
        }
        guard sqlite3_open_v2(old,&input,SQLITE_OPEN_READONLY|SQLITE_OPEN_FULLMUTEX|SQLITE_OPEN_NOFOLLOW,nil)==SQLITE_OK,
           sqlite3_exec(input,"PRAGMA trusted_schema=OFF; PRAGMA query_only=ON;",nil,nil,nil)==SQLITE_OK,
           sqlite3_prepare_v2(input,"SELECT id, body, previous, archived FROM projects LIMIT 0",-1,&statement,nil)==SQLITE_OK,
           sqlite3_open_v2(dest,&output,SQLITE_OPEN_CREATE|SQLITE_OPEN_READWRITE|SQLITE_OPEN_FULLMUTEX|SQLITE_OPEN_NOFOLLOW,nil)==SQLITE_OK,
           let backup=sqlite3_backup_init(output,"main",input,"main") else{throw trouble}
        sqlite3_finalize(statement);statement=nil
        let step=sqlite3_backup_step(backup,-1)
        let finish=sqlite3_backup_finish(backup)
        guard step==SQLITE_DONE,finish==SQLITE_OK,
          sqlite3_exec(output,"PRAGMA trusted_schema=OFF; PRAGMA journal_mode=DELETE;",nil,nil,nil)==SQLITE_OK,
          sqlite3_prepare_v2(output,"PRAGMA quick_check",-1,&statement,nil)==SQLITE_OK,
          sqlite3_step(statement)==SQLITE_ROW,let status=sqlite3_column_text(statement,0),
          String(cString:status)=="ok" else{throw trouble}
        sqlite3_finalize(statement);statement=nil
        guard sqlite3_close(output)==SQLITE_OK else{throw trouble}
        output=nil
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:tmp.path)
        // Link publishes a complete snapshot only if the destination is absent.
        guard link(tmp.path,destination.path)==0 else{throw trouble}
        try Data("assigned".utf8).write(to:marker,options:.withoutOverwriting)
    }
    @MainActor static func offer(destination:URL,root:URL) {
        let source=ResearchStore.location
        let marker=root.appendingPathComponent("legacy-library-copied")
        guard root==AccountBuild.root,eligible(source,destination,marker) else{return}
        let dialog=NSAlert()
        dialog.messageText=tr("要将旧版项目复制到当前账号吗？")
        dialog.informativeText=tr("请确认这台 Mac 上的旧版项目属于你。原件保留，副本仅存于本机，不会上传。跳过后可以在首次保存项目前重新登录再选。")
        dialog.addButton(withTitle:tr("暂不复制"))
        dialog.addButton(withTitle:tr("仅在本机复制"))
        guard dialog.runModal() == .alertSecondButtonReturn else{return}
        do{try copy(source,destination,marker)}
        catch {let note=NSAlert();note.messageText=tr("未能复制旧版项目。旧版项目仍在原处。");note.runModal()}
    }
}
