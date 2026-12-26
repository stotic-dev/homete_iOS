//
//  FixtureAuthBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// ログイン前と、アカウント連携のシナリオで決める認証の結果
public struct AuthSetup: Sendable {

    /// アカウント連携の結果
    public enum LinkOutcome: Sendable {

        case linked
        /// Appleアカウントがすでに別のアカウントで使われている
        case alreadyInUse
        case fails

    }

    /// サインインしている状態から始めるか。nilならサインインしていない
    public var currentAuth: AccountAuthResult?
    /// 匿名でのサインイン・Apple IDでのログイン・既存のアカウントへの切り替えを失敗させるか
    public var failsSignIn: Bool
    public var link: LinkOutcome

    public init(currentAuth: AccountAuthResult? = nil, failsSignIn: Bool = false, link: LinkOutcome = .linked) {
        self.currentAuth = currentAuth
        self.failsSignIn = failsSignIn
        self.link = link
    }

}

/// Firebase Authの代わりの認証の保存先
///
/// サインインすると、Firebase Authと同じく認証状態のリスナーへ新しい認証を流す。連携してもuidは変わらないので流さない。
/// 流した認証が`AccountAuthStore`に届くまでサインインから戻らない。リスナーの処理はViewModelの処理として追跡されないので、
/// 戻った時点で`currentAuth`が変わっていないと、`settle()`の後に見ても古いままのことがあるため。
/// リスナーは終わらないので、シナリオの後片付けで`finish()`を呼ぶ
final class FixtureAuthBackend: @unchecked Sendable {

    /// 匿名でサインインしたときのアカウントのID
    static let anonymousAccountId = "anonymous"
    /// Apple IDでログインしたときのアカウントのID
    static let appleAccountId = "own"
    /// 連携しようとしたAppleアカウントで使っていたアカウントのID
    static let existingAccountId = "existing"

    private let setup: AuthSetup
    private let lock = NSLock()
    private var continuations: [AsyncStream<AccountAuthResult?>.Continuation] = []
    /// リスナーから認証を受け取ったStoreの、今の認証。流した認証が届いたかを確かめる
    private var appliedAuth: (@MainActor @Sendable () -> AccountAuthResult?)?

    init(setup: AuthSetup) {
        self.setup = setup
    }

    var client: AccountAuthClient {
        makeClient(signOut: { self.publish(nil) })
    }

    /// 認証のStore以外（起動の状態のStore）に渡すClient。本番と同じ実体（このバックエンド）を使う
    ///
    /// 認証のStoreはサインアウトを自分のリスナーで後から受け取るため、届くまでを追跡に載せ、行動テストの`settle()`が待てるようにする。
    /// - Note: 起動の状態のStoreはメインアクターから呼ぶ
    func signOutTrackingClient(_ tasks: TaskTracker) -> AccountAuthClient {
        makeClient(signOut: {
            self.publish(nil)
            MainActor.assumeIsolated {
                tasks.run { await self.waitUntilApplied(nil) }
            }
        })
    }

    private func makeClient(signOut: @escaping @Sendable () -> Void) -> AccountAuthClient {
        AccountAuthClient(
            signIn: { _, _ in try await self.signIn(.init(id: Self.appleAccountId)) },
            signOut: signOut,
            makeListener: { self.makeListener() },
            currentAuth: { self.setup.currentAuth },
            signInAnonymously: { try await self.signIn(.init(id: Self.anonymousAccountId, isAnonymous: true)) },
            linkWithApple: { _, _ in try self.link() },
            signInWithExistingCredential: { _ in try await self.signIn(.init(id: Self.existingAccountId)) },
            deleteAnonymousAccount: {}
        )
    }

    /// リスナーから認証を受け取るStoreを結び付ける
    func observe(_ store: AccountAuthStore) {
        lock.withLock {
            appliedAuth = { [weak store] in store?.currentAuth.result }
        }
    }

    /// 認証状態のリスナーを終わらせる
    func finish() {
        lock.withLock {
            continuations.forEach { $0.finish() }
            continuations = []
        }
    }

}

private extension FixtureAuthBackend {

    func signIn(_ result: AccountAuthResult) async throws -> AccountAuthResult {
        if setup.failsSignIn {
            throw DomainError.noNetwork
        }
        publish(result)
        await waitUntilApplied(result)
        return result
    }

    /// 結び付けたStoreに認証が届くまで待つ
    func waitUntilApplied(_ result: AccountAuthResult?) async {
        guard let appliedAuth = lock.withLock({ appliedAuth }) else { return }
        while await appliedAuth() != result {
            await Task.yield()
        }
    }

    func link() throws -> AccountAuthResult {
        switch setup.link {
        case .linked:
            return .init(id: setup.currentAuth?.id ?? Self.anonymousAccountId)

        case .alreadyInUse:
            throw AccountLinkError.credentialAlreadyInUse(.init(rawValue: "fixture-existing-credential"))

        case .fails:
            throw DomainError.noNetwork
        }
    }

    func makeListener() -> AccountListenerStream {
        let (stream, continuation) = AsyncStream<AccountAuthResult?>.makeStream()
        lock.withLock { continuations.append(continuation) }
        return AccountListenerStream(values: stream, listenerToken: NSObject(), continuation: continuation)
    }

    func publish(_ result: AccountAuthResult?) {
        lock.withLock {
            continuations.forEach { $0.yield(result) }
        }
    }

}
