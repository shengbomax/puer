import Foundation

enum HarnessCheck {
    static let incompatible="当前 DeepSeek Harness 不支持所需的只读调用。请更新官方客户端并重新检测，或改用 DeepSeek API。"
    static let arguments=["--profile","headless","--help"]
    static func supports(_ help:String)->Bool {
        ["--permission-mode","--approval-policy","never"].allSatisfy{help.contains($0)}
    }

    static func available(_ tool:URL) async ->Bool {
        await ClientHelp.probe(tool,arguments:arguments,accepts:{supports($0)})
    }
}

enum ClientHelp {
    // Run the installed binary's help without a user home, task, or credentials.
    static func probe(_ tool:URL,arguments:[String],includeStderr:Bool=false,
                      accepts:@escaping @Sendable (String)->Bool) async ->Bool {
        await Task.detached(priority:.userInitiated) {
            let fs=FileManager.default
            let base=fs.temporaryDirectory.appendingPathComponent("WudengchaProbe-"+UUID().uuidString,isDirectory:true)
            do {
                try fs.createDirectory(at:base,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
                defer {try? fs.removeItem(at:base)}
                let command=Process(),output=Pipe()
                command.currentDirectoryURL=base
                command.executableURL=tool
                command.arguments=arguments
                command.environment=["HOME":base.path,"DSH_HOME":base.appendingPathComponent("dsh").path,
                                     "TMPDIR":base.path+"/","LANG":"en_US.UTF-8","NO_COLOR":"1",
                                     "PATH":"/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"]
                command.standardInput=FileHandle.nullDevice
                if includeStderr {command.standardError=output}
                else {command.standardError=FileHandle.nullDevice}
                command.standardOutput=output
                try command.run()
                let timeout=DispatchWorkItem {if command.isRunning {command.terminate()}}
                DispatchQueue.global().asyncAfter(deadline:.now()+12,execute:timeout)
                defer {timeout.cancel()}
                let read=output.fileHandleForReading
                var bytes=Data()
                while let chunk=try read.read(upToCount:8192),!chunk.isEmpty {
                    if bytes.count+chunk.count>131072 {try? read.close();if command.isRunning {command.terminate()};return false}
                    bytes.append(chunk)
                }
                command.waitUntilExit()
                return command.terminationStatus==0 && accepts(String(decoding:bytes,as:UTF8.self))
            } catch {return false}
        }.value
    }
}
