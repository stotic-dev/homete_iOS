//
//  DashboardRoute.swift
//  LocalPackage
//

import HometeDomain

/// ダッシュボードからpushで開く画面
///
/// iOSの`RegisteredContent`が`navigationDestination`で画面に変え、CLI・行動テストは同じ値から画面を作る（doc/adr/0086）
public enum DashboardRoute: Hashable, Sendable {

    /// 今日の未完了の家事の一覧（今日の家事の「もっと表示する」）
    case incompleteHouseworkList
    /// 家事詳細（今日の家事・やり残している家事の行）
    case houseworkDetail(HouseworkBoardItem)
    /// ありがとうを伝えられる今日の家事の一覧（励ましのカードのありがとうの促し）
    case thanksTargetList
    /// 過去のありがとう漏れの一覧（励ましのカードの過去のありがとうの促し・今日の一覧の「過去の分」）
    case pastThanksTargetList

}
