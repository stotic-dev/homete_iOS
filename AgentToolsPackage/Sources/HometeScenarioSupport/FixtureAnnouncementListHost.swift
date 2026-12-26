//
//  FixtureAnnouncementListHost.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// お知らせの一覧を開く元の画面（ダッシュボードのベル）の代役
///
/// iOSの`HomeView`がベルを押したときに一覧のシートを出し、閉じたらシートを片付けるのと同じことをする
@MainActor
public final class FixtureAnnouncementListHost: AnnouncementListHosting {

    public let announcementStore: AnnouncementStore
    public private(set) var list: AnnouncementListViewModel?
    private let tasks: TaskTracker

    init(announcementStore: AnnouncementStore, tasks: TaskTracker) {
        self.announcementStore = announcementStore
        self.tasks = tasks
    }

    public func openList() {
        guard list == nil else { return }
        let list = AnnouncementListViewModel(
            announcementStore: announcementStore,
            tasks: tasks,
            onClose: { [weak self] in
                self?.list = nil
            }
        )
        self.list = list
        // iOSでは、シートが出たときに`.task`で送る
        list.send(.appeared)
    }

    public func dismissList() {
        // iOSでは、シートが消えたときに`onDisappear`で送る
        list?.send(.disappeared)
        list = nil
    }

}
