//
//  PendingRouteTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

struct PendingRouteTest {

    @Test("ありがとうの通知は、ありがとうが届いた家事の詳細画面を開く")
    func initUserInfo_thanksNotification_returnsHouseworkDetail() {
        // Arrange

        let userInfo: [AnyHashable: Any] = ["type": "houseworkThanks", "houseworkId": "houseworkId"]

        // Act

        let actual = PendingRoute(userInfo: userInfo)

        // Assert

        #expect(actual == .houseworkDetail(houseworkId: "houseworkId"))
    }

    @Test("家事のお願いの通知は、お願いした・された家事の詳細画面を開く")
    func initUserInfo_requestNotification_returnsHouseworkDetail() {
        // Arrange

        let userInfo: [AnyHashable: Any] = ["type": "houseworkRequest", "houseworkId": "houseworkId"]

        // Act

        let actual = PendingRoute(userInfo: userInfo)

        // Assert

        #expect(actual == .houseworkDetail(houseworkId: "houseworkId"))
    }

    @Test("ふりかえり通知を予約するお願いの完了通知も、済んだ家事の詳細画面を開く")
    func initUserInfo_requestCompletedNotificationWithCompletedType_returnsHouseworkDetail() {
        // Arrange

        let userInfo: [AnyHashable: Any] = [
            "type": "houseworkCompleted",
            "houseworkDate": "1790262000",
            "houseworkId": "houseworkId",
        ]

        // Act

        let actual = PendingRoute(userInfo: userInfo)

        // Assert

        #expect(actual == .houseworkDetail(houseworkId: "houseworkId"))
    }

    @Test("問い合わせの返信の通知は、返信が届いた問い合わせの詳細画面を開く")
    func initUserInfo_inquiryReplyNotification_returnsInquiryDetail() {
        // Arrange

        let userInfo: [AnyHashable: Any] = ["type": "inquiryReply", "inquiryId": "inquiryId"]

        // Act

        let actual = PendingRoute(userInfo: userInfo)

        // Assert

        #expect(actual == .inquiryDetail(inquiryId: "inquiryId"))
    }

    @Test("お知らせの通知は、お知らせの一覧を開く")
    func initUserInfo_announcementNotification_returnsAnnouncementList() {
        // Arrange

        let userInfo: [AnyHashable: Any] = ["type": "announcement", "announcementId": "announcementId"]

        // Act

        let actual = PendingRoute(userInfo: userInfo)

        // Assert

        #expect(actual == .announcementList)
    }

    @Test(
        "開く画面が決まっていない通知では、画面を開かない",
        arguments: [
            ["type": "houseworkCompleted", "houseworkDate": "1790262000"],
            ["type": "inquiryReply", "inquiryId": ""],
            ["type": "inquiryReply"],
            [:],
        ]
    )
    func initUserInfo_otherNotification_returnsNil(userInfo: [String: String]) {
        // Act

        let actual = PendingRoute(userInfo: userInfo)

        // Assert

        #expect(actual == nil)
    }

    @Test("Live Activityのタップで開いたURLは、ありがとうを伝えられる家事の一覧を開く")
    func initURL_thanksLiveActivityLink_returnsThanksTargetList() {
        // Act

        let actual = PendingRoute(url: ThanksLiveActivityLink.url)

        // Assert

        #expect(actual == .thanksTargetList)
    }

    @Test("招待リンクのURLからは、開く画面を決めない", arguments: [
        "homeau-dev://invite/token",
        "https://homete-ios-dev-e3ef7.web.app/invite/token",
    ])
    func initURL_invitationLink_returnsNil(urlString: String) throws {
        // Arrange

        let url = try #require(URL(string: urlString))

        // Act

        let actual = PendingRoute(url: url)

        // Assert

        #expect(actual == nil)
    }

    @Test("アプリのスキームでないURLは、ホストが同じでも開く画面を決めない")
    func initURL_otherScheme_returnsNil() throws {
        // Arrange

        let url = try #require(URL(string: "https://thanks-target-list"))

        // Act

        let actual = PendingRoute(url: url)

        // Assert

        #expect(actual == nil)
    }

}
