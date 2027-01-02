import Foundation

/// Independent user storage for this application identity. Never probe other installations.
enum ClientStorage {
    static var support: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
    static func root(in base: URL) -> URL {
        base.appendingPathComponent("Puer", isDirectory: true)
            .appendingPathComponent("Client", isDirectory: true)
    }
    static func accounts(in base: URL) -> URL {
        root(in: base).appendingPathComponent("Accounts", isDirectory: true)
    }
    static func workspace(in base: URL) -> URL {
        root(in: base).appendingPathComponent("Workspace", isDirectory: true)
            .appendingPathComponent("research-v3.sqlite")
    }
}
