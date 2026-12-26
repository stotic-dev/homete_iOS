//
//  AnnouncementListViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct AnnouncementListViewModelTest {

    private let tasks = TaskTracker()
    private let newer = Announcement(
        id: "newer",
        title: "新しいお知らせ",
        body: "本文",
        linkUrl: nil,
        publishedAt: .previewDate(year: 2026, month: 1, day: 2),
        updatedAt: .previewDate(year: 2026, month: 1, day: 2),
        isUnread: true
    )
    private let older = Announcement(
        id: "older",
        title: "前のお知らせ",
        body: "本文",
        linkUrl: nil,
        publishedAt: .previewDate(year: 2026, month: 1, day: 1),
        updatedAt: .previewDate(year: 2026, month: 1, day: 1),
        isUnread: false
    )

    @Test("一覧が出ると取り直し、未読だったお知らせにドットを出したまま、先頭のお知らせまでを既読にする")
    func appearedRefreshesAndMarksRead() async {
        // Arrange

        let readIds = TestBox<[String]>(value: [])
        let store = makeStore(announcements: [newer, older], readIds: readIds)
        let viewModel = makeViewModel(store: store)

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(unreadIds: ["newer"]))
        #expect(readIds.value == ["newer"])
    }

    @Test("取得に失敗したら、取得の状態に失敗を出す")
    func appearedShowsLoadFailure() async {
        // Arrange

        let store = AnnouncementStore(announcementClient: .init(list: { throw DomainError.noNetwork }))
        let viewModel = makeViewModel(store: store)

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.announcementState == .init(loadFailure: .noNetwork))
        #expect(viewModel.state == .init())
    }

    @Test("「再読み込み」を押すと取り直し、取れたお知らせを出す")
    func retryTappedRefreshes() async {
        // Arrange

        let failsOnce = TestBox(value: true)
        let store = AnnouncementStore(announcementClient: .init(list: {
            if failsOnce.value {
                failsOnce.value = false
                throw DomainError.noNetwork
            }
            return .init(announcements: [older], unreadCount: 0, modalAnnouncementId: nil)
        }))
        let viewModel = makeViewModel(store: store)
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.retryTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.announcementState == .init(announcements: [older], hasLoaded: true))
    }

    @Test("お知らせを押すと、その詳細を開き、ドットを消す")
    func announcementTappedOpensDetail() async {
        // Arrange

        let store = makeStore(announcements: [newer, older])
        let viewModel = makeViewModel(store: store)
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.announcementTapped(id: "newer"))

        // Assert

        #expect(viewModel.state == .init(unreadIds: [], detail: newer))
    }

    @Test("一覧に無いお知らせのIDでは、詳細を開かない")
    func announcementTappedIgnoresUnknownId() async {
        // Arrange

        let store = makeStore(announcements: [newer])
        let viewModel = makeViewModel(store: store)
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.announcementTapped(id: "unknown"))

        // Assert

        #expect(viewModel.state == .init(unreadIds: ["newer"]))
    }

    @Test("詳細から戻ると、一覧に戻る")
    func detailDismissedClosesDetail() async {
        // Arrange

        let store = makeStore(announcements: [newer, older])
        let viewModel = makeViewModel(store: store)
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()
        viewModel.send(.announcementTapped(id: "older"))

        // Act

        viewModel.send(.detailDismissed)

        // Assert

        #expect(viewModel.state == .init(unreadIds: ["newer"]))
    }

    @Test("詳細から戻ったあとも、別のお知らせを押すとその詳細を開く")
    func announcementTappedAfterBackFromDetail() async {
        // Arrange

        let store = makeStore(announcements: [newer, older])
        let viewModel = makeViewModel(store: store)
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()
        viewModel.send(.announcementTapped(id: "older"))
        viewModel.send(.detailDismissed)

        // Act

        viewModel.send(.announcementTapped(id: "newer"))

        // Assert

        #expect(viewModel.state == .init(unreadIds: [], detail: newer))
    }

    @Test("詳細から戻ったあとも、閉じるボタンで一覧を出している親へ伝える")
    func closeTappedAfterBackFromDetail() async {
        // Arrange

        let closeCount = TestBox(value: 0)
        let viewModel = AnnouncementListViewModel(
            announcementStore: makeStore(announcements: [newer, older]),
            tasks: tasks,
            onClose: { closeCount.value += 1 }
        )
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()
        viewModel.send(.announcementTapped(id: "older"))
        viewModel.send(.detailDismissed)

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(closeCount.value == 1)
    }

    @Test("一覧の外で新しいお知らせが届くと、それにもドットを出して既読にする")
    func announcementsChangedMarksNewOnesRead() async {
        // Arrange

        let readIds = TestBox<[String]>(value: [])
        let announcements = TestBox(value: [older])
        let store = AnnouncementStore(announcementClient: .init(
            list: { .init(announcements: announcements.value, unreadCount: 0, modalAnnouncementId: nil) },
            markRead: { id, _ in readIds.value.append(id) }
        ))
        let viewModel = makeViewModel(store: store)
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()
        announcements.value = [newer, older]
        await store.refresh()

        // Act

        viewModel.send(.announcementsChanged)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(unreadIds: ["newer"]))
        #expect(readIds.value == ["older", "newer"])
    }

    @Test("取得中に閉じるボタンで閉じると、閉じたあとに届いたお知らせは既読にしない")
    func closeTappedWhileRefreshingDoesNotMarkRead() async {
        // Arrange

        let readIds = TestBox<[String]>(value: [])
        let store = makeStore(announcements: [newer], readIds: readIds)
        let viewModel = makeViewModel(store: store)
        viewModel.send(.appeared)

        // Act

        viewModel.send(.closeTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(readIds.value == [])
        #expect(viewModel.state == .init())
    }

    @Test("取得中に一覧を閉じる（スワイプで閉じる）と、閉じたあとに届いたお知らせは既読にせず、親へも伝えない")
    func dismissedWhileRefreshingDoesNotMarkRead() async {
        // Arrange

        let readIds = TestBox<[String]>(value: [])
        let closeCount = TestBox(value: 0)
        let viewModel = AnnouncementListViewModel(
            announcementStore: makeStore(announcements: [newer], readIds: readIds),
            tasks: tasks,
            onClose: { closeCount.value += 1 }
        )
        viewModel.send(.appeared)

        // Act

        viewModel.send(.dismissed)
        await tasks.waitUntilIdle()

        // Assert

        #expect(readIds.value == [])
        #expect(closeCount.value == 0)
    }

    @Test("閉じるボタンを押すと、一覧を出している親へ1回だけ伝える")
    func closeTappedNotifiesOnce() {
        // Arrange

        let closeCount = TestBox(value: 0)
        let viewModel = AnnouncementListViewModel(
            announcementStore: makeStore(announcements: []),
            tasks: tasks,
            onClose: { closeCount.value += 1 }
        )
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(closeCount.value == 1)
        #expect(viewModel.isClosed)
    }

}

private extension AnnouncementListViewModelTest {

    func makeStore(announcements: [Announcement], readIds: TestBox<[String]> = .init(value: [])) -> AnnouncementStore {
        AnnouncementStore(announcementClient: .init(
            list: {
                .init(
                    announcements: announcements,
                    unreadCount: announcements.count(where: \.isUnread),
                    modalAnnouncementId: nil
                )
            },
            markRead: { id, _ in readIds.value.append(id) }
        ))
    }

    func makeViewModel(store: AnnouncementStore) -> AnnouncementListViewModel {
        AnnouncementListViewModel(announcementStore: store, tasks: tasks, onClose: {})
    }

}
