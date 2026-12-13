//
//  ThanksLiveActivityUseCase.swift
//  LocalPackage
//

import Foundation

/// ありがとうを促すLive Activityを受け取るための、端末側の処理をまとめたUseCase（doc/adr/0073）
///
/// - 受け取れる端末（設定ON・OSで許可・iOS 17.2以上・タイムゾーンが日本時間）では、push-to-startと更新用のトークンを
///   `Account/{uid}/Private/liveActivity`へ登録する。受け取れなくなったらドキュメントごと消す
/// - トークンをサーバーに保存できたら「受け取れる」を端末に保存し、ふりかえり通知（`DailyCompletionReminderUseCase`）を止める
/// - 表示中のLive Activityの進み具合を、家事の一覧から数えた件数に合わせる。伝え終えたら数分後に消えるよう終了する
/// - 0:00の終了が届かなかったときに備えて、前日以前のLive Activityを終了する
///
/// 呼び出し元（前面復帰・ログイン・トークンの受け取り・設定の切り替え・ログアウト）は互いに関係なく届く。
/// 処理の途中の`await`で別の処理が割り込むと、消したトークンを書き戻すなど食い違うため、**1つずつ順番に**走らせる。
public actor ThanksLiveActivityUseCase {

    /// 伝え終えたあと、ロック画面に残しておく時間
    static let completedDismissalDelay: TimeInterval = 5 * 60

    private let liveActivityClient: ThanksLiveActivityClient
    private let tokenClient: LiveActivityTokenClient
    private let preferenceClient: ThanksLiveActivityPreferenceClient
    private let accountAuthClient: AccountAuthClient
    private let analyticsClient: AnalyticsClient
    private let dailyCompletionReminderUseCase: DailyCompletionReminderUseCase
    private let timeZone: @Sendable () -> TimeZone
    private let calendar: @Sendable () -> Calendar
    /// トークンの保存・削除を待つ上限
    /// - Note: オフラインだとサーバーの応答が返らないため、待ちきれなければ保存できなかったものとして扱う
    private let writeTimeout: Duration
    /// ログアウトのときに、トークンの削除を待つ上限。ユーザーを待たせるため短くする
    private let logOutDeletionTimeout: Duration

    /// 受け取った最新のpush-to-startのトークン
    /// - Note: ログイン前・設定OFFの間にも届くため、登録できるようになるまで持っておく
    private var latestPushToStartToken: String?
    /// 最後にサーバーへ保存できたアカウントとpush-to-startのトークン。同じものを前面に来るたびに書かないようにする
    private var savedPushToStartToken: SavedToken?
    /// 最後に家事の一覧から数えた、今日の進み具合
    /// - Note: アプリを開いている間の家事の一覧で数えたものだけを持つ。バックグラウンドに入ると同居人の操作が一覧に届かず
    ///         古くなるため、`enterBackground`で捨てる（古い「伝え終えた」で、後から開始されたものを終了させないため）
    private var latestProgress: DatedProgress?
    /// トークンの購読。アプリが動いている間は止めないが、止める導線として`stopObserving`を用意している
    private var observationTasks: [Task<Void, Never>] = []
    /// 最後に積んだ処理。次の処理はこれを待ってから走る
    private var lastOperation: Task<Void, Never>?

    public init(
        liveActivityClient: ThanksLiveActivityClient,
        tokenClient: LiveActivityTokenClient,
        preferenceClient: ThanksLiveActivityPreferenceClient,
        accountAuthClient: AccountAuthClient,
        analyticsClient: AnalyticsClient,
        dailyCompletionReminderUseCase: DailyCompletionReminderUseCase,
        timeZone: @escaping @Sendable () -> TimeZone = { .current },
        calendar: @escaping @Sendable () -> Calendar = { .autoupdatingCurrent },
        writeTimeout: Duration = .seconds(10),
        logOutDeletionTimeout: Duration = .seconds(3)
    ) {
        self.liveActivityClient = liveActivityClient
        self.tokenClient = tokenClient
        self.preferenceClient = preferenceClient
        self.accountAuthClient = accountAuthClient
        self.analyticsClient = analyticsClient
        self.dailyCompletionReminderUseCase = dailyCompletionReminderUseCase
        self.timeZone = timeZone
        self.calendar = calendar
        self.writeTimeout = writeTimeout
        self.logOutDeletionTimeout = logOutDeletionTimeout
    }

    /// トークンの受け取りを始める
    ///
    /// push-to-startで開始されると、OSはアプリをバックグラウンドで起こして更新用トークンを渡す。
    /// 画面を組み立てる前に受け取れるよう、起動時（`AppDelegate`）に呼ぶ。2回目以降の呼び出しは何もしない。
    public func startObserving() {
        guard observationTasks.isEmpty, liveActivityClient.isSupported() else { return }

        let pushToStartTokens = liveActivityClient.pushToStartTokens()
        let updateTokens = liveActivityClient.updateTokens()
        observationTasks = [
            Task {
                for await token in pushToStartTokens {
                    await self.receivePushToStartToken(token)
                }
            },
            Task {
                for await token in updateTokens {
                    await self.receiveUpdateToken(token)
                }
            },
        ]
    }

    /// トークンの受け取りをやめる
    public func stopObserving() {
        observationTasks.forEach { $0.cancel() }
        observationTasks = []
    }

    /// 受け取れるかどうかを判定し直し、トークンの登録・削除と、前日以前のLive Activityの終了をする
    /// - Note: ログインしたとき・前面に来たときに呼ぶ
    public func refresh(now: Date) async {
        await serialized { await $0.performRefresh(now: now) }
    }

    /// 家事の一覧から数えた進み具合を、表示中の今日のLive Activityに反映する
    /// - Note: 伝え終えたら一周したリングに変え、数分後に消えるよう終了する
    public func syncProgress(_ progress: ThanksReminderProgress, now: Date) async {
        await serialized { useCase in
            useCase.latestProgress = .init(day: ThanksReminderDay(containing: now), progress: progress)
            await useCase.apply(progress, now: now, accountId: useCase.accountAuthClient.currentAuth()?.id)
        }
    }

    /// バックグラウンドに入ったら、数えておいた進み具合を捨てる
    ///
    /// バックグラウンドの間は家事のリスナーが止まり、同居人が完了した家事が件数に入らない。数えておいた件数のまま、
    /// 後から開始されたLive Activity（21:00のpush-to-start）に当てると、まだ伝えていない家事があるのに終了してしまう。
    /// 次に前面で件数が変わったときに数え直したものだけを使う。
    public func enterBackground() async {
        await serialized { $0.latestProgress = nil }
    }

    /// 通知設定画面に出す状態を返す
    public func loadSettingState() async -> ThanksLiveActivitySettingState {
        await .init(
            isAvailable: isAvailable(),
            isEnabled: preferenceClient.loadIsEnabled(),
            areActivitiesEnabled: liveActivityClient.areActivitiesEnabled()
        )
    }

    /// Live Activityを受け取るかどうかを保存し、トークンを登録し直す
    public func updateIsEnabled(_ isEnabled: Bool, now: Date) async -> ThanksLiveActivitySettingState {
        await serialized { useCase in
            await useCase.preferenceClient.saveIsEnabled(isEnabled)
            useCase.analyticsClient.log(.thanksLiveActivity(.settingChanged(isEnabled: isEnabled)))
            await useCase.performRefresh(now: now)
        }
        return await loadSettingState()
    }

    /// ログアウトの前に、表示中のLive Activityを終了してトークンを消す
    ///
    /// ルールで本人しか消せないため、`signOut()`の前に呼ぶ。消しきれなくても（オフラインなど）ログアウトは止めない。
    /// 残ったトークンには、サーバーが無効と分かった時点で消すまで、前のアカウントのLive Activityが届くことがある。
    public func prepareForLogOut(now: Date) async {
        await serialized { useCase in
            if let accountId = useCase.accountAuthClient.currentAuth()?.id {
                await useCase.deleteTokens(accountId: accountId, timeout: useCase.logOutDeletionTimeout)
            }
            await useCase.performSignedOutCleanup(now: now)
        }
    }

    /// サインアウトした後に、端末に残ったものを片付ける
    ///
    /// 設定画面のログアウトのほか、退会・アカウントの取得失敗・匿名のアカウントからの切り替えでもサインアウトする。
    /// サインアウトした後はトークンを消せないので（サーバーの`deleteuserdata`などに任せる）、端末の表示と判定だけを戻す。
    public func handleSignedOut(now: Date) async {
        await serialized { await $0.performSignedOutCleanup(now: now) }
    }

}

// MARK: - トークンの受け取り

extension ThanksLiveActivityUseCase {

    /// push-to-startのトークンを受け取る
    /// - Note: `startObserving`が流す。テストから直接呼べるよう`internal`にしている
    func receivePushToStartToken(_ token: String, now: Date = .now) async {
        await serialized { useCase in
            useCase.latestPushToStartToken = token
            await useCase.performRefresh(now: now)
        }
    }

    /// 開始されたLive Activityの更新用トークンを受け取る
    /// - Note: `startObserving`が流す。テストから直接呼べるよう`internal`にしている
    func receiveUpdateToken(_ updateToken: ThanksLiveActivityUpdateToken, now: Date = .now) async {
        await serialized { await $0.performReceiveUpdateToken(updateToken, now: now) }
    }

}

// MARK: - 直列化

private extension ThanksLiveActivityUseCase {

    /// 前に積んだ処理が終わってから走らせる
    /// - Important: 積んだ処理の中から`serialized`を呼ぶと、自分の終わりを待って止まる。中では`perform…`を呼ぶ
    func serialized(_ operation: @escaping @Sendable (isolated ThanksLiveActivityUseCase) async -> Void) async {
        let previous = lastOperation
        let task = Task {
            await previous?.value
            await operation(self)
        }
        lastOperation = task
        await task.value
    }

}

// MARK: - 判定

private extension ThanksLiveActivityUseCase {

    struct SavedToken: Equatable {

        let accountId: String
        let token: String

    }

    struct DatedProgress: Equatable {

        let day: ThanksReminderDay
        let progress: ThanksReminderProgress

    }

    /// 設定の項目を出す端末か
    /// - Note: 表示は日本時間の21:00〜0:00に固定しているため、日本時間の端末だけを対象にする
    func isAvailable() -> Bool {
        liveActivityClient.isSupported() && timeZone().identifier == "Asia/Tokyo"
    }

    /// トークンを登録してよいか
    func canRegisterToken() async -> Bool {
        guard isAvailable(), liveActivityClient.areActivitiesEnabled() else { return false }
        return await preferenceClient.loadIsEnabled()
    }

    func performRefresh(now: Date) async {
        let accountId = accountAuthClient.currentAuth()?.id
        let wasReceivable = await preferenceClient.loadIsReceivable()
        let isReceivable: Bool

        if await canRegisterToken() {
            isReceivable = await registerPushToStartToken(accountId: accountId)
            await endActivities(notOn: ThanksReminderDay(containing: now), accountId: isReceivable ? accountId : nil)
            if let latestProgress, latestProgress.day == ThanksReminderDay(containing: now) {
                await apply(latestProgress.progress, now: now, accountId: accountId)
            }
        } else {
            isReceivable = false
            await endAllActivities()
            // 一度も登録していない端末で、前面に来るたびに削除を書かないようにする。
            // 待ちきれなかった書き込みも後から届くため、書き込もうとしたことがあれば消す
            let mayHaveStoredTokens = await preferenceClient.loadMayHaveStoredTokens()
            if wasReceivable || savedPushToStartToken != nil || mayHaveStoredTokens, let accountId {
                await deleteTokens(accountId: accountId, timeout: writeTimeout)
            }
        }

        await updateIsReceivable(isReceivable, previous: wasReceivable, now: now)
    }

    func performReceiveUpdateToken(_ updateToken: ThanksLiveActivityUpdateToken, now: Date) async {
        guard await canRegisterToken(), let accountId = accountAuthClient.currentAuth()?.id else { return }

        await preferenceClient.saveMayHaveStoredTokens(true)
        let tokenClient = tokenClient
        do {
            try await withTimeout(writeTimeout) {
                try await tokenClient.saveUpdateToken(accountId, updateToken.token)
            }
        } catch {
            print("failed to save live activity update token: \(error)")
        }
        // アプリを開いている間に開始されたときは、数えておいた件数をすぐに出す
        if let latestProgress, latestProgress.day == ThanksReminderDay(containing: now),
           updateToken.activity.day == latestProgress.day.value {
            await apply(latestProgress.progress, now: now, accountId: accountId)
        }
    }

    func performSignedOutCleanup(now: Date) async {
        await endAllActivities()
        savedPushToStartToken = nil
        latestProgress = nil
        let wasReceivable = await preferenceClient.loadIsReceivable()
        await updateIsReceivable(false, previous: wasReceivable, now: now)
    }

}

// MARK: - トークン

private extension ThanksLiveActivityUseCase {

    /// push-to-startのトークンをサーバーに保存する
    /// - Returns: 保存できた（受け取れる端末になった）か。保存できなかった端末にはふりかえり通知を出し続ける
    func registerPushToStartToken(accountId: String?) async -> Bool {
        guard let accountId, let token = latestPushToStartToken else { return false }

        let saving = SavedToken(accountId: accountId, token: token)
        guard saving != savedPushToStartToken else { return true }

        // 待ちきれずに諦めても書き込みは後から届くため、書き込む前に「残っているかもしれない」を残す
        await preferenceClient.saveMayHaveStoredTokens(true)
        let tokenClient = tokenClient
        do {
            try await withTimeout(writeTimeout) {
                try await tokenClient.savePushToStartToken(accountId, token)
            }
            savedPushToStartToken = saving
            return true
        } catch {
            print("failed to save live activity push to start token: \(error)")
            return false
        }
    }

    func deleteTokens(accountId: String, timeout: Duration) async {
        savedPushToStartToken = nil
        let tokenClient = tokenClient
        do {
            try await withTimeout(timeout) {
                try await tokenClient.delete(accountId)
            }
        } catch {
            print("failed to delete live activity tokens: \(error)")
        }
        // 削除も待ちきれなければ後から届き、先に溜まった書き込みの後に消すので、待てたかに関係なく消したものとする
        await preferenceClient.saveMayHaveStoredTokens(false)
    }

    func deleteUpdateToken(accountId: String?) async {
        guard let accountId else { return }
        let tokenClient = tokenClient
        do {
            try await withTimeout(writeTimeout) {
                try await tokenClient.deleteUpdateToken(accountId)
            }
        } catch {
            print("failed to delete live activity update token: \(error)")
        }
    }

    func updateIsReceivable(_ isReceivable: Bool, previous: Bool, now: Date) async {
        await preferenceClient.saveIsReceivable(isReceivable)
        guard isReceivable != previous else { return }
        // 受け取れるかどうかが変わったら、ふりかえり通知の予約をそろえる
        await dailyCompletionReminderUseCase.rescheduleToday(now: now, calendar: calendar())
    }

}

// MARK: - 表示中のLive Activity

private extension ThanksLiveActivityUseCase {

    /// 今日のLive Activityに進み具合を反映する
    /// - Note: アプリから終了させるのは、ありがとうを伝えられる家事があり、すべて伝え終えたときだけにする。
    ///         分母が0のとき（アプリの家事の一覧への反映が遅れている・同居人が完了を取り消した）に終了すると、
    ///         サーバーが開始したものを取り返せない形で消してしまうため
    func apply(_ progress: ThanksReminderProgress, now: Date, accountId: String?) async {
        let today = ThanksReminderDay(containing: now).value
        for activity in await liveActivityClient.activities() where activity.day == today {
            if progress.totalCount > 0, progress.isCompleted {
                await liveActivityClient.end(
                    activity.id,
                    progress,
                    .after(now.addingTimeInterval(Self.completedDismissalDelay))
                )
                await deleteUpdateToken(accountId: accountId)
            } else if progress.totalCount > 0, activity.progress != progress {
                await liveActivityClient.update(activity.id, progress)
            }
        }
    }

    /// 0:00の終了が届かなかった、前日以前のLive Activityを終了する
    /// - Parameter accountId: 更新用トークンを消すアカウント。`nil`なら消さない
    func endActivities(notOn day: ThanksReminderDay, accountId: String?) async {
        let activities = await liveActivityClient.activities()
        let staleActivities = activities.filter { $0.day != day.value }
        guard !staleActivities.isEmpty else { return }

        for activity in staleActivities {
            await liveActivityClient.end(activity.id, nil, .immediate)
        }
        // 今日のLive Activityが出ていれば、その更新用トークンは0:00の終了に使うため残す
        guard !activities.contains(where: { $0.day == day.value }) else { return }
        await deleteUpdateToken(accountId: accountId)
    }

    func endAllActivities() async {
        for activity in await liveActivityClient.activities() {
            await liveActivityClient.end(activity.id, nil, .immediate)
        }
    }

}
