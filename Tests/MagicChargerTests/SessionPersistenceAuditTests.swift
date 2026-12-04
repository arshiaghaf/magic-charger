import XCTest
@testable import MagicCharger

final class SessionPersistenceAuditTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let storage = "chargingSessions.v2"
    private let registry = "registry:801:42"
    private let malformed = [
        "device:short",
        "device:" + String(repeating: "z", count: 64),
        String(repeating: "1", count: 64)
    ]

    private func fixture(_ action: (UserDefaults, String, Session) throws -> Void) throws {
        let name = "MagicChargerTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let stable = try XCTUnwrap(DeviceIdentity.stable(
            address: "02:00:00:00:00:01", productID: 801, key: Data(repeating: 37, count: 32)
        ))
        try action(defaults, stable, Session(sent: [78, 80], lastSeen: now, lastPercent: 82, ended: true))
    }

    private func stored(_ defaults: UserDefaults) throws -> [String: Session] {
        try JSONDecoder().decode([String: Session].self, from: XCTUnwrap(defaults.data(forKey: storage)))
    }

    func testSaveDoesNotPersistRegistrySessionOrMutateLiveHistory() throws {
        try fixture { defaults, stable, session in
            let live = [registry: session, stable: session]
            SessionStore(defaults: defaults).save(live)
            XCTAssertEqual(Set(try stored(defaults).keys), [stable])
            XCTAssertNotNil(live[registry])
        }
    }

    func testSaveRejectsMalformedDigestLookalikesAndKeepsValidSession() throws {
        try fixture { defaults, stable, session in
            var live = [stable: session]
            for id in malformed { live[id] = session }
            SessionStore(defaults: defaults).save(live)
            let saved = try stored(defaults)
            XCTAssertEqual(Set(saved.keys), [stable])
            XCTAssertEqual(saved[stable]?.sent, [78, 80])
            XCTAssertEqual(saved[stable]?.lastPercent, 82)
            XCTAssertEqual(saved[stable]?.ended, true)
        }
    }

    func testLoadPurgesOldTransientAndMalformedKeysFromStoredHistory() throws {
        try fixture { defaults, stable, session in
            var legacy = [registry: session, stable: session]
            for id in malformed { legacy[id] = session }
            defaults.set(try JSONEncoder().encode(legacy), forKey: storage)
            let loaded = SessionStore(defaults: defaults).load(now: now)
            XCTAssertEqual(Set(loaded.sessions.keys), [stable])
            XCTAssertEqual(loaded.sessions[stable]?.sent, [78, 80])
            XCTAssertEqual(Set(try stored(defaults).keys), [stable])
        }
    }

    func testLoadPersistsExpiryAndRecoversFromMalformedStorage() throws {
        try fixture { defaults, stable, session in
            var old = session
            old.lastSeen = now.addingTimeInterval(-31 * 86_400)
            defaults.set(try JSONEncoder().encode([stable: old]), forKey: storage)
            let store = SessionStore(defaults: defaults)
            XCTAssertTrue(store.load(now: now).sessions.isEmpty)
            XCTAssertTrue(try stored(defaults).isEmpty)
            defaults.set(Data([0xff, 0xfe]), forKey: storage)
            XCTAssertTrue(store.load(now: now).sessions.isEmpty)
            XCTAssertTrue(try stored(defaults).isEmpty)
        }
    }
}
