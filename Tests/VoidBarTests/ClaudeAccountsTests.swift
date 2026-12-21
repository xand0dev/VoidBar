import XCTest
@testable import VoidBar

final class ClaudeAccountsTests: XCTestCase {
    func testKeychainServiceMatchesClaudeCodeNaming() {
        XCTAssertEqual(ClaudeAccount.keychainService(forConfigDir: nil), "Claude Code-credentials")
        // sha256("/Users/a/.claude2") starts with these eight hex digits.
        let path = "/Users/a/.claude2"
        let service = ClaudeAccount.keychainService(forConfigDir: path)
        XCTAssertTrue(service.hasPrefix("Claude Code-credentials-"))
        XCTAssertEqual(service.count, "Claude Code-credentials-".count + 8)
        XCTAssertEqual(service, "Claude Code-credentials-59f61e12")
        XCTAssertNotEqual(service, ClaudeAccount.keychainService(forConfigDir: path + "/"))
    }

    func testDisplayNameFallsBackToEmailLocalPart() {
        let named = Data(#"{"oauthAccount":{"displayName":"Xand2","accountUuid":"u2"}}"#.utf8)
        XCTAssertEqual(ClaudeAccount.displayName(in: named)?.name, "Xand2")
        XCTAssertEqual(ClaudeAccount.displayName(in: named)?.uuid, "u2")
        let mailOnly = Data(#"{"oauthAccount":{"emailAddress":"someone@example.com"}}"#.utf8)
        XCTAssertEqual(ClaudeAccount.displayName(in: mailOnly)?.name, "someone")
        XCTAssertNil(ClaudeAccount.displayName(in: Data(#"{"numStartups":3}"#.utf8)))
    }
}

final class ClaudeAccountDistinctTests: XCTestCase {
    private func state(_ service: String, _ name: String, id: String?, at: TimeInterval?, error: String? = nil) -> ClaudeAccountState {
        var usage: AgentUsage?
        if let at {
            usage = AgentUsage(session: nil, weekly: nil, plan: nil, recordedAt: Date(timeIntervalSince1970: at))
            usage?.accountID = id
            usage?.accountName = id.map { "Owner-\($0)" }
        }
        return ClaudeAccountState(account: ClaudeAccount(keychainService: service, name: name, isDefault: false), usage: usage, error: error)
    }

    func testTwoSignInsToOneAccountShowOnceUnderTheAccountsOwnName() {
        let result = ClaudeAccountState.distinct([
            state("a", "Xand", id: "u2", at: 100),   // folder says Xand, token is u2
            state("b", "Xand2", id: "u2", at: 200),
            state("c", "Xand", id: nil, at: nil, error: "expired"),
        ])
        XCTAssertEqual(result.map(\.id), ["b", "c"])
        XCTAssertEqual(result.first?.name, "Owner-u2")
        XCTAssertEqual(result.last?.name, "Xand")
    }

    func testProfileOwnerParsing() {
        let owner = ClaudeAccountUsage.parseOwner(["account": ["uuid": "u1", "display_name": "Xand", "email": "x@y.z"]])
        XCTAssertEqual(owner?.id, "u1")
        XCTAssertEqual(owner?.name, "Xand")
        XCTAssertEqual(ClaudeAccountUsage.parseOwner(["account": ["uuid": "u1", "email": "me@y.z"]])?.name, "me")
        XCTAssertNil(ClaudeAccountUsage.parseOwner(["organization": [:]]))
    }
}
