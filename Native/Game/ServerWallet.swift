import Foundation
import FirebaseAuth
import FirebaseCore
import FirebaseFunctions
import FirebaseAppCheck

@MainActor
final class ServerWallet {
    static let enabled = !LedgerStore.localTest && Bundle.main.object(forInfoDictionaryKey:"SandTideServerWallet") as? Bool == true

    static func prepare() {
        if enabled { AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory()) }
    }

    private struct Response: Decodable {
        let token: UUID
        let balance: Int
        let revision: Int
        let delta: Int
        let replay: Bool?
    }
    enum Failure: Error { case unavailable }
    private var revision = -1
    private(set) var token: UUID?
    private(set) var balance = 0
    private var signingIn: Task<Void,Error>?

    private func authenticate() async throws {
        guard FirebaseApp.app() != nil else {throw Failure.unavailable}
        if Auth.auth().currentUser != nil {return}
        if let signingIn {return try await signingIn.value}
        let task = Task<Void,Error> { _ = try await Auth.auth().signInAnonymously() }
        signingIn = task
        defer {signingIn = nil}
        try await task.value
    }

    private func call(_ data:[String:Any]) async throws -> Response {
        try await authenticate()
        let result = try await Functions.functions().httpsCallable("coinWallet").call(data)
        let bytes = try JSONSerialization.data(withJSONObject:result.data)
        let response = try JSONDecoder().decode(Response.self,from:bytes)
        guard response.balance >= 0, response.revision >= 0,
              token == nil || token == response.token else {throw Failure.unavailable}
        // An earlier request can arrive after a newer purchase or rescue.
        if response.revision >= revision {
            token = response.token
            revision = response.revision
            balance = response.balance
        }
        return response
    }

    func refresh() async throws {
        _ = try await call(["action":"balance"])
    }

    func deliver(_ jws:String) async throws -> Int {
        let response = try await call(["action":"purchase","jws":jws])
        guard response.delta > 0 else {throw Failure.unavailable}
        return response.replay == false ? response.delta : 0
    }

    func debit(_ request:RescueDebit) async throws -> Int {
        let response = try await call(["action":"rescue","id":request.id.uuidString,
                                       "token":request.token.uuidString.lowercased(),"cost":request.cost])
        guard response.delta == 0 || response.delta == -request.cost else {throw Failure.unavailable}
        return -response.delta
    }
}
