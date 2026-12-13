//
//  AsyncTimeout.swift
//  LocalPackage
//

import Foundation

/// 処理が上限の時間までに終わらなかったときのエラー
struct AsyncTimeoutError: Error, Equatable {}

/// 処理が上限の時間までに終わらなければ、待つのをやめて`AsyncTimeoutError`を投げる
///
/// Firestoreの書き込みはキャンセルを見ないため、タスクグループで競わせると子タスクの終わりを待ってしまい打ち切れない。
/// そのため処理は構造化されていない`Task`で走らせ、先に終わった方で再開する。
/// - Note: 処理そのものは取り消さない（Firestoreの書き込みは取り消せない）。打ち切った後も裏で走り続ける
func withTimeout(
    _ timeout: Duration,
    operation: @escaping @Sendable () async throws -> Void
) async throws {
    let resumer = ResumeOnce()
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        resumer.set(continuation)
        Task {
            do {
                try await operation()
                resumer.resume(with: .success(()))
            } catch {
                resumer.resume(with: .failure(error))
            }
        }
        Task {
            try? await Task.sleep(for: timeout)
            resumer.resume(with: .failure(AsyncTimeoutError()))
        }
    }
}

/// 継続を1回だけ再開する
private final class ResumeOnce: @unchecked Sendable {

    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?

    func set(_ continuation: CheckedContinuation<Void, Error>) {
        lock.withLock { self.continuation = continuation }
    }

    /// - Returns: このときに再開したか（すでに再開していれば`false`）
    @discardableResult
    func resume(with result: Result<Void, Error>) -> Bool {
        let continuation = lock.withLock {
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        continuation?.resume(with: result)
        return continuation != nil
    }

}
