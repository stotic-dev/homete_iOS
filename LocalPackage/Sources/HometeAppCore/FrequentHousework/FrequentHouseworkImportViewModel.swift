//
//  FrequentHouseworkImportViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// テンプレートの家事をいつもの家事に取り込むシートの状態と操作
///
/// iOSの`FrequentHouseworkImportScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// シートを出すかは呼び出し側（`FrequentHouseworkManagementViewModel`）が持つ。
/// このViewModelは、選んだ候補・無料プランの上限の案内・取り込みを受け持つ。
/// 候補は、テンプレートの曜日の家事と、`FrequentHouseworkStore`のいつもの家事から作る。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class FrequentHouseworkImportViewModel: Identifiable {

    /// シートの外から決まる値
    public struct Context: Equatable, Sendable {

        /// 取り込むグループ。`nil`なら取り込まない
        public var cohabitantId: String?
        /// プレミアムプランを購読中か。取り込める件数が変わる
        public var isPremium: Bool
        /// テンプレートの曜日の家事（取り込みの候補）
        public var templateDays: [HouseworkTemplateDay]

        public init(cohabitantId: String?, isPremium: Bool, templateDays: [HouseworkTemplateDay]) {
            self.cohabitantId = cohabitantId
            self.isPremium = isPremium
            self.templateDays = templateDays
        }

    }

    public struct State: Equatable, Sendable {

        /// 選んでいる候補
        public var selection: FrequentHouseworkImportSelection
        /// 無料プランの上限を案内しているか
        public var isPresentedLimitAlert: Bool
        /// 上限の案内から開いたペイウォールを出しているか
        public var isPresentedPaywall: Bool
        /// 取り込んでいる途中か
        public var isImporting: Bool
        /// 取り込みで起きたエラー。表示を閉じたら`nil`
        public var error: DomainError?

        public init(
            selection: FrequentHouseworkImportSelection = .init(),
            isPresentedLimitAlert: Bool = false,
            isPresentedPaywall: Bool = false,
            isImporting: Bool = false,
            error: DomainError? = nil
        ) {
            self.selection = selection
            self.isPresentedLimitAlert = isPresentedLimitAlert
            self.isPresentedPaywall = isPresentedPaywall
            self.isImporting = isImporting
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// 候補を押した（選ぶ・選ぶのをやめる）
        /// - Parameter title: 候補の名前（`FrequentHouseworkImportCandidate.id`）
        case candidateTapped(title: String)
        case importTapped
        case closeTapped
        /// プラン・グループ・テンプレートが変わった
        case contextChanged(Context)
        /// 上限の案内で「プレミアムプランを見る」を押した
        case upgradeTapped
        case limitAlertDismissed
        case paywallDismissed
        case errorDismissed

    }

    /// 呼び出し側へ返す結果
    public enum Outcome: Equatable, Sendable {

        /// 取り込んだ
        case imported
        case cancelled

    }

    enum Message {

        case action(Action)
        case importFinished(DomainError?)

    }

    public nonisolated let id = UUID()
    public private(set) var state = State()
    public private(set) var context: Context
    /// 結果を返したか、呼び出し側が提示をやめたか。以降に届いた操作は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let store: FrequentHouseworkStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 閉じたら手放す。呼び出し側を握ったままにしないため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

    /// - Parameters:
    ///   - context: シートの外から決まる値
    ///   - store: いつもの家事の正。候補の登録済みの判定・件数の上限・取り込みに使う
    ///   - tasks: 非同期の処理を追跡する
    ///   - onFinish: 取り込み・キャンセルの結果を受け取る。呼び出し側はシートを閉じる。閉じた後は呼ばず、手放す
    public init(
        context: Context,
        store: FrequentHouseworkStore,
        tasks: TaskTracker,
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        self.context = context
        self.store = store
        self.tasks = tasks
        self.onFinish = onFinish
    }

    /// テンプレートの全曜日から集めた、名前で重複を除いた候補
    public var candidates: [FrequentHouseworkImportCandidate] {
        store.context.importCandidates(from: context.templateDays)
    }

    /// 選んでいる候補の名前（登録済みの候補を含む）
    public var checkedTitles: Set<String> {
        state.selection.checkedTitles(in: candidates)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 呼び出し側がシートを閉じたときに呼ぶ。以降の操作を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
    }

}

private extension FrequentHouseworkImportViewModel {

    var limitPolicy: FrequentHouseworkLimitPolicy {
        .init(isPremium: context.isPremium)
    }

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .importFinished(error):
            state.isImporting = false
            if let error {
                state.error = error
            } else {
                finish(.imported)
            }
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .candidateTapped(title):
            toggleCandidate(title: title)

        case .importTapped:
            importSelected()

        case .closeTapped:
            finish(.cancelled)

        case let .contextChanged(context):
            self.context = context

        case .upgradeTapped:
            state.isPresentedLimitAlert = false
            state.isPresentedPaywall = true

        case .limitAlertDismissed:
            state.isPresentedLimitAlert = false

        case .paywallDismissed:
            state.isPresentedPaywall = false

        case .errorDismissed:
            state.error = nil
        }
    }

    func toggleCandidate(title: String) {
        guard let candidate = candidates.first(where: { $0.id == title }) else { return }
        let remainingCount = limitPolicy.remainingCount(currentCount: store.context.items.count)
        switch state.selection.toggling(candidate, remainingCount: remainingCount) {
        case let .changed(selection):
            state.selection = selection

        case .limitReached:
            store.logLimitReached(step: .management)
            state.isPresentedLimitAlert = true

        case .unavailable:
            break
        }
    }

    /// 選んだ候補を取り込む
    /// - Note: 読み込み前・リスナーが止まった後の一覧で判定すると、件数上限や名前の重複をすり抜けてしまう
    func importSelected() {
        guard !state.isImporting, store.loadState == .loaded, let cohabitantId = context.cohabitantId else { return }
        let targets = state.selection.importTargets(from: candidates)
        guard !targets.isEmpty else { return }
        let limitPolicy = limitPolicy
        state.isImporting = true
        tasks.run {
            do {
                try await self.store.importFromTemplate(targets, limitPolicy: limitPolicy, cohabitantId: cohabitantId)
                self.update(.importFinished(nil))
            } catch {
                self.update(.importFinished(DomainError.make(error) ?? .other))
            }
        }
    }

    /// 結果を返す。続けて届いた操作で結果を2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}
