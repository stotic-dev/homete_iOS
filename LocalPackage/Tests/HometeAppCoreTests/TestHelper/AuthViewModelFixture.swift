//
//  AuthViewModelFixture.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain

/// Appleのシートから受け取るサインインの情報
let authSignInResult = SignInWithAppleResult(tokenId: "testTokenId", nonce: "testNonce", authorizationCode: "testCode")

/// すでに別のアカウントで使われていたAppleアカウントの認証情報
let authExistingCredential = ExistingAccountCredential(rawValue: "existingCredential")

/// ウェルカム・ログイン・アカウント連携のテストで使う、認証との境界（`AccountAuthClient`）を差し替えたStore
///
/// 呼ばれた操作と、送ったAnalyticsのイベントを記録する
@MainActor
struct AuthViewModelFixture {

    let tasks = TaskTracker()
    let accountAuthStore: AccountAuthStore
    /// `AccountAuthClient`に届いた操作
    let calls: TestBox<[AuthCall]>
    let events: TestBox<[AnalyticsEvent]>
    /// `events`に記録するAnalytics。Storeと同じものをViewModelにも渡す
    let analyticsClient: AnalyticsClient

    /// - Parameters:
    ///   - failing: 失敗させる操作と、そのとき投げるエラー
    init(failing: [AuthCall: any Error]) {
        let calls = TestBox(value: [AuthCall]())
        let events = TestBox(value: [AnalyticsEvent]())
        let analyticsClient = AnalyticsClient(log: { events.value.append($0) })
        @Sendable func perform(_ call: AuthCall) throws {
            calls.value.append(call)
            if let error = failing[call] {
                throw error
            }
        }
        accountAuthStore = AccountAuthStore(
            accountAuthClient: .init(
                signIn: { tokenId, nonce in
                    try perform(.signIn(tokenId: tokenId, nonce: nonce))
                    return .init(id: "appleAccountId")
                },
                signInAnonymously: {
                    try perform(.signInAnonymously)
                    return .init(id: "anonymousAccountId", isAnonymous: true)
                },
                linkWithApple: { tokenId, nonce in
                    try perform(.linkWithApple(tokenId: tokenId, nonce: nonce))
                    return .init(id: "anonymousAccountId")
                },
                signInWithExistingCredential: { _ in
                    try perform(.signInWithExistingCredential)
                    return .init(id: "existingAccountId")
                },
                deleteAnonymousAccount: {
                    try perform(.deleteAnonymousAccount)
                }
            ),
            analyticsClient: analyticsClient
        )
        self.calls = calls
        self.events = events
        self.analyticsClient = analyticsClient
    }

}

/// `AccountAuthClient`に届いた操作
enum AuthCall: Hashable {

    case signIn(tokenId: String, nonce: String)
    case signInAnonymously
    case linkWithApple(tokenId: String, nonce: String)
    case signInWithExistingCredential
    case deleteAnonymousAccount

}
