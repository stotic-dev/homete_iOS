//
//  AgentSession.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// CLI・行動テストが動かす画面のViewModelと、それが使うStore
///
/// iOSでは`AppTabView`がStoreを組み立て、各画面がViewModelを作る。ここでは同じViewModelを
/// fixtureの依存で組み立てる（`HometeScenarioSupport`の`Scenario`）。
///
/// 一番下の画面はシナリオごとに選ぶ。家事・テンプレート・いつもの家事から開く共通のシートは、
/// 開く元の画面を代役（`MemoEditHosting`）にして動かす。
@MainActor
public final class AgentSession {

    /// 一番下に出している画面
    ///
    /// 画面ごとに、今の画面の名前・状態・実行できる操作の求め方を持つ。画面ごとの作り方（`.today(_:)`など）は、
    /// その画面の操作と同じファイル（`AppIntrospector+Xxx.swift`）に置く。
    /// 画面を足しても、`AppIntrospector`の分岐を足さずに済むようにしている
    public struct Root {

        /// 一番上の画面の名前
        let screen: @MainActor (AppIntrospector) -> ScreenName
        /// 今の画面・状態。2つ目の引数は、一番上の画面で実行できる操作
        let snapshot: @MainActor (AppIntrospector, [ActionDescriptor]) -> AppSnapshot
        /// 一番上の画面（と、それを出している親）で実行できる操作
        let actions: @MainActor (AppIntrospector) -> [AppIntrospector.AvailableAction]
        /// ViewModelの処理が終わった後に進める、iOSの`onDismiss`にあたる処理。無ければ`nil`
        let didSettle: (@MainActor (AppIntrospector) -> Void)?
        /// pushで開いたとき、今ナビゲーションバーの戻るボタンを押せるか（doc/adr/0086）
        ///
        /// シート・アラート・確認を出している間や、戻るボタンを隠している間は`false`を返す。
        /// `nil`なら、pushで重ねる側は戻る操作を足さない（pushで開かない画面と、自分で戻る操作を並べる画面）
        let canGoBack: (@MainActor (AppIntrospector) -> Bool)?
        /// タブの中身にしたとき、今タブバーまで覆う画面（全画面・シート・アラート・確認）を出しているか（doc/adr/0086）
        ///
        /// iOSでは、タブの中身が全画面・シート・アラートを出している間はタブバーを押せない。画面の名前はアラート中も変わらないので、
        /// 覆っているかは画面自身が答える。`nil`なら答えていない（タブの中身にしない画面）ので、覆っているとみなす
        let coversTabBar: (@MainActor (AppIntrospector) -> Bool)?
        /// タブの中身にしたとき、タブを切り替えて出た（`true`）・隠れた（`false`）ときの処理（doc/adr/0086）
        ///
        /// iOSの`TabView`は、タブを切り替えると隠れるタブの中身に`onDisappear`を、出るタブの中身に`onAppear`を送り、`.task`をやり直す。
        /// 届くのは一番上に出ている画面だけなので、重ねた画面があれば一番上の画面が受け取る。受け取った画面も、自分の上に
        /// 分析画面・シートなどを出していれば、隠れているものへは送らない
        let tabVisibilityChanged: (@MainActor (AppIntrospector, _ isVisible: Bool) -> Void)?

        init(
            screen: @escaping @MainActor (AppIntrospector) -> ScreenName,
            snapshot: @escaping @MainActor (AppIntrospector, [ActionDescriptor]) -> AppSnapshot,
            actions: @escaping @MainActor (AppIntrospector) -> [AppIntrospector.AvailableAction],
            didSettle: (@MainActor (AppIntrospector) -> Void)? = nil,
            canGoBack: (@MainActor (AppIntrospector) -> Bool)? = nil,
            coversTabBar: (@MainActor (AppIntrospector) -> Bool)? = nil,
            tabVisibilityChanged: (@MainActor (AppIntrospector, _ isVisible: Bool) -> Void)? = nil
        ) {
            self.screen = screen
            self.snapshot = snapshot
            self.actions = actions
            self.didSettle = didSettle
            self.canGoBack = canGoBack
            self.coversTabBar = coversTabBar
            self.tabVisibilityChanged = tabVisibilityChanged
        }

    }

    /// 一番下に置く、ありがとうを伝えられる家事の一覧
    ///
    /// 今日と過去は、並べる家事の求め方だけが違う同じViewModel（型の引数が違う）
    public enum ThanksTargetListRoot {

        /// ありがとうを伝えられる今日の家事の一覧（ダッシュボードはまだViewModelになっていない）
        case today(TodayThanksTargetListViewModel)
        /// 過去のありがとう漏れの一覧
        case past(PastThanksTargetListViewModel)

    }

    /// 一番下に置く、設定画面のどれか
    public enum SettingRoot {

        /// 設定画面（メニュー）
        case menu(any SettingHosting)
        /// 設定画面の「通知設定」
        case notification(any SettingNotificationHosting)
        /// 設定画面のデバッグメニュー（DEBUGビルドでだけ設定画面に並ぶ）
        case debugMenu(any DebugMenuHosting)

    }

    /// 一番下に置く、認証まわりの画面
    public enum AuthRoot {

        /// ログイン前の説明画面。`AccountAuthStore`はサインインした結果を見せるのに使う
        case welcome(WelcomeViewModel, AccountAuthStore)
        /// アカウント連携の画面を開く元の画面
        case accountLink(any AccountLinkHosting)
        /// アカウント登録直後のオンボーディング
        case onboarding(OnboardingSession)

    }

    public let root: Root
    public let houseworkListStore: HouseworkListStore
    /// ViewModelが始めた非同期の処理
    public let tasks: TaskTracker
    /// 外部依存の向き先ごとの、書き込みの反映を待つ処理
    ///
    /// iOSでは家事のリスナーが書き込んだ家事を届けるが、シナリオの環境は購読しない。書き込んだ後に一覧を取り直さない操作
    /// （メモの保存・別の日へまわす）も反映されるよう、書き込みがサーバーに届くのを待ち、サーバーから家事を取り直して
    /// Storeへ届ける処理を渡す（fixtureもエミュレーターも`ScenarioStoreRefresher`）
    private let waitForBackend: (@MainActor () async -> Void)?

    /// - Parameter waitForBackend: 外部依存の書き込みや購読の反映を待つ処理
    public init(
        root: Root,
        houseworkListStore: HouseworkListStore,
        tasks: TaskTracker,
        waitForBackend: (@MainActor () async -> Void)? = nil
    ) {
        self.root = root
        self.houseworkListStore = houseworkListStore
        self.tasks = tasks
        self.waitForBackend = waitForBackend
    }

    /// ViewModelが始めた非同期の処理がすべて終わり、書き込んだ家事がStoreに届くまで待つ
    ///
    /// 外部依存の反映を待つ処理（`waitForBackend`）があれば、それを待ったあと、反映を受けて始まった処理もまた待つ。
    ///
    /// - Note: `HouseworkListStore`は書き込んだ家事を`HouseworkManager`（actor）の通知から受け取るので、
    ///         処理が終わった後にMainActorの順番を譲って、通知を受け取る処理を先に進める。
    ///         通知の経路にactorの移り先が増えて行動テストが不安定になったら、`yieldCountForStoreUpdates`を増やす
    ///         通知を受けて新しい処理が始まること（テンプレートの監視から始まる読み込み直しなど）もあるので、
    ///         順番を譲った後に追跡中の処理が残っていれば、それも終わるまで待ち直す
    public func settle() async {
        await settleTasks()
        guard let waitForBackend else { return }
        await waitForBackend()
        await settleTasks()
    }

    /// 条件が満たされるまで、`settle()`をくり返して待つ
    ///
    /// 操作のあと、非同期に進む変化（Functionsの呼び出しの結果を画面に反映するなど）を確かめるときに使う。
    /// fixtureでは変化が同期的に起きるので、最初の`settle()`で決まる。
    /// - Note: シナリオの環境はFirestoreを購読しない（`Scenario.makeEnvironment`）。サーバー側だけで起きた変化
    ///         （パートナーの操作やFunctionsが書いたドキュメント）は画面に届かないので、この関数では待てない
    /// - Parameters:
    ///   - timeout: 待つ上限。過ぎたら、条件が満たされていなくても返る
    ///   - condition: 待つ条件
    /// - Returns: 条件が満たされたか
    public func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while true {
            await settle()
            if condition() {
                return true
            }
            guard clock.now < deadline else {
                return false
            }
            try? await Task.sleep(for: Self.waitUntilInterval)
        }
    }

}

private extension AgentSession {

    /// 追跡中の処理を待ち、Storeに通知が届くまで順番を譲る。その間に始まった処理があれば、無くなるまで繰り返す
    func settleTasks() async {
        repeat {
            await tasks.waitUntilIdle()
            for _ in 0 ..< Self.yieldCountForStoreUpdates {
                await Task.yield()
            }
        } while tasks.hasPendingWork
    }

    /// 書き込みの後、Storeに通知が届くまでにMainActorの順番を譲る回数
    static let yieldCountForStoreUpdates = 20

    /// `waitUntil`が条件を確かめ直す間隔
    static let waitUntilInterval = Duration.milliseconds(50)

}
