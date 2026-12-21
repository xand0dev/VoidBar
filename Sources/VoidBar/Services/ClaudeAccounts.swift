import Foundation
import CryptoKit
import Security

/// One Claude subscription signed in on this Mac.
///
/// Claude Code keeps one sign-in per configuration folder. The default folder
/// (`~/.claude`) stores it in the Keychain as "Claude Code-credentials"; any
/// other folder — a second copy of the desktop app, say, run with its own
/// `CLAUDE_CONFIG_DIR` — under the same name plus the first eight hex digits
/// of the SHA-256 of the folder's path. The account's display name sits in
/// that folder's `.claude.json` (for the default folder, `~/.claude.json`).
struct ClaudeAccount: Equatable, Identifiable, Sendable {
    /// The Keychain service; unique per account, so it doubles as the id.
    let keychainService: String
    /// The name the account goes by, e.g. "Xand".
    let name: String
    /// Whether this is the default folder's account — the one the terminal
    /// status line reports for.
    let isDefault: Bool

    var id: String { keychainService }

    /// Where this account's last numbers are kept between launches.
    var snapshot: URL {
        if isDefault { return AgentUsageFiles.claudeAccountSnapshot }
        let suffix = keychainService.replacingOccurrences(of: ClaudeAccountUsage.keychainService + "-", with: "")
        return AgentUsageFiles.claudeAccountSnapshot
            .deletingLastPathComponent()
            .appendingPathComponent("claude-account-usage-\(suffix).json")
    }

    /// The Keychain service Claude Code uses for a configuration folder.
    static func keychainService(forConfigDir path: String?) -> String {
        guard let path else { return ClaudeAccountUsage.keychainService }
        let digest = SHA256.hash(data: Data(path.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return ClaudeAccountUsage.keychainService + "-" + hex.prefix(8)
    }

    /// The display name in a `.claude.json`, if it has a signed-in account.
    static func displayName(in data: Data) -> (name: String, uuid: String?)? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let account = object["oauthAccount"] as? [String: Any] else { return nil }
        let name = (account["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (account["emailAddress"] as? String).map { String($0.split(separator: "@").first ?? "") }
        guard let name, !name.isEmpty else { return nil }
        return (name, account["accountUuid"] as? String)
    }

    /// Every account signed in on this Mac: the default folder first, then
    /// any `~/Library/Application Support/<app>/.claude` that has its own.
    /// Only accounts whose sign-in is actually in the Keychain count; the
    /// check reads attributes only, which never shows a dialog.
    static func discover(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [ClaudeAccount] {
        var accounts: [ClaudeAccount] = []

        if let data = try? Data(contentsOf: home.appendingPathComponent(".claude.json")),
           let found = displayName(in: data) {
            accounts.append(ClaudeAccount(keychainService: keychainService(forConfigDir: nil), name: found.name, isDefault: true))
        } else if hasKeychainItem(keychainService(forConfigDir: nil)) {
            accounts.append(ClaudeAccount(keychainService: keychainService(forConfigDir: nil), name: "Claude", isDefault: true))
        }

        // Other configuration folders: `~/.claude-<something>` (a second
        // terminal profile) and `~/Library/Application Support/<app>/.claude`
        // (a second copy of the desktop app).
        var folders: [URL] = []
        let top = (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []
        for name in top.sorted() where name.hasPrefix(".claude-") || name.hasPrefix(".claude_") {
            folders.append(home.appendingPathComponent(name, isDirectory: true))
        }
        let support = home.appendingPathComponent("Library/Application Support", isDirectory: true)
        let apps = (try? FileManager.default.contentsOfDirectory(atPath: support.path)) ?? []
        for app in apps.sorted() {
            folders.append(support.appendingPathComponent(app).appendingPathComponent(".claude", isDirectory: true))
        }
        for dir in folders {
            let service = keychainService(forConfigDir: dir.path)
            guard hasKeychainItem(service) else { continue }
            // The folder's name is only a first guess; the account's own
            // name replaces it once the service has answered.
            let name = (try? Data(contentsOf: dir.appendingPathComponent(".claude.json")))
                .flatMap(displayName(in:))?.name ?? dir.lastPathComponent
            accounts.append(ClaudeAccount(keychainService: service, name: name, isDefault: false))
        }
        return accounts
    }

    private static func hasKeychainItem(_ service: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess
    }
}

/// One account's last known limits, as the Usage tab and Overview show them.
struct ClaudeAccountState: Equatable, Identifiable {
    let account: ClaudeAccount
    var usage: AgentUsage?
    var error: String?
    var id: String { account.id }

    /// The account's own name once the service has said it.
    var name: String { usage?.accountName ?? account.name }

    /// One entry per real account. Several sign-ins can lead to the same
    /// account; the freshest reading of each stands for it. Sign-ins the
    /// service has not identified yet are kept, so an expired one still
    /// shows up with its error.
    static func distinct(_ states: [ClaudeAccountState]) -> [ClaudeAccountState] {
        var best: [String: ClaudeAccountState] = [:]
        for state in states {
            guard let id = state.usage?.accountID else { continue }
            if let current = best[id], (current.usage?.recordedAt ?? .distantPast) >= (state.usage?.recordedAt ?? .distantPast) {
                continue
            }
            best[id] = state
        }
        var emitted = Set<String>()
        return states.compactMap { state in
            guard let id = state.usage?.accountID else {
                // Unidentified: drop it if a known account already goes by
                // its guessed name and it has nothing of its own to say.
                let known = best.values.contains { $0.name == state.name }
                return known && state.error == nil && state.usage == nil ? nil : state
            }
            guard best[id]?.id == state.id, emitted.insert(id).inserted else { return nil }
            return state
        }
    }
}
