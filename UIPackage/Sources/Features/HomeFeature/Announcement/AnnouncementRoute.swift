//
//  AnnouncementRoute.swift
//  LocalPackage
//

import HometeDomain

/// お知らせの一覧から開く画面
///
/// 開いている詳細の正は`AnnouncementListViewModel`の`state.detail`で、`AnnouncementListScreen`がこのRouteとの間で変換する。
/// 一覧の配下からpushする画面は無いので、`AppNavigationPath`の環境値は持たない
enum AnnouncementRoute: Hashable {

    /// お知らせの詳細画面
    case detail(Announcement)

}
