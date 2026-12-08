import Foundation

// Run with WeatherAPI.swift. Only URLProtocol fixtures are used.
private final class SavedRegionProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let auth = request.value(forHTTPHeaderField: "Authorization")
        precondition(["Bearer fixture", "Bearer conflict"].contains(auth))
        let body: [String: Any]
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var bytes = [UInt8](repeating: 0, count: 256)
            while true {
                let count = stream.read(&bytes, maxLength: bytes.count)
                precondition(count >= 0)
                if count == 0 { break }
                data.append(contentsOf: bytes.prefix(count))
            }
            body = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
        } else if let data = request.httpBody {
            body = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
        } else { body = [:] }

        var ids = ["a", "b"]
        var defaultID: String?
        var errorCode: String?
        switch (request.httpMethod, url.path) {
        case ("GET", "/api/v1/me/regions"):
            precondition(body.isEmpty)
            if auth == "Bearer conflict" { ids = ["b", "c"] }
        case ("PUT", "/api/v1/me/regions/c"):
            precondition(body.isEmpty)
            ids.append("c")
        case ("DELETE", "/api/v1/me/regions/a"):
            precondition(body.isEmpty)
            ids = ["b"]
        case ("PUT", "/api/v1/me/regions/order"):
            precondition(body.count == 1 && body["regionIds"] as? [String] == ["b", "a"])
            ids = ["b", "a"]
            if auth == "Bearer conflict" { errorCode = "REGION005" }
        case ("PUT", "/api/v1/me/default-location"):
            precondition(body.count == 2)
            switch body["type"] as? String {
            case "saved_region":
                precondition(body["regionId"] as? String == "b")
                defaultID = "b"
            case "current_location": precondition(body["regionId"] is NSNull)
            default: preconditionFailure("Unexpected default location")
            }
        default: preconditionFailure("Unmatched request")
        }

        func region(_ id: String) -> [String: String] { ["id": id, "name": "테스트 " + id] }
        let envelope: [String: Any]
        if let errorCode {
            envelope = ["data": NSNull(), "error": ["code": errorCode, "message": "목록이 변경됐어요."]]
        } else {
            let location: [String: Any] = [
                "type": defaultID == nil ? "current_location" : "saved_region",
                "region": defaultID.map(region) as Any? ?? NSNull()
            ]
            envelope = ["data": ["items": ids.map(region), "defaultLocation": location], "error": NSNull()]
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: errorCode == nil ? 200 : 409,
                                                             httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: envelope))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main
struct SavedRegionContractChecks {
    static func main() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SavedRegionProtocol.self]
        let api = WeatherAPI(baseURL: URL(string: "https://fixture.invalid")!, session: URLSession(configuration: config))
        let initial = try await api.savedRegions(token: "fixture")
        precondition(initial.items.map(\.id) == ["a", "b"])
        let added = try await api.changeSavedRegions(.add("c"), token: "fixture")
        precondition(added.regions.items.map(\.id) == ["a", "b", "c"])
        let removed = try await api.changeSavedRegions(.remove("a"), token: "fixture")
        precondition(removed.regions.items.map(\.id) == ["b"])
        let moved = try await api.changeSavedRegions(.reorder(["b", "a"]), token: "fixture")
        precondition(moved.regions.items.map(\.id) == ["b", "a"] && moved.conflict == nil)
        let saved = try await api.changeSavedRegions(.setDefault("b"), token: "fixture")
        precondition(saved.regions.defaultLocation.region?.id == "b")
        let gps = try await api.changeSavedRegions(.setDefault(nil), token: "fixture")
        precondition(gps.regions.defaultLocation.type == "current_location" && gps.regions.defaultLocation.region == nil)
        let conflict = try await api.changeSavedRegions(.reorder(["b", "a"]), token: "conflict")
        precondition(conflict.conflict?.code == "REGION005")
        precondition(conflict.regions.items.map(\.id) == ["b", "c"])
        print("PASS: authenticated saved region CRUD, ordered IDs, default payloads and 409 reconciliation")
    }
}
