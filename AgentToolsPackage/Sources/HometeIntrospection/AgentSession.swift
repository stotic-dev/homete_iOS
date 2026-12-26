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
    public enum Root {

        /// ダッシュボードの「今日の家事」
        case today(TodayHouseworkViewModel)
        /// 家事メモの編集シートを開く元の画面
        case memoEdit(any MemoEditHosting)
        /// 家事テンプレートの画面
        case houseworkTemplate(HouseworkTemplateViewModel)
        /// 家事詳細を開く元の画面
        case houseworkDetail(any HouseworkDetailHosting)
        /// 設定画面から開くプロフィール設定。`AccountStore`はほかの画面が読む自分のアカウント
        case profileSetting(ProfileSettingViewModel, AccountStore)
        /// いつもの家事の管理画面
        case frequentHousework(FrequentHouseworkManagementViewModel)
        /// 家事の登録シートを開く元の画面
        case registerHousework(any RegisterHouseworkHosting)
        /// ダッシュボード。今日の家事・貢献度のサマリーカード・やり残している家事を子に持ち、分析画面はカードから出す
        /// - Parameter calendar: やり残している家事の日付・分析画面の期間を日付で出すのに使う
        case dashboard(DashboardViewModel, calendar: Calendar)
        /// ありがとうを伝えられる家事の一覧（今日・過去）。開く元の代役は置かない
        case thanksTargetList(ThanksTargetListRoot, calendar: Calendar)
        /// ペイウォールを開く元の画面
        case paywall(any PaywallHosting)
        /// 家事ボード
        /// - Parameter calendar: 日付を`yyyy-MM-dd`で読み書きするのに使う
        case houseworkBoard(HouseworkBoardViewModel, calendar: Calendar)
        /// 今日の未完了の家事の一覧（ダッシュボードの「もっと見る」からpushで開く）
        case incompleteHouseworkList(IncompleteHouseworkListViewModel, calendar: Calendar)
        /// 設定画面（メニュー）・通知設定。開く元の代役は置かない
        case setting(SettingRoot)
        /// お知らせの一覧を開く元の画面（ダッシュボードのベル）
        case announcementList(any AnnouncementListHosting)
        /// サブスクリプション管理の画面（設定からpushで開いた状態）
        case subscriptionManagement(any SubscriptionManagementHosting)
        /// ログイン前の説明画面と、アカウント連携の画面
        case auth(AuthRoot)
        /// 問い合わせの一覧（設定からpushで開いた状態）と、そこから積んだ詳細
        case inquiry(any InquiryHosting)
        /// 招待リンクからグループに参加する画面を開く元の画面
        case cohabitantJoin(any CohabitantJoinHosting)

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
