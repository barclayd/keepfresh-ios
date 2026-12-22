import Foundation
import Security

public struct KeychainTokenStorage: AccessTokenStorage {
    private let service: String

    public init(service: String = "dev.danbarclay.keepfresh.watch.access-token") {
        self.service = service
    }

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "access-token"]
    }

    public func load() -> AccessToken? {
        var result: CFTypeRef?
        let lookup = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(AccessToken.self, from: data)
    }

    public func save(_ token: AccessToken?) {
        SecItemDelete(query as CFDictionary)
        guard let token, let data = try? JSONEncoder().encode(token) else { return }
        let item = query.merging([
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        SecItemAdd(item as CFDictionary, nil)
    }
}
