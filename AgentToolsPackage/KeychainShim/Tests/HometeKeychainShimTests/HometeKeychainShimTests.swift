//
//  HometeKeychainShimTests.swift
//  KeychainShim
//

import Foundation
import HometeKeychainShim
import Security
import Testing

/// 汎用パスワードの項目を、SecItem*の意味どおりにメモリへ保存する
///
/// 保存はプロセスで1つなので、テストは順に流し、毎回空にしてから始める
@Suite(.serialized)
struct HometeKeychainShimTests {

    init() {
        HometeKeychainShimReset()
    }

    @Test("足した項目の値を、serviceとaccountで引ける")
    func addThenCopyData() {
        // Arrange

        let added = HometeKeychainShimAdd(item(service: "auth", account: "user", data: "token-1"), nil)

        // Act

        let (status, result) = copyMatching(query(service: "auth", account: "user", returnData: true))

        // Assert

        #expect(added == errSecSuccess)
        #expect(status == errSecSuccess)
        #expect(result as? Data == Data("token-1".utf8))
    }

    @Test("同じserviceとaccountの項目を足すと重複になり、前の値が残る")
    func addDuplicate() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "user", data: "token-1"), nil)

        // Act

        let duplicated = HometeKeychainShimAdd(item(service: "auth", account: "user", data: "token-2"), nil)

        // Assert

        #expect(duplicated == errSecDuplicateItem)
        let (_, result) = copyMatching(query(service: "auth", account: "user", returnData: true))
        #expect(result as? Data == Data("token-1".utf8))
    }

    @Test("属性を求めると、クラス・service・account（と求めたら値）の辞書を返す")
    func copyAttributes() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "user", data: "token-1"), nil)

        // Act

        let (status, result) = copyMatching(
            query(service: "auth", account: "user", returnData: true, returnAttributes: true)
        )

        // Assert

        #expect(status == errSecSuccess)
        let expected: NSDictionary = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "auth",
            kSecAttrAccount: "user",
            kSecValueData: Data("token-1".utf8),
        ]
        #expect(result as? NSDictionary == expected)
    }

    @Test("すべてを求めると、serviceに合う項目の属性を足した順に返す（ほかのserviceの項目は入らない）")
    func copyAllOfService() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "b", data: "2"), nil)
        _ = HometeKeychainShimAdd(item(service: "other", account: "a", data: "0"), nil)
        _ = HometeKeychainShimAdd(item(service: "auth", account: "a", data: "1"), nil)
        var all = query(service: "auth", account: nil, returnAttributes: true)
        all[kSecMatchLimit] = kSecMatchLimitAll

        // Act

        let (status, result) = copyMatching(all)

        // Assert

        #expect(status == errSecSuccess)
        let expected: NSArray = [
            [kSecClass: kSecClassGenericPassword, kSecAttrService: "auth", kSecAttrAccount: "b"] as NSDictionary,
            [kSecClass: kSecClassGenericPassword, kSecAttrService: "auth", kSecAttrAccount: "a"] as NSDictionary,
        ]
        #expect(result as? NSArray == expected)
    }

    @Test("件数を数で指定すると、合う項目が1件でも配列で返す（FirebaseAuthは2を指定し、要素数で1件だけかを確かめる）")
    func copyWithNumericLimitReturnsArray() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "a", data: "1"), nil)
        var limited = query(service: "auth", account: "a", returnData: true, returnAttributes: true)
        limited[kSecMatchLimit] = 2

        // Act

        let (status, result) = copyMatching(limited)

        // Assert

        #expect(status == errSecSuccess)
        let expected: NSArray = [
            [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: "auth",
                kSecAttrAccount: "a",
                kSecValueData: Data("1".utf8),
            ] as NSDictionary,
        ]
        #expect(result as? NSArray == expected)
    }

    @Test("件数を数で指定すると、その件数までを足した順に返す")
    func copyWithNumericLimitStopsAtLimit() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "a", data: "1"), nil)
        _ = HometeKeychainShimAdd(item(service: "auth", account: "b", data: "2"), nil)
        _ = HometeKeychainShimAdd(item(service: "auth", account: "c", data: "3"), nil)
        var limited = query(service: "auth", account: nil, returnAttributes: true)
        limited[kSecMatchLimit] = 2

        // Act

        let (status, result) = copyMatching(limited)

        // Assert

        #expect(status == errSecSuccess)
        let expected: NSArray = [
            [kSecClass: kSecClassGenericPassword, kSecAttrService: "auth", kSecAttrAccount: "a"] as NSDictionary,
            [kSecClass: kSecClassGenericPassword, kSecAttrService: "auth", kSecAttrAccount: "b"] as NSDictionary,
        ]
        #expect(result as? NSArray == expected)
    }

    @Test("値も属性も求めなければ、あるかどうかだけを返し、結果は空のまま")
    func copyExistenceOnly() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "user", data: "token-1"), nil)

        // Act

        let (found, foundResult) = copyMatching(query(service: "auth", account: "user"))
        let (missing, missingResult) = copyMatching(query(service: "auth", account: "nobody"))

        // Assert

        #expect(found == errSecSuccess)
        #expect(foundResult == nil)
        #expect(missing == errSecItemNotFound)
        #expect(missingResult == nil)
    }

    @Test("値を更新すると新しい値を引け、無い項目の更新は見つからない")
    func update() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "user", data: "token-1"), nil)
        let newValue = [kSecValueData: Data("token-2".utf8)] as CFDictionary

        // Act

        let updated = HometeKeychainShimUpdate(query(service: "auth", account: "user") as CFDictionary, newValue)
        let missing = HometeKeychainShimUpdate(query(service: "auth", account: "nobody") as CFDictionary, newValue)

        // Assert

        #expect(updated == errSecSuccess)
        #expect(missing == errSecItemNotFound)
        let (_, result) = copyMatching(query(service: "auth", account: "user", returnData: true))
        #expect(result as? Data == Data("token-2".utf8))
    }

    @Test("accountを指定すればその項目だけ、serviceだけならそのserviceの項目をすべて消し、無ければ見つからない")
    func delete() {
        // Arrange

        _ = HometeKeychainShimAdd(item(service: "auth", account: "a", data: "1"), nil)
        _ = HometeKeychainShimAdd(item(service: "auth", account: "b", data: "2"), nil)
        _ = HometeKeychainShimAdd(item(service: "auth", account: "c", data: "3"), nil)
        _ = HometeKeychainShimAdd(item(service: "other", account: "a", data: "0"), nil)

        // Act

        let deletedOne = HometeKeychainShimDelete(query(service: "auth", account: "a") as CFDictionary)
        let deletedService = HometeKeychainShimDelete(query(service: "auth", account: nil) as CFDictionary)
        let deletedAgain = HometeKeychainShimDelete(query(service: "auth", account: nil) as CFDictionary)

        // Assert

        #expect(deletedOne == errSecSuccess)
        #expect(deletedService == errSecSuccess)
        #expect(deletedAgain == errSecItemNotFound)
        let (other, _) = copyMatching(query(service: "other", account: "a"))
        #expect(other == errSecSuccess)
    }

    @Test("差し替えを確かめるserviceは、項目が無くても見つかったことにする")
    func probe() {
        // Act

        let (status, result) = copyMatching(
            query(service: HOMETE_KEYCHAIN_SHIM_PROBE_SERVICE, account: nil, returnData: true)
        )

        // Assert

        #expect(status == errSecSuccess)
        #expect(result == nil)
    }

    @Test("差し替わっているかは、起動時にこのライブラリを読み込んだときだけtrueになる")
    func isInterposed() {
        // Arrange

        // テストバンドルにリンクしただけでは差し替わらず、DYLD_INSERT_LIBRARIESで読み込んだときだけ差し替わる
        let insertedLibraries = ProcessInfo.processInfo.environment["DYLD_INSERT_LIBRARIES"] ?? ""
        let expected = insertedLibraries.contains("libHometeKeychainShim.dylib")

        // Act

        let actual = HometeKeychainShimIsInterposed()

        // Assert

        #expect(actual == expected)
    }

}

private extension HometeKeychainShimTests {

    func item(service: String, account: String, data: String) -> CFDictionary {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecValueData: Data(data.utf8),
        ] as CFDictionary
    }

    func query(
        service: String,
        account: String?,
        returnData: Bool = false,
        returnAttributes: Bool = false
    ) -> [CFString: Any] {
        var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
        query[kSecAttrAccount] = account
        if returnData {
            query[kSecReturnData] = true
        }
        if returnAttributes {
            query[kSecReturnAttributes] = true
        }
        return query
    }

    func copyMatching(_ query: [CFString: Any]) -> (OSStatus, CFTypeRef?) {
        var result: CFTypeRef?
        let status = HometeKeychainShimCopyMatching(query as CFDictionary, &result)
        return (status, result)
    }

}
