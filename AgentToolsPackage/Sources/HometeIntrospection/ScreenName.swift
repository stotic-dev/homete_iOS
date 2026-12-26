//
//  ScreenName.swift
//  AgentToolsPackage
//

/// CLIが返す、今の一番手前の画面の名前
public enum ScreenName: String, Codable, Equatable, Sendable {

    /// ダッシュボードの「今日の家事」
    case todayHousework
    /// 家事を完了にするハーフモーダル
    case houseworkComplete
    /// 家事メモの編集シートを開く元の画面（代役）。シートを閉じた後に出る
    case memoEditHost
    /// 家事メモの編集シート
    case houseworkMemoEdit
    /// 家事テンプレートの画面
    case houseworkTemplate
    /// テンプレートの家事の詳細（テンプレートからpushで開く）
    case houseworkTemplateDetail
    /// テンプレートの家事の追加・編集モーダル
    case houseworkTemplateItemEdit
    /// 家事詳細を開く元の画面（代役）。詳細を閉じた後に出る
    case houseworkDetailHost
    /// 家事詳細
    case houseworkDetail
    /// ありがとうを伝えるシート（ありがとうの一覧から開いたときだけ中身を動かせる。家事詳細から開いたものは閉じるだけ）
    case houseworkThanks
    /// 家事詳細から開く、手伝った人を足すシート
    case houseworkAddHelper
    /// 家事詳細から開く、まわす日を選ぶカレンダー
    case houseworkPostponeDatePicker
    /// 家事詳細の画像の欄から開く、画像を選ぶ画面（フォトライブラリ・カメラ）
    case houseworkImagePicker
    /// 家事詳細の画像の欄から開く、画像の拡大表示
    case houseworkImageViewer
    /// 貢献度の分析画面（家事の記録）
    case contributionAnalytics
    /// プロフィール設定
    case profileSetting
    /// プロフィール画像にする範囲を決める画面（プロフィール設定で写真を選ぶと出る）
    case profileImageCrop
    /// いつもの家事の管理画面
    case frequentHouseworkManagement
    /// いつもの家事のカテゴリ管理（管理画面からpushで開く）
    case frequentHouseworkCategory
    /// いつもの家事の追加・編集モーダル
    case frequentHouseworkEdit
    /// テンプレートの家事をいつもの家事に取り込むシート
    case frequentHouseworkImport
    /// 家事の登録シートを開く元の画面（代役）
    case registerHouseworkHost
    /// 家事の登録シート
    case registerHousework
    /// ありがとうを伝えられる今日の家事の一覧
    case thanksTargetList
    /// 過去のありがとう漏れの一覧
    case pastThanksTargetList
    /// ペイウォールを開く元の画面（代役）
    case paywallHost
    /// ペイウォール
    case paywall
    /// 家事ボード
    case houseworkBoard
    /// 家事ボードから開く、家事の登録のシート（中身はCLIでは動かせない）
    case houseworkRegister
    /// 家事ボードの年月ラベルから開く、日付を選ぶカレンダー
    case houseworkBoardDatePicker
    /// 今日の未完了の家事の一覧
    case incompleteHouseworkList
    /// ダッシュボード（グループに所属しているとき）
    case dashboard
    /// お知らせの一覧を開く元の画面（ベル）の代役
    case announcementListHost
    /// お知らせの一覧
    case announcementList
    /// お知らせの詳細
    case announcementDetail
    /// ログイン前の説明画面
    case welcome
    /// 説明画面からシートで出す、Apple IDでのログイン
    case login
    /// アカウント連携の画面を開く元の画面（代役）
    case accountLinkHost
    /// 匿名のアカウントをAppleアカウントと連携する画面
    case accountLink

}
