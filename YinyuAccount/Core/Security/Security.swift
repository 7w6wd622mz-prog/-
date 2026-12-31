import Foundation
import CryptoKit
import Security

enum PasswordHasher {
    /// 免依赖的 PBKDF2-HMAC-SHA256 实现（CryptoKit），用于本地密码校验。
    static func hash(password: String, salt: String, iterations: Int = 8000) -> String {
        let key = SymmetricKey(data: Data(password.utf8))
        var u = Data(HMAC<SHA256>.authenticationCode(for: Data((salt + "|1").utf8), using: key))
        var result = u
        if iterations > 1 {
            for _ in 1..<iterations {
                u = Data(HMAC<SHA256>.authenticationCode(for: u, using: key))
                for i in 0..<result.count { result[i] ^= u[i] }
            }
        }
        return result.map { String(format: "%02x", $0) }.joined()
    }

    static func randomSalt() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).map { String(format: "%02x", $0) }.joined()
    }
}

enum KeychainStore {
    private static let service = "com.ranyu.yinyuaccount"

    static func save(key: String, value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func read(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

struct AuthService {
    let db: SQLiteDatabase

    static let defaultUsername = "然羽的声音"

    static func seedDefaultUserIfNeeded(_ db: SQLiteDatabase) throws {
        let count = try db.scalarInt("SELECT COUNT(*) FROM app_user")
        if count == 0 {
            let salt = PasswordHasher.randomSalt()
            let hash = PasswordHasher.hash(password: "1219962997", salt: salt)
            try db.run("INSERT INTO app_user (id, username, password_hash, password_salt, created_at) VALUES (1,?,?,?,?)",
                       [defaultUsername, hash, salt, Date()])
        }
    }

    func login(username: String, password: String) -> Bool {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let row = try? db.query("SELECT * FROM app_user WHERE id = 1").first,
              let storedUser = row.string("username"),
              let storedHash = row.string("password_hash"),
              let salt = row.string("password_salt") else { return false }
        guard name == storedUser else { return false }
        let hash = PasswordHasher.hash(password: password, salt: salt)
        let ok = hash == storedHash
        if ok { UserDefaults.standard.set(true, forKey: "session_valid") }
        return ok
    }

    func logout() {
        UserDefaults.standard.set(false, forKey: "session_valid")
    }

    static func hasValidSession() -> Bool {
        UserDefaults.standard.bool(forKey: "session_valid")
    }
}
