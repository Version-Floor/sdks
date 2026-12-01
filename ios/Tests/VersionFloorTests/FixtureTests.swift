import Foundation
import Testing

@testable import VersionFloor

struct Manifest: Decodable {
    struct Entry: Decodable {
        let file: String
        let client_result: String
    }

    let fixtures: [Entry]
}

func manifestEntries() -> [Manifest.Entry] {
    let url = contractDirectory.appendingPathComponent("fixtures/responses/manifest.json")
    return (try? JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url)))?.fixtures ?? []
}

@Suite struct FixtureTests {
    @Test func manifestListsEveryFixtureFile() throws {
        let dir = contractDirectory.appendingPathComponent("fixtures/responses")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".json") && $0 != "manifest.json" }
        #expect(!files.isEmpty)
        #expect(Set(files) == Set(manifestEntries().map(\.file)))
    }

    @Test(arguments: manifestEntries())
    func fixtureParsesWithDeclaredOutcome(entry: Manifest.Entry) throws {
        let parsed = ResponseParser.parse(try fixtureData(entry.file))
        if entry.client_result == "failure" {
            #expect(parsed == nil)
        } else {
            #expect(parsed?.status == statusMap[entry.client_result])
        }
    }

    @Test func hostileMaintenanceLinkIsDroppedButMaintenanceStays() throws {
        let parsed = try #require(ResponseParser.parse(try fixtureData("maintenance_hostile_link.json")))
        #expect(parsed.status == .maintenance)
        #expect(parsed.maintenance?.link == nil)
    }

    @Test(arguments: ["javascript:alert(1)", "file:///etc/passwd", "intent://x#Intent;end", "", "https", " https://a.b", "data:text/html,x"])
    func hostileURLsAreRejected(raw: String) {
        #expect(safeURL(raw) == nil)
    }

    @Test(arguments: ["https://apps.apple.com/app/id1", "itms-apps://apps.apple.com/app/id1", "market://details?id=a.b", "HTTPS://example.com"])
    func allowedURLsAreAccepted(raw: String) {
        #expect(safeURL(raw) != nil)
    }

    @Test func oversizedBodyAndHugeNumbersAreHandled() throws {
        let big = Data(repeating: 0x20, count: maxBodyBytes + 1)
        #expect(ResponseParser.parse(big) == nil)
        let huge = Data(#"{"status":"ok","cache":{"ttl_seconds":1e300,"stale_if_error_seconds":0}}"#.utf8)
        #expect(ResponseParser.parse(huge)?.status == .ok)
        let negative = Data(#"{"status":"ok","cache":{"ttl_seconds":-1,"stale_if_error_seconds":0}}"#.utf8)
        #expect(ResponseParser.parse(negative) == nil)
    }
}
