import AppKit
import Combine
import CryptoKit
import Security

enum Plan: String, Codable, CaseIterable, Identifiable {
    case basic, classic, standard
    var id: Self { self }
    var title: String { rawValue.capitalized }
    var rupees: Int { switch self { case .basic: return 99; case .classic: return 199; case .standard: return 299 } }
    var features: String {
        switch self {
        case .basic: return "Offline dictation, audio import and searchable history."
        case .classic: return "Basic, plus English light cleanup and personal spellings."
        case .standard: return "Classic, plus multiline voice snippets and text-file export."
        }
    }
    func includes(_ required: Plan) -> Bool { rupees >= required.rupees }
}

struct BillingConfig: Codable {
    let mode: String
    var endpoint: URL?
    var publicKey: String?
    static func bundled() -> Self {
        guard let url = Bundle.main.url(forResource: "Billing", withExtension: "json"),
              let data = try? Data(contentsOf: url), let c = try? JSONDecoder().decode(Self.self, from: data),
              c.mode == "preview" || (["test","live"].contains(c.mode) && c.endpoint?.scheme == "https" &&
                c.endpoint?.host != nil && Data(base64Encoded: c.publicKey ?? "")?.count == 32) else {
            return Self(mode: "unconfigured")
        }
        return c
    }
}

struct Subscription: Codable {
    let owner: String
    let mode: String
    let plan: Plan?
    let state: String
    let until: Int
    let stopping: Bool
    let issued: Int
    var paid: Plan? { until > Int(Date().timeIntervalSince1970) ? plan : nil }
    var closed: Bool { ["none","cancelled","completed","expired"].contains(state) && paid == nil }
}

struct SignedSubscription: Codable {
    let payload: Data
    let signature: Data
    func verified(key: String, owner: String, mode: String) throws -> Subscription {
        guard let bytes = Data(base64Encoded: key),
              let verify = try? Curve25519.Signing.PublicKey(rawRepresentation: bytes),
              verify.isValidSignature(signature, for: payload) else { throw AppIssue("Subscription signature could not be verified.") }
        let s = try JSONDecoder().decode(Subscription.self, from: payload)
        guard s.owner == owner, s.mode == mode else { throw AppIssue("Subscription belongs to a different billing account or environment.") }
        return s
    }
}

final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

@MainActor
final class BillingStore: ObservableObject {
    let config: BillingConfig
    private let defaults: UserDefaults
    private let namespace: String
    private let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)
    @Published private(set) var subscription: Subscription?
    @Published private(set) var busy = false
    @Published var message: String?
    private var lastSync = Date.distantPast
    var preview: Bool { config.mode == "preview" }
    var tier: Plan? { subscription?.paid }
    func allows(_ required: Plan) -> Bool { tier?.includes(required) == true }

    init(config: BillingConfig, defaults: UserDefaults = .standard) {
        self.config = config
        self.defaults = defaults
        self.namespace = "billing." + config.mode + "." + (config.endpoint?.absoluteString ?? "")
        if config.mode == "preview" {
            if let data = defaults.data(forKey: namespace) { subscription = try? JSONDecoder().decode(Subscription.self, from: data) }
        } else if let cached = defaults.data(forKey: namespace), let secret = try? key(create: false) {
            subscription = try? validate(cached, secret: secret)
        }
    }

    static func fingerprint(_ secret: String) -> String {
        SHA256.hash(data: Data(secret.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private var keyQuery: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"SkillType subscription",
         kSecAttrAccount as String:namespace]
    }

    private func saveKey(_ secret: String) throws {
        let bytes = Data(secret.utf8)
        let result = SecItemUpdate(keyQuery as CFDictionary, [kSecValueData:bytes] as CFDictionary)
        if result == errSecItemNotFound {
            var item = keyQuery
            item[kSecValueData as String] = bytes
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary,nil) == errSecSuccess else { throw AppIssue("Could not save the recovery key in Keychain.") }
        } else if result != errSecSuccess { throw AppIssue("Keychain could not update the recovery key.") }
    }

    private func key(create: Bool) throws -> String {
        var query = keyQuery; query[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary,&item)
        if status == errSecSuccess, let data = item as? Data, let value = String(data: data, encoding: .utf8) { return value }
        guard status == errSecItemNotFound && create else { throw AppIssue("Subscription key unavailable. Restore your saved recovery key.") }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault,bytes.count,&bytes) == errSecSuccess else { throw AppIssue("Could not create a recovery key.") }
        let value = bytes.map { String(format: "%02x",$0) }.joined()
        try saveKey(value)
        return value
    }

    private func validate(_ data: Data, secret: String) throws -> Subscription {
        try JSONDecoder().decode(SignedSubscription.self,from:data).verified(key:config.publicKey ?? "",
                                                                               owner:Self.fingerprint(secret),mode:config.mode)
    }

    private func request(_ route: String, secret: String, body: [String:String] = [:]) async throws -> Data {
        guard let base = config.endpoint, ["test","live"].contains(config.mode) else { throw AppIssue("Merchant billing is not configured.") }
        var req = URLRequest(url: base.appendingPathComponent(route))
        req.httpMethod = "POST"; req.timeoutInterval = 25
        req.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let error = try? JSONDecoder().decode([String:String].self,from:data)
            throw AppIssue(error?["error"] ?? "Billing could not be reached. Your last verified subscription is still available.")
        }
        return data
    }

    private func loadStatus(_ secret: String, restore: Bool = false) async throws {
        let result = try await request("status",secret:secret)
        let status = try validate(result,secret:secret)
        if restore {
            guard status.plan != nil else { throw AppIssue("No subscription was found for this recovery key.") }
            try saveKey(secret)
        }
        defaults.set(result,forKey:namespace); subscription = status
    }

    func refresh(automatic: Bool = false) async {
        guard !preview, config.endpoint != nil, !busy else { return }
        if automatic && Date().timeIntervalSince(lastSync) < 8 { return }
        lastSync = Date(); busy = true; defer { busy = false }
        do {
            // A first-time visitor has nothing to sync until they start checkout.
            if automatic, (try? key(create:false)) == nil { return }
            try await loadStatus(key(create:!automatic))
            if !automatic { message = "Subscription status refreshed." }
        } catch { if !automatic { message = error.localizedDescription } }
    }

    func checkout(_ plan: Plan) async {
        guard !busy, !preview else { return }
        busy = true; defer { busy = false }
        do {
            let secret = try key(create:true)
            let data = try await request("start",secret:secret,body:["plan":plan.rawValue])
            let value = try JSONDecoder().decode([String:String].self,from:data)
            guard let ticket = value["ticket"], ticket.range(of:"^[0-9a-f]{64}$",options:.regularExpression) != nil,
                  let base = config.endpoint, var parts = URLComponents(url:base.appendingPathComponent("checkout"),resolvingAgainstBaseURL:false) else { throw AppIssue("Could not prepare checkout.") }
            parts.fragment = ticket
            guard let url = parts.url, NSWorkspace.shared.open(url) else { throw AppIssue("Could not open checkout. Choose the plan again to resume.") }
            lastSync = .distantPast
            message = "Complete checkout in the browser, then return here to refresh."
            try await loadStatus(secret)
        } catch { message = error.localizedDescription }
    }

    func cancel() async {
        guard !busy, let s = subscription else { return }
        if preview { storePreview(plan:s.plan,until:s.until,stopping:true); message = "Preview renewal cancelled."; return }
        busy = true; defer { busy = false }
        do {
            let secret = try key(create:false)
            _ = try await request("cancel",secret:secret)
            try await loadStatus(secret); message = "Cancellation recorded."
        } catch { message = error.localizedDescription }
    }

    func restore(_ value: String) async {
        let secret = value.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !busy, !preview else { return }
        guard secret.range(of:"^[a-f0-9]{64}$",options:.regularExpression) != nil else { message = "Enter the 64-character recovery key."; return }
        busy = true; defer { busy = false }
        do { try await loadStatus(secret,restore:true); message = "Subscription restored." }
        catch { message = error.localizedDescription }
    }

    func cloudRoute(context: [String:String], vocabulary: [String:String]) throws -> CloudRoute {
        guard let endpoint = config.endpoint, !preview else { throw AppIssue("The hosted dictation service is not connected in this build. Choose offline mode.") }
        return CloudRoute(endpoint:endpoint,credential:try key(create:false),context:context,vocabulary:vocabulary)
    }

    func copyRecoveryKey() {
        do {
            let secret = try key(create:false)
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(secret, forType:.string)
            message = "Recovery key copied. Keep it in your password manager."
        } catch { message = error.localizedDescription }
    }

    func storePreview(plan: Plan?, until: Int? = nil, stopping: Bool = false) {
        guard preview else { return }
        if let plan {
            let date = Date()
            let end = Calendar.current.date(byAdding:.month,value:1,to:date) ?? date
            subscription = Subscription(owner:"preview",mode:"preview",plan:plan,state:"active",until:until ?? Int(end.timeIntervalSince1970),stopping:stopping,issued:Int(date.timeIntervalSince1970))
        } else { subscription = nil }
        defaults.set(subscription.flatMap { try? JSONEncoder().encode($0) },forKey:namespace)
    }
}
