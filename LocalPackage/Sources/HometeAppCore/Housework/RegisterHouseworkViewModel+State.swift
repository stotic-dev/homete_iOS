//
//  RegisterHouseworkViewModel+State.swift
//  LocalPackage
//

import Foundation
import HometeDomain

public extension RegisterHouseworkViewModel {

    struct State: Equatable, Sendable {

        /// 入力中の内容（いつもの家事の選択・続けて入力で積んだ家事・入力中の家事）
        public var draft: RegisterHouseworkDraft
        public var selectedTab: SourceTab
        /// 登録シートの上に出しているもの。メモの編集シートは子のViewModel（`memoEdit`）で持つ
        public var presentation: Presentation?
        /// 「新しく入力」で以前に入力した家事（端末内の控え）
        public var history: HouseworkHistoryList
        /// 登録・画像の読み込みの途中か。全画面の通信中の表示を出す
        public var isProcessing: Bool
        /// 画像を添えられなかった理由。閉じる操作（`.imageErrorDismissed`）で消える
        public var imageError: HouseworkImageError?
        /// 直前の登録が失敗した理由。閉じる操作（`.errorDismissed`）で消える
        public var error: DomainError?
        /// 登録する家事をお願いする人。お願いしないなら`nil`（ADR-0087）
        ///
        /// くり返す家事はテンプレートに登録するので、お願いしない。登録予定リストの、くり返さない家事すべてをこの人にお願いする
        public var requesteeId: String?

        public init(
            draft: RegisterHouseworkDraft,
            selectedTab: SourceTab,
            presentation: Presentation? = nil,
            history: HouseworkHistoryList = .init(items: []),
            isProcessing: Bool = false,
            imageError: HouseworkImageError? = nil,
            error: DomainError? = nil,
            requesteeId: String? = nil
        ) {
            self.draft = draft
            self.selectedTab = selectedTab
            self.presentation = presentation
            self.history = history
            self.isProcessing = isProcessing
            self.imageError = imageError
            self.error = error
            self.requesteeId = requesteeId
        }

    }

    enum Action: Sendable {

        /// シートを開いた。入力履歴を読む
        case appeared
        /// アカウント・いつもの家事・プラン・テンプレートの読み込み状態が変わった
        case contextChanged(Context)
        case tabSelected(SourceTab)
        /// 「いつもの家事」タブで家事を押した（選択を切り替える）
        case frequentItemToggled(String)
        /// 「新しく入力」タブの入力欄をまとめて変えた（iOSの入力欄のBinding）
        case inputChanged(RegisterHouseworkDraft.ManualEntry)
        case titleChanged(String)
        case pointChanged(Int)
        /// 「いつもの家事に保存する」のカテゴリを選んだ
        case categoryChanged(String?)
        /// 「いつもの家事に保存する」を切り替えた
        case savesAsFrequentChanged(Bool)
        case recurrenceChanged(HouseworkRecurrenceInput)
        /// 入力履歴の家事を押した。名前と完了ポイントを入力欄に戻す
        case historyTapped(HouseworkEntryHistoryItem)
        /// 「続けて入力する」を押した
        case queueTapped
        /// 登録予定のボタンを押した（登録予定リストの一覧を出す）
        case pendingEntriesTapped
        /// 登録予定リストの一覧で、1件を取り消した
        case pendingEntryRemoved(PendingEntry)
        /// 無料プランの上限に達している状態で「いつもの家事に保存する」を押した
        case frequentLimitTapped
        /// 上限のアラートで「プレミアムプランを見る」を押した
        case frequentLimitPaywallTapped
        /// いつもの家事の管理ボタンを押した
        case manageFrequentTapped
        /// メモの欄を押した（メモの編集シートを出す）
        case memoTapped
        /// メモの編集シートを下へスワイプして閉じた
        case memoDismissed
        /// 画像の追加ボタンで、フォトライブラリ・カメラを選んだ
        case addImageTapped(HouseworkImagePickSource)
        /// 選んだ画像を受け取った（選んだ順。読み込めなかった画像は`nil`を返す）
        case imagesPicked([@Sendable () async -> Data?])
        /// 無料プランで画像の追加ボタンを押した
        case imagePremiumTapped
        /// 入力中の家事に添えた画像を押した（外すかを確かめる）
        case imageTapped(HouseworkImageUpload.ID)
        /// 外す確認で「外す」を押した
        case imageRemoveConfirmed(HouseworkImageUpload.ID)
        /// 登録ボタンを押した
        case registerTapped
        /// 閉じるボタンを押した
        case cancelTapped
        /// 破棄の確認で「破棄する」を押した
        case discardConfirmed
        /// いつもの家事に保存できなかったことを伝えるアラートで「OK」を押した
        case frequentSaveFailureConfirmed
        /// お願いする人を選んだ。`nil`ならお願いしない
        case requesteeSelected(String?)
        /// 家事をお願いできなかったことを伝えるアラートで「OK」を押した
        /// - Note: アラートが閉じたこと（`.presentationDismissed`）と、どちらが先に届いても続けて知らせられるよう、
        ///         いつもの家事への保存にも失敗したかを受け取る
        case requestFailureConfirmed(alsoFrequentSaveFailed: Bool)
        /// 出していたシート・アラート・全画面を閉じた
        /// - Note: アラートのボタンの操作と、どちらが先に届いても次に出すものを消さないよう、閉じたものを受け取る
        case presentationDismissed(Presentation)
        case imageErrorDismissed
        case errorDismissed

    }

    /// 呼び出し側へ返す結果。返したら呼び出し側はシートを閉じる
    enum Outcome: Equatable, Sendable {

        /// 登録した（いつもの家事への保存だけ失敗した場合も含む）
        case registered
        /// 登録せずに閉じた
        case cancelled

    }

}

extension RegisterHouseworkViewModel {

    enum Message {

        case action(Action)
        case historyLoaded(HouseworkHistoryList)
        case imagesLoaded(Result<[HouseworkImageUpload], any Error>)
        case registerFinished(RegisterResult)

    }

    /// 登録の結果
    enum RegisterResult {

        /// 家事を登録し、いつもの家事への保存も済んだ（保存するものが無い場合も含む）
        case registered
        /// 家事は登録できたが、いつもの家事への保存に失敗した
        case frequentSaveFailed
        /// 家事は登録できたが、お願いに失敗した
        /// - Parameter alsoFrequentSaveFailed: いつもの家事への保存にも失敗したか
        case requestFailed(alsoFrequentSaveFailed: Bool)
        /// 家事を登録できなかった。登録予定リストは残す
        case failed(any Error)

    }

}
