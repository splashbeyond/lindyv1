import Foundation
import Security
import Observation

enum Keychain {
    private static let service = "app.lindy.Lindyv1"

    static func read(_ account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func write(_ account: String, _ value: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}

@Observable @MainActor final class AppSettings {
    var apiKey: String { didSet { Keychain.write("openrouter", apiKey) } }
    var model: String { didSet { UserDefaults.standard.set(model, forKey: "model") } }
    var deepModel: String { didSet { UserDefaults.standard.set(deepModel, forKey: "deepModel") } }
    var useDeep: Bool { didSet { UserDefaults.standard.set(useDeep, forKey: "useDeep") } }
    var forceDemo: Bool { didSet { UserDefaults.standard.set(forceDemo, forKey: "forceDemo") } }

    init() {
        let d = UserDefaults.standard
        apiKey = Keychain.read("openrouter") ?? ""
        model = d.string(forKey: "model") ?? AppConfig.defaultModel
        deepModel = d.string(forKey: "deepModel") ?? AppConfig.defaultDeepModel
        useDeep = d.bool(forKey: "useDeep")
        forceDemo = d.bool(forKey: "forceDemo")
    }

    var isDemo: Bool { forceDemo || apiKey.trimmingCharacters(in: .whitespaces).isEmpty }

    func makeStreamer() -> any LessonStreaming {
        isDemo ? MockStreamer() : OpenRouterStreamer(apiKey: apiKey.trimmingCharacters(in: .whitespaces), model: model, deepModel: deepModel)
    }
}
