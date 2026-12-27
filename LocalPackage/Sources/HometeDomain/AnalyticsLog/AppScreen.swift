//
//  AppScreen.swift
//  LocalPackage
//

/// `screen_view`イベントで送信する画面
/// - Note: GA4の予約パラメータ`screen_name`にそのまま載せるため、値は`snake_case`で定義する。
///         画面内の状態遷移（同居人登録のスキャン中など）は画面として分けず、機能ごとのイベントの`action`で区別する
public enum AppScreen: String, Equatable, Sendable, CaseIterable {

    /// 起動中のスプラッシュ
    case launch
    /// 最低バージョンを下回ったときの強制アップデート画面
    case forceUpdate = "force_update"
    /// Remote Configでアプリ全体を止めているときのメンテナンス画面
    case maintenance
    /// ログイン前にアプリを紹介する説明画面
    case welcome
    /// Sign in with Appleのログイン画面
    case login
    /// 匿名のアカウントをAppleアカウントと連携する画面
    case accountLink = "account_link"
    /// アカウント登録画面
    case registrationAccount = "registration_account"
    /// オンボーディングのパートナー登録の選択肢
    case onboardingPartnerRegistration = "onboarding_partner_registration"
    /// オンボーディングのプレミアムプラン特典説明
    case onboardingPremiumIntroduction = "onboarding_premium_introduction"
    /// オンボーディングのプッシュ通知権限ガイド
    case onboardingNotificationPermission = "onboarding_notification_permission"
    /// 課金プランのPaywall
    case paywall
    /// 同居人グループ登録済みのダッシュボード
    case dashboard
    /// 同居人グループ未登録のダッシュボード
    case dashboardNotRegistered = "dashboard_not_registered"
    /// 同居人グループの登録画面
    case cohabitantRegistration = "cohabitant_registration"
    /// 招待リンクからの同居人グループ参加画面
    case cohabitantJoin = "cohabitant_join"
    /// 同居人グループ登録の完了画面
    case cohabitantCompletion = "cohabitant_completion"
    /// 未完了の家事一覧
    case incompleteHouseworkList = "incomplete_housework_list"
    /// ありがとうを伝えられる今日の家事の一覧（ダッシュボードの感謝の促しから開く）
    case thanksTargetList = "thanks_target_list"
    /// 過去のありがとう漏れの一覧（ダッシュボードの過去の促しと、ありがとうを伝えられる家事の一覧の末尾から開く）
    case pastThanksTargetList = "past_thanks_target_list"
    /// 家事の貢献度分析
    case contributionAnalytics = "contribution_analytics"
    /// 家事ボード
    case houseworkBoard = "housework_board"
    /// 家事ボードで日付を選ぶカレンダー（年月ラベルから開くハーフモーダル）
    case houseworkDatePicker = "housework_date_picker"
    /// 家事の詳細
    case houseworkDetail = "housework_detail"
    /// 家事詳細から、家事をまわす日を選ぶカレンダー（「別の日にまわす…」から開くハーフモーダル）
    case houseworkPostponeDatePicker = "housework_postpone_date_picker"
    /// 家事の登録
    case houseworkRegister = "housework_register"
    /// 家事を完了にする画面（担当者とコメントを入力するハーフモーダル）
    case houseworkComplete = "housework_complete"
    /// 完了した家事に手伝った人を追加する画面（担当者とポイントの配分を入力するハーフモーダル）
    case houseworkAddHelper = "housework_add_helper"
    /// 家事をお願いする人を選ぶ画面（ハーフモーダル）
    case houseworkRequest = "housework_request"
    /// 完了した家事にありがとうを伝える画面
    case houseworkThanks = "housework_thanks"
    /// 家事メモの編集
    case houseworkMemoEdit = "housework_memo_edit"
    /// 家事に添えた画像の拡大表示
    case houseworkImageViewer = "housework_image_viewer"
    /// 家事テンプレートの一覧
    case houseworkTemplate = "housework_template"
    /// 家事テンプレートの詳細
    case houseworkTemplateDetail = "housework_template_detail"
    /// 家事テンプレートの編集
    case houseworkTemplateEdit = "housework_template_edit"
    /// いつもの家事の管理画面
    case frequentHouseworkManagement = "frequent_housework_management"
    /// いつもの家事の追加・編集
    case frequentHouseworkEdit = "frequent_housework_edit"
    /// いつもの家事のカテゴリ管理画面
    case frequentHouseworkCategory = "frequent_housework_category"
    /// テンプレートからいつもの家事を取り込むシート
    case frequentHouseworkImport = "frequent_housework_import"
    /// お知らせの一覧（ダッシュボードのベルから開く）
    case announcementList = "announcement_list"
    /// お知らせの詳細
    case announcementDetail = "announcement_detail"
    /// 起動時に出すお知らせのシート
    case announcementModal = "announcement_modal"
    /// 設定画面
    case setting
    /// プロフィール設定（設定画面のプロフィールの行から開く。ユーザー名とプロフィール画像を変える）
    case profileSetting = "profile_setting"
    /// プロフィール画像にする範囲を決める画面（プロフィール設定で写真を選ぶと開く）
    case profileImageCrop = "profile_image_crop"
    /// 問い合わせの一覧（設定画面から開く）
    case inquiryList = "inquiry_list"
    /// 問い合わせの詳細（メッセージ履歴と追加の送信）
    case inquiryDetail = "inquiry_detail"
    /// 問い合わせの作成
    case inquiryCreation = "inquiry_creation"
    /// サブスクリプションの管理画面
    case subscriptionManagement = "subscription_management"
    /// 設定画面から開くプッシュ通知権限ガイド
    case settingNotificationPermission = "setting_notification_permission"
    /// 設定画面から開く通知設定（通知が許可されている場合の、ふりかえり通知の設定）
    case settingNotification = "setting_notification"
    /// ライセンス一覧
    case licenseList = "license_list"
    /// ライセンス詳細
    case licenseDetail = "license_detail"

}

public extension AppScreen {

    /// `screen_view`イベントの`screen_name`パラメータに載せる値
    var screenName: String {
        rawValue
    }

}
