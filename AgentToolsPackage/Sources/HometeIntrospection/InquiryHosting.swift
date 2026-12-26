//
//  InquiryHosting.swift
//  AgentToolsPackage
//

import HometeAppCore

/// 問い合わせの一覧と、そこから積んだ詳細
///
/// iOSでは詳細を設定画面のナビゲーションへ積む。CLIでは代役が積んだ詳細を持つ
@MainActor
public protocol InquiryHosting: AnyObject {

    var list: InquiryListViewModel { get }
    /// 積んだ問い合わせの詳細（積んだ順）
    var details: [(inquiryId: String, viewModel: InquiryDetailViewModel)] { get }
    /// 一番上の詳細を閉じる（戻るボタン）
    func popDetail()

}
