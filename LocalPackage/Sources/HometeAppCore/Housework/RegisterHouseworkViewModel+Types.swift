//
//  RegisterHouseworkViewModel+Types.swift
//  LocalPackage
//

import Foundation
import HometeDomain

public extension RegisterHouseworkViewModel {

    /// 画面の外から決まる値
    struct Context: Equatable, Sendable {

        /// 操作している本人
        public var account: Account
        /// 登録済みのいつもの家事
        public var frequentHouseworkContext: FrequentHouseworkContext
        /// プレミアムプランを購読中か。いつもの家事の件数・メモ・画像の上限が変わる
        public var isPremium: Bool
        /// 繰り返しを設定できるか
        /// - Note: テンプレートの読み込み中・読み込み失敗時は、既存のテンプレートの有無が分からず重複して作成しかねないので設定させない
        public var canSetRecurrence: Bool
        /// 同居人グループのメンバー。お願いする人として、自分以外のメンバーを選べる
        public var members: CohabitantMemberList

        public init(
            account: Account,
            frequentHouseworkContext: FrequentHouseworkContext,
            isPremium: Bool,
            canSetRecurrence: Bool,
            members: CohabitantMemberList = .init(value: [], ownId: "")
        ) {
            self.account = account
            self.frequentHouseworkContext = frequentHouseworkContext
            self.isPremium = isPremium
            self.canSetRecurrence = canSetRecurrence
            self.members = members
        }

    }

    /// 家事の選び方のタブ
    enum SourceTab: Equatable, Sendable {

        /// 登録済みのいつもの家事から選ぶ
        case frequent
        /// 名前とポイントを新しく入力する
        case manual

    }

    /// 登録シートの上に出すもの（シート・アラート・全画面）
    enum Presentation: Equatable, Sendable {

        /// 登録予定リストの一覧
        case pendingEntries
        /// 入力を破棄するかの確認
        case discardConfirmation
        /// 無料プランでいつもの家事の上限に達していることを伝えるアラート
        case frequentLimitAlert
        /// いつもの家事に保存できなかったことを伝えるアラート。家事は登録できている
        case frequentSaveFailureAlert
        /// 家事をお願いできなかったことを伝えるアラート。家事は登録できている
        /// - Parameter alsoFrequentSaveFailed: いつもの家事への保存にも失敗したか。閉じたら続けてそのアラートを出す
        case requestFailureAlert(alsoFrequentSaveFailed: Bool)
        /// いつもの家事の上限で開いたペイウォール
        case frequentLimitPaywall
        /// いつもの家事の管理画面
        case frequentManagement
        /// 画像の追加で開いたペイウォール
        case imagePaywall
        /// 画像を選ぶ画面（フォトライブラリ・カメラ）
        case imagePicker(HouseworkImagePickSource)
        /// 入力中の家事から画像を外すかの確認
        case imageRemoveConfirmation(HouseworkImageUpload.ID)

    }

}
