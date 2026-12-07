import XCTest
@testable import LiftMapCore

/// Serves a TileJSON and tiles without a network, one test at a time.
///
/// Each test makes its own `Stub`, whose `session()` tags every request with a
/// header naming that stub; the handler and the request log live under the
/// tag. One shared handler and log used to be reset at the start of each test,
/// and nothing ever invalidates a test's `URLSession`: a tile request from an
/// earlier test's cancelled or failed download could start after the next
/// test's reset, run under that test's handler, and land in its log. A
/// stray request now carries its own test's tag, and once that test has ended
/// it is answered 500 and logged nowhere. The tag rides on the session's
/// `httpAdditionalHeaders`, so a followed redirect carries it too, and it is
/// removed before the handler or the log sees the request.
final class StubProtocol: URLProtocol {
    typealias Handler = (URLRequest) -> (Int, Data, String?)
    static let tagHeader = "X-Stub-Test"
    nonisolated(unsafe) private static var handlers: [String: Handler] = [:]
    nonisolated(unsafe) private static var logs: [String: [URLRequest]] = [:]
    private static let lock = NSLock()

    fileprivate static func set(_ tag: String, _ h: @escaping Handler) {
        lock.lock(); defer { lock.unlock() }
        handlers[tag] = h; logs[tag] = []
    }
    fileprivate static func requests(_ tag: String) -> [URLRequest] {
        lock.lock(); defer { lock.unlock() }; return logs[tag] ?? []
    }
    fileprivate static func remove(_ tag: String) {
        lock.lock(); defer { lock.unlock() }
        handlers[tag] = nil; logs[tag] = nil
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        // This stub answers a redirect by reporting it and then delivering the
        // 3xx at once, where a real loader waits for the delegate's decision.
        // When the 3xx or a sibling tile's failure ends the task first, the
        // session follows the redirect for a task that is no longer running,
        // without asking its delegate -- a load no real loader would start,
        // which once surfaced as the http:// "downgrade" request in
        // `testARedirectOffTheHostIsRefused`. It is refused and logged nowhere.
        // A redirect the delegate allows is loaded while its task still runs.
        guard task?.state == .running else {
            client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
            return
        }
        let tag = request.value(forHTTPHeaderField: Self.tagHeader)
        var seen = request
        seen.setValue(nil, forHTTPHeaderField: Self.tagHeader)
        Self.lock.lock()
        let h = tag.flatMap { Self.handlers[$0] }
        if let tag, h != nil { Self.logs[tag, default: []].append(seen) }
        Self.lock.unlock()
        let (status, body, location) = h?(seen) ?? (500, Data(), nil)
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                   headerFields: location.map { ["Location": $0] })!
        if let location, let to = URL(string: location) {
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: to), redirectResponse: resp)
            // A refused redirect delivers the 3xx itself, as the real loader does.
        }
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// One test's handler and request log. Make it in the test (or a helper the
/// test calls), so its teardown removes both when the test ends.
final class Stub {
    private let tag = UUID().uuidString

    init(_ test: XCTestCase) {
        let tag = tag
        test.addTeardownBlock { StubProtocol.remove(tag) }
    }

    func reset(_ h: @escaping (URLRequest) -> (Int, Data)) { resetRedirecting { let r = h($0); return (r.0, r.1, nil) } }
    func resetRedirecting(_ h: @escaping (URLRequest) -> (Int, Data, String?)) { StubProtocol.set(tag, h) }

    /// Every request this stub's sessions made since the last reset, without the tag.
    var requests: [URLRequest] { StubProtocol.requests(tag) }

    func session() -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.protocolClasses = [StubProtocol.self]
        c.httpAdditionalHeaders = [StubProtocol.tagHeader: tag]
        return URLSession(configuration: c)
    }
}

final class MapDownloadTests: XCTestCase {
    private func makeStore() throws -> StreetStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dl-\(UUID().uuidString).mbtiles")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return try StreetStore(fileURL: url)
    }

    private lazy var stub = Stub(self)

    private func session() -> URLSession { stub.session() }

    private let plan = StreetAreaPlan(latitude: 39.7392, longitude: -104.9903, detailKm: 10)

    private func tileJSON(_ template: String) -> Data {
        Data(#"{"tiles":["\#(template)"]}"#.utf8)
    }

    private static let good = "https://tiles.openfreemap.org/planet/v1/{z}/{x}/{y}.pbf"

    func testTheTemplateMustBeOpenFreeMaps() async throws {
        stub.reset { _ in (200, self.tileJSON("https://evil.example/{z}/{x}/{y}.pbf")) }
        let dl = MapDownload(store: try makeStore(), session: session())
        do {
            _ = try await dl.download(plan, name: "X") { _, _ in }
            XCTFail("expected refusedHost")
        } catch MapDownloadError.refusedHost {
        }
        XCTAssertEqual(stub.requests.count, 1, "no tile may be fetched")
    }

    func testAnUnfinishedDownloadIsNotAnArea() async throws {
        let store = try makeStore()
        let bad = plan.tiles[4]
        let badPath = "/planet/v1/\(bad.z)/\(bad.x)/\(bad.y).pbf"
        stub.reset { req in
            if req.url!.path == "/planet" { return (200, self.tileJSON(Self.good)) }
            if req.url!.path == badPath { return (500, Data()) }
            return (200, Data([1, 2, 3]))
        }
        let dl = MapDownload(store: store, session: session())
        do {
            _ = try await dl.download(plan, name: "X") { _, _ in }
            XCTFail("expected a failure")
        } catch MapDownloadError.http(let s) {
            XCTAssertEqual(s, 500)
        }
        XCTAssertEqual(try store.areas().count, 0)

        // The failed run left exactly one unfinished area, which resume picks up.
        let unfinished = try store.unfinishedAreas()
        XCTAssertEqual(unfinished.count, 1)
        let id = try XCTUnwrap(unfinished.first).id
        var stored: [TileID] = []
        for t in plan.tiles where try store.hasTile(t, area: id) { stored.append(t) }
        // A stub of its own: the failed run's other tile requests may still be
        // starting, and must not be counted as the resume's.
        let resumeStub = Stub(self)
        resumeStub.reset { req in
            req.url!.path == "/planet" ? (200, self.tileJSON(Self.good)) : (200, Data([1, 2, 3]))
        }
        let area = try await MapDownload(store: store, session: resumeStub.session()).resume(id, plan: plan) { _, _ in }
        XCTAssertEqual(try store.areas().map(\.id), [area.id])
        let tilePaths = resumeStub.requests.map { $0.url!.path }.filter { $0 != "/planet" }
        XCTAssertEqual(tilePaths.count, plan.tiles.count - stored.count)
        for t in stored { XCTAssertFalse(tilePaths.contains("/planet/v1/\(t.z)/\(t.x)/\(t.y).pbf")) }
    }

    func testARedirectOffTheHostIsRefused() async throws {
        let evil = "https://evil.example/x"
        stub.resetRedirecting { req in
            if req.url!.host == "evil.example" { return (200, Data("{}".utf8), nil) }
            return (302, Data(), evil)
        }
        let dl = MapDownload(store: try makeStore(), session: session())
        do { _ = try await dl.tileTemplate(); XCTFail("expected http(302)") }
        catch MapDownloadError.http(let s) { XCTAssertEqual(s, 302) }
        XCTAssertFalse(stub.requests.contains { $0.url?.host == "evil.example" })

        let downgrade = Stub(self)
        downgrade.resetRedirecting { req in
            if req.url!.host == "evil.example" { return (200, Data([1]), nil) }
            if req.url!.path == "/planet" { return (200, self.tileJSON(Self.good), nil) }
            return (302, Data(), "http://tiles.openfreemap.org/downgrade")
        }
        let tiles = MapDownload(store: try makeStore(), session: downgrade.session())
        do { _ = try await tiles.download(plan, name: "X") { _, _ in }; XCTFail("expected http(302)") }
        catch MapDownloadError.http(let s) { XCTAssertEqual(s, 302) }
        XCTAssertFalse(downgrade.requests.contains { $0.url?.host == "evil.example" || $0.url?.scheme == "http" })
    }

    func testAMissingTileIsStoredEmptyAndTheAreaFinishes() async throws {
        let store = try makeStore()
        stub.reset { req in
            if req.url!.path == "/planet" { return (200, self.tileJSON(Self.good)) }
            return (req.url!.path.hasSuffix("/0/0/0.pbf") ? 404 : 204, Data())
        }
        let dl = MapDownload(store: store, session: session())
        let area = try await dl.download(plan, name: "X") { _, _ in }
        XCTAssertTrue(try store.hasTile(plan.tiles[0], area: area.id))
    }

    func testEveryRequestGoesToOneHost() async throws {
        stub.reset { req in
            req.url!.path == "/planet" ? (200, self.tileJSON(Self.good)) : (200, Data([7]))
        }
        let dl = MapDownload(store: try makeStore(), session: session())
        _ = try await dl.download(plan, name: "X") { _, _ in }
        let reqs = stub.requests
        XCTAssertEqual(reqs.count, plan.tiles.count + 1)
        for r in reqs {
            XCTAssertEqual(r.url?.host, "tiles.openfreemap.org")
            XCTAssertEqual(r.url?.scheme, "https")
        }
    }

    func testNoCookiesAndAPlainUserAgent() async throws {
        stub.reset { req in
            req.url!.path == "/planet" ? (200, self.tileJSON(Self.good)) : (200, Data([7]))
        }
        let dl = MapDownload(store: try makeStore(), session: session())
        _ = try await dl.download(plan, name: "X") { _, _ in }
        for r in stub.requests {
            XCTAssertNil(r.value(forHTTPHeaderField: "Cookie"))
            XCTAssertEqual(r.value(forHTTPHeaderField: "User-Agent"), "LIFT-maps/1")
        }
    }

    func testProgressReachesTotal() async throws {
        stub.reset { req in
            req.url!.path == "/planet" ? (200, self.tileJSON(Self.good)) : (200, Data([7]))
        }
        let last = LockedBox<(Int, Int)>((0, 0))
        let dl = MapDownload(store: try makeStore(), session: session())
        _ = try await dl.download(plan, name: "X") { d, t in last.set((d, t)) }
        XCTAssertEqual(last.get().0, plan.tiles.count)
        XCTAssertEqual(last.get().1, plan.tiles.count)
    }
}

final class LockedBox<T>: @unchecked Sendable {
    private var v: T
    private let l = NSLock()
    init(_ v: T) { self.v = v }
    func set(_ n: T) { l.lock(); v = n; l.unlock() }
    func get() -> T { l.lock(); defer { l.unlock() }; return v }
}
