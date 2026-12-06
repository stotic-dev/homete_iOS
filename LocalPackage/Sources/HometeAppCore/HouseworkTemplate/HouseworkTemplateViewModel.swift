//
//  HouseworkTemplateViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事テンプレートの画面（一覧と、pushで開く家事の詳細）の状態と操作
///
/// iOSの`HouseworkTemplateScreen`とCLI・行動テストが同じものを使う（doc/adr/0072、doc/adr/0079）。
/// テンプレートの内容の正は`HouseworkTemplateListStore`で、ここでは編集中の下書きと、保存の楽観ロックに使うバージョンを持つ。
/// 同時に編集しているメンバーとバージョンの監視は、このViewModelだけが持つ`HouseworkTemplateEditStore`に任せ、
/// 変化はStoreのコールバックから`Message`で受け取る。
/// 家事の追加・編集モーダル（`itemEdit`）を出すかは、このViewModelを唯一の正にする。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class HouseworkTemplateViewModel {

    /// 画面の外から決まる値
    public struct Context: Equatable, Sendable {

        /// 操作している本人
        public var account: Account
        public var members: CohabitantMemberList
        /// プレミアムプランを購読中か。メモの上限と広告の表示が変わる
        public var isPremium: Bool
        /// 広告を出す設定か（Remote Config）
        public var isAdsEnabled: Bool

        public init(account: Account, members: CohabitantMemberList, isPremium: Bool, isAdsEnabled: Bool) {
            self.account = account
            self.members = members
            self.isPremium = isPremium
            self.isAdsEnabled = isAdsEnabled
        }

    }

    /// pushで開いた家事の詳細
    public struct Detail: Equatable, Sendable {

        public var item: HouseworkTemplateItem
        public var recurrence: HouseworkRecurrence

        public init(item: HouseworkTemplateItem, recurrence: HouseworkRecurrence) {
            self.item = item
            self.recurrence = recurrence
        }

    }

    public struct State: Equatable, Sendable {

        /// 画面を開いたとき・保存したとき・最新を読み直したときのテンプレート。未保存の変更と競合の判定に使う。読み込む前は`nil`
        public var initialDraft: HouseworkTemplateDraft?
        /// 編集中のテンプレート
        public var editingDraft: HouseworkTemplateDraft
        /// 同時に編集しているメンバーと、保存の楽観ロックに使うバージョン
        public var editorContext: TemplateEditorContext
        /// pushで開いている詳細の家事のID。開いていなければ`nil`
        public var detailItemId: HouseworkTemplateItem.ItemId?
        /// 他のメンバーの保存と競合したので、変更を破棄するかの確認を出しているか
        public var isPresentedConflictAlert: Bool
        /// 未保存の変更があるのに閉じようとしたので、閉じるかの確認を出しているか
        public var isPresentedCloseConfirm: Bool
        /// 編集前の状態に戻すかの確認を出しているか
        public var isPresentedResetConfirm: Bool
        /// 広告を消す案内から開いたペイウォールを出しているか
        public var isPresentedPaywall: Bool
        /// 読み込みをやり直している途中か
        public var isRetrying: Bool
        /// 保存・作成・読み直しで起きたエラー。表示を閉じたら`nil`
        public var error: DomainError?
        /// 画面を閉じたか。iOSではこれを見て画面を閉じる
        public var isDismissed: Bool

        public init(
            initialDraft: HouseworkTemplateDraft? = nil,
            editingDraft: HouseworkTemplateDraft = .init(),
            editorContext: TemplateEditorContext = .init(currentActiveEditors: [], currentTemplateVersion: .zero),
            detailItemId: HouseworkTemplateItem.ItemId? = nil,
            isPresentedConflictAlert: Bool = false,
            isPresentedCloseConfirm: Bool = false,
            isPresentedResetConfirm: Bool = false,
            isPresentedPaywall: Bool = false,
            isRetrying: Bool = false,
            error: DomainError? = nil,
            isDismissed: Bool = false
        ) {
            self.initialDraft = initialDraft
            self.editingDraft = editingDraft
            self.editorContext = editorContext
            self.detailItemId = detailItemId
            self.isPresentedConflictAlert = isPresentedConflictAlert
            self.isPresentedCloseConfirm = isPresentedCloseConfirm
            self.isPresentedResetConfirm = isPresentedResetConfirm
            self.isPresentedPaywall = isPresentedPaywall
            self.isRetrying = isRetrying
            self.error = error
            self.isDismissed = isDismissed
        }

        /// pushで開いている家事の詳細。編集中の下書きから引くので、詳細から編集した内容もそのまま出る。
        /// 開いていないか、家事が下書きから消えていれば`nil`
        public var detail: Detail? {
            guard let detailItemId,
                  let item = editingDraft.item(for: detailItemId),
                  let recurrence = editingDraft.recurrence(for: detailItemId) else { return nil }
            return .init(item: item, recurrence: recurrence)
        }

        /// 保存していない変更があるか
        public var hasUnsavedChanges: Bool {
            initialDraft?.hasUnsavedChanges(comparedTo: editingDraft) ?? false
        }

    }

    /// 画面に出す内容
    public enum Content: Equatable, Sendable {

        /// テンプレートの取得・購読に失敗している
        case loadFailed(DomainError)
        /// テンプレートを編集している
        case editing(hasUnsavedChanges: Bool)
        /// テンプレートをまだ作っていない（読み込む前を含む）
        case empty

    }

    public enum Action: Equatable, Sendable {

        /// 画面が出た。編集を始める
        case appeared
        /// 画面が消えた。編集を終え、家事一覧のためのテンプレートの監視を戻す
        case disappeared
        /// メンバー・プラン・広告の設定が変わった
        case contextChanged(Context)
        /// 一定時間たった。同時に編集しているメンバーのうち、更新が止まった人を外す
        case timeElapsed
        /// 読み込みに失敗した画面で「再読み込み」を押した
        case retryTapped
        /// 家事を押した（詳細をpushで開く）
        case itemTapped(HouseworkTemplateItem.ItemId)
        /// 詳細から戻った
        case detailDismissed
        /// 「家事を追加」を押した
        case addTapped
        /// 一覧の家事のメニューで「編集」を押した
        case editTapped(HouseworkTemplateItem.ItemId)
        /// 詳細で「編集」を押した
        case detailEditTapped
        /// 家事の追加・編集モーダルを下へスワイプして閉じた
        case itemEditDismissed
        /// 一覧の家事のメニューで「削除」を押した
        /// - Parameter day: 毎週の家事を、この曜日からだけ外す。`nil`なら家事ごと消す
        case deleteTapped(HouseworkTemplateItem.ItemId, day: DayOfWeek?)
        /// 詳細で「削除」を押した。家事ごと消して詳細を閉じる
        case detailDeleteTapped
        /// 毎週の家事を別の曜日へドラッグした
        case itemDropped(HouseworkTemplateItem.ItemId, day: DayOfWeek)
        case resetTapped
        case resetConfirmed
        case resetConfirmDismissed
        case saveTapped
        /// テンプレートが無い画面で「テンプレートを作る」を押した
        case createTemplateTapped
        case closeTapped
        case closeConfirmed
        case closeConfirmDismissed
        /// 競合の確認で「破棄」を押した
        case conflictDiscardConfirmed
        case conflictAlertDismissed
        /// 広告の「広告を消す」を押した
        case removeAdsTapped
        case paywallDismissed
        case errorDismissed

    }

    /// 家事の追加・編集モーダルを、何のために開いたか
    enum ItemEditPurpose {

        case create
        case edit

    }

    enum Message {

        case action(Action)
        /// 同時に編集しているメンバーが変わった
        case editorsChanged
        /// テンプレートのバージョンが変わった
        case versionChanged(Int)
        /// 選んでいるテンプレートが変わった
        case selectedTemplateChanged(oldValue: String?, newValue: String?)
        /// 編集を始められた。Storeが持つテンプレートの内容を下書きにする
        case editingStarted
        /// 最新のテンプレートを読み直した
        case templateReloaded
        case saveFinished(Result<Void, SaveFailure>)
        case retryFinished
        /// 作成・読み直しに失敗した
        case failed(DomainError)
        case itemEditFinished(HouseworkTemplateItemEditViewModel.Outcome, ItemEditPurpose)

    }

    enum SaveFailure: Error {

        /// 他のメンバーの保存と競合した
        case versionConflict
        case other(DomainError)

    }

    // 状態の変更は`HouseworkTemplateViewModel+Update.swift`などファイルを分けて書くため、書き込みはモジュール内に開く
    public internal(set) var state = State()
    public internal(set) var context: Context
    /// 出している、家事の追加・編集モーダル
    public internal(set) var itemEdit: HouseworkTemplateItemEditViewModel?

    @ObservationIgnored let houseworkTemplateListStore: HouseworkTemplateListStore
    @ObservationIgnored let editStore: HouseworkTemplateEditStore
    @ObservationIgnored let analyticsClient: AnalyticsClient
    @ObservationIgnored let now: @MainActor () -> Date
    @ObservationIgnored let makeId: @MainActor () -> String
    @ObservationIgnored let tasks: TaskTracker

    /// - Parameters:
    ///   - context: 画面の外から決まる値
    ///   - houseworkTemplateListStore: テンプレートの内容の正。家事一覧と共有する
    ///   - houseworkTemplateClient: 同時に編集しているメンバーとバージョンの監視に使う
    ///   - analyticsClient: 広告を消す案内のイベントを送る
    ///   - now: 現在日時。iOSでは`Date()`、CLI・テストでは決まった値にする
    ///   - makeId: 作るテンプレート・家事と、メモの項目のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - tasks: 非同期の処理を追跡する
    public init(
        context: Context,
        houseworkTemplateListStore: HouseworkTemplateListStore,
        houseworkTemplateClient: HouseworkTemplateClient,
        analyticsClient: AnalyticsClient,
        now: @escaping @MainActor () -> Date,
        makeId: @escaping @MainActor () -> String,
        tasks: TaskTracker = TaskTracker()
    ) {
        self.context = context
        self.houseworkTemplateListStore = houseworkTemplateListStore
        editStore = HouseworkTemplateEditStore(houseworkTemplateClient: houseworkTemplateClient)
        self.analyticsClient = analyticsClient
        self.now = now
        self.makeId = makeId
        self.tasks = tasks
        editStore.onEditorsChange = { [weak self] _ in
            self?.update(.editorsChanged)
        }
        editStore.onVersionChange = { [weak self] version in
            self?.update(.versionChanged(version))
        }
    }

    /// 画面に出す内容
    public var content: Content {
        if let loadFailure {
            return .loadFailed(loadFailure)
        }
        guard houseworkTemplateListStore.selectedTemplateId != nil, state.initialDraft != nil else {
            return .empty
        }
        return .editing(hasUnsavedChanges: state.hasUnsavedChanges)
    }

    /// テンプレートの読み込み・編集の開始に失敗していれば、そのエラー
    var loadFailure: DomainError? {
        for loadState in [houseworkTemplateListStore.loadState, editStore.loadState] {
            if case let .failed(error) = loadState {
                return error
            }
        }
        return nil
    }

    /// 編集を始める処理（同時に編集しているメンバーの登録・監視）の状態。チュートリアルを出すかの判断に使う
    public var editingLoadState: ListenerLoadState {
        editStore.loadState
    }

    /// 広告を出すか
    public var showsAd: Bool {
        AdDisplayPolicy.shouldShowAds(isPremium: context.isPremium, isEnabled: context.isAdsEnabled)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}
