//
//  EmulatorCallableSupport.swift
//  InfraPackage
//

import CryptoKit
import FirebaseAuth
import FirebaseFunctions
import Foundation
import HometeEmulatorClients
import HometeEmulatorSupport
import Testing

/// Functionsのエラーの種類。Functionsのエラーでなければ`nil`
///
/// Clientがドメインのエラーに変換せず、元のエラーのまま返すケースを確かめるときに使う
func functionsErrorCode(of error: (any Error)?) -> FunctionsErrorCode? {
    guard let error = error as NSError?, error.domain == FunctionsErrorDomain else { return nil }
    return FunctionsErrorCode(rawValue: error.code)
}

/// Authのエラーの種類。Authのエラーでなければ`nil`
func authErrorCode(of error: (any Error)?) -> AuthErrorCode? {
    guard let error = error as NSError?, error.domain == AuthErrorDomain else { return nil }
    return AuthErrorCode(rawValue: error.code)
}

/// Sign in with Appleから受け取るものの代わり（署名の無いIDトークンと、そのnonce）
///
/// Authのエミュレーターは署名を確かめないので、Appleの`sub`を変えれば別のAppleアカウントとして扱われる
struct AppleCredentialFixture {

    /// Appleの`sub`。テストごとに名前空間を付け、前に流した分のユーザーと混ざらないようにする
    let subject: String
    let tokenId: String
    let rawNonce: String

    init(subject: String) {
        let rawNonce = UUID().uuidString
        let hashedNonce = SHA256.hash(data: Data(rawNonce.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        self.subject = subject
        self.rawNonce = rawNonce
        tokenId = AuthEmulator.unsignedAppleIDToken(
            subject: subject,
            email: "\(subject)@example.com",
            hashedNonce: hashedNonce,
            issuedAt: .now
        )
    }

}

/// 関数がサーバーの時刻で書いた日時を取り出す。`nil`でなく、呼び出しの前後に収まっていることも確かめる
///
/// 戻り値は期待値に入れて、結果の全体を比べるのに使う。時計の丸め（ミリ秒）の分だけ前後に1秒の幅を持たせる
/// - Parameter calledAt: 関数を呼ぶ直前の時刻
func requireServerTime(
    _ date: Date?,
    calledAt: Date,
    sourceLocation: SourceLocation = #_sourceLocation
) throws -> Date {
    let date = try #require(date, sourceLocation: sourceLocation)
    let window = calledAt.addingTimeInterval(-1) ... Date.now.addingTimeInterval(1)
    #expect(window.contains(date), "サーバーの時刻が呼び出しの前後に無い: \(date)", sourceLocation: sourceLocation)
    return date
}

/// サインインしていない状態からテストを始める
///
/// FirebaseAuthのサインイン中のユーザーはプロセスで1つで、前のテストのユーザーが残る。匿名でサインインすると、
/// 残っている匿名のユーザー（関数でサーバーから消したものを含む）をそのまま使うので、前のテストに結果が左右される。
/// Suiteの`init`で呼び、どのテストも同じ状態から始める
@MainActor
func startSignedOut(sourceLocation: SourceLocation = #_sourceLocation) {
    _ = EmulatorFirebase.configure()
    do {
        try Auth.auth().signOut()
    } catch {
        Issue.record(error, "サインアウトできなかった", sourceLocation: sourceLocation)
    }
}
