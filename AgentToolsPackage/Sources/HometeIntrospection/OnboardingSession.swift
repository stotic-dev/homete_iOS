//
//  OnboardingSession.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// オンボーディングの流れと、全ステップを終えたときに入るログイン状態
///
/// iOSでは全ステップを終えると`LaunchStateProxy`へ渡し、RootViewが起動状態を切り替えてホームへ差し替える。
/// CLIはそこまでは動かさず、入るはずのログイン状態を`finished`で見せる
@MainActor
public final class OnboardingSession {

    public let flow: OnboardingFlowViewModel
    /// ログイン中のアカウント。参加確認・P2Pでの登録の代役が、参加したときにグループIDを入れる
    public let accountStore: AccountStore
    public let accountAuthStore: AccountAuthStore

    private let recorder: FinishRecorder

    public convenience init(authInfo: AccountAuthResult, dependencies: OnboardingDependencies, tasks: TaskTracker) {
        self.init(authInfo: authInfo, dependencies: dependencies, tasks: tasks, onFinish: { _ in })
    }

    /// - Parameter onFinish: 全ステップを終えたときに、入るログイン状態を渡す。
    ///   アプリの一番下の代役は、iOSの`LaunchStateProxy`と同じく起動の状態を差し替える
    public init(
        authInfo: AccountAuthResult,
        dependencies: OnboardingDependencies,
        tasks: TaskTracker,
        onFinish: @escaping @MainActor (LoginContext) -> Void
    ) {
        let recorder = FinishRecorder()
        self.recorder = recorder
        accountStore = dependencies.accountStore
        accountAuthStore = dependencies.accountAuthStore
        flow = OnboardingFlowViewModel(
            authInfo: authInfo,
            dependencies: dependencies,
            tasks: tasks,
            onFinish: { context in
                recorder.context = context
                onFinish(context)
            }
        )
    }

    /// 全ステップを終えて入るログイン状態。終えていなければnil
    public var finished: LoginContext? {
        recorder.context
    }

}

@MainActor
private final class FinishRecorder {

    var context: LoginContext?

}
