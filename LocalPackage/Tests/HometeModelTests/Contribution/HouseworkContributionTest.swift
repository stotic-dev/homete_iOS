//
//  HouseworkContributionTest.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/04/25.
//

import Foundation
@testable import HometeModel
import Testing

// swiftlint:disable file_length

// swiftlint:disable:next convenience_type
enum HouseworkContributionTest {

    struct MakeCase {

        private let calendar = Calendar.japanese

    }

    struct CalculatePointSummariesCase {

        private let calendar = Calendar.japanese

    }

    struct LatestAchievedDateCase {

        let calendar = Calendar.japanese

    }

}

extension HouseworkContributionTest.MakeCase {

    @Test("完了した家事のみ獲得ポイントとして集計される")
    func make_onlyCompletedItemsAreIncluded() {
        // Arrange
        let inputFirstDate = Date.previewDate(year: 2026, month: 1, day: 1)
        let inputSecondDate = Date.previewDate(year: 2026, month: 1, day: 2)
        let inputThirdDate = Date.previewDate(year: 2026, month: 1, day: 3)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: inputFirstDate, point: 30, state: .completed, executorId: "alice"),
            .makeForTest(id: 2, indexedDate: inputSecondDate, point: 50, state: .incomplete, executorId: "alice"),
            .makeForTest(id: 3, indexedDate: inputThirdDate, point: 20, state: .completed, executorId: "alice"),
        ]

        // Act
        let result = HouseworkContribution.make(by: items, calendar: calendar)

        // Assert
        let expected = HouseworkContribution.makeForTest(
            list: [
                "alice": [
                    .init(indexedDay: inputFirstDate, point: .init(value: 30)),
                    .init(indexedDay: inputThirdDate, point: .init(value: 20)),
                ],
            ],
            calendar: calendar
        )
        #expect(result == expected)
    }

    @Test("複数人で担当した家事は、担当者それぞれに配分されたポイントと1件の達成で集計される")
    func make_sharedItem_splitsPointByExecutor() {
        // Arrange
        let inputDate = Date.previewDate(year: 2026, month: 1, day: 1)
        let items: [HouseworkItem] = [
            .makeForTest(
                id: 1,
                indexedDate: inputDate,
                point: 10,
                state: .completed,
                executors: [
                    .init(userId: "alice", percentage: 70, point: 7),
                    .init(userId: "bob", percentage: 30, point: 3),
                ]
            ),
            .makeForTest(id: 2, indexedDate: inputDate, point: 5, state: .completed, executorId: "alice"),
        ]

        // Act
        let result = HouseworkContribution.make(by: items, calendar: calendar)

        // Assert
        let expected = HouseworkContribution.makeForTest(
            list: [
                "alice": [
                    .init(indexedDay: inputDate, point: .init(value: 12), achievedCount: 2),
                ],
                "bob": [
                    .init(indexedDay: inputDate, point: .init(value: 3)),
                ],
            ],
            calendar: calendar
        )
        #expect(result == expected)
    }

    @Test("家事が空の場合は空のリストが返る")
    func make_emptyInput_returnsEmptyList() {
        // Arrange
        let items: [HouseworkItem] = []

        // Act
        let result = HouseworkContribution.make(by: items, calendar: calendar)

        // Assert
        #expect(result == .init(list: [:]))
    }

}

extension HouseworkContributionTest.CalculatePointSummariesCase {

    @Test("対象月の完了家事のポイントがユーザー毎に集計される")
    func calculatePointSummaries_returnsMonthlyPointPerUser() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let jan20 = Date.previewDate(year: 2026, month: 1, day: 20)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
            .makeForTest(id: 2, indexedDate: jan20, point: 50, state: .completed, executorId: "bob"),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)
        let members = CohabitantMemberList(
            value: [
                .init(id: "alice", userName: "アリス"),
                .init(id: "bob", userName: "ボブ"),
            ],
            ownId: "alice"
        )

        // Act
        let result = contribution.calculatePointSummaries(
            month: jan10,
            calendar: calendar,
            members: members,
            myUserId: "alice"
        )

        // Assert
        let expected: [UserPointSummary] = [
            UserPointSummary(
                userId: "alice",
                userName: "アリス",
                isMe: true,
                monthlyPoint: .init(value: 30),
                achievedCount: 1
            ),
            UserPointSummary(
                userId: "bob",
                userName: "ボブ",
                isMe: false,
                monthlyPoint: .init(value: 50),
                achievedCount: 1
            ),
        ]
        #expect(result.items.sorted(by: { $0.userId < $1.userId }) == expected.sorted(by: { $0.userId < $1.userId }))
    }

    @Test("家事をしたメンバーにも、していないメンバーにも、プロフィール画像の保存先を添える")
    func calculatePointSummaries_includesProfileImageStoragePath() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)
        let members = CohabitantMemberList(
            value: [
                .init(id: "alice", userName: "アリス", profileImageStoragePath: "Account/alice/ProfileImages/a.jpg"),
                .init(id: "bob", userName: "ボブ", profileImageStoragePath: "Account/bob/ProfileImages/b.jpg"),
                .init(id: "carol", userName: "キャロル"),
            ],
            ownId: "alice"
        )

        // Act
        let result = contribution.calculatePointSummaries(
            month: jan10,
            calendar: calendar,
            members: members,
            myUserId: "alice"
        )

        // Assert
        let expected = AllUserPointSummary(items: [
            UserPointSummary(
                userId: "alice",
                userName: "アリス",
                isMe: true,
                monthlyPoint: .init(value: 30),
                achievedCount: 1,
                profileImageStoragePath: "Account/alice/ProfileImages/a.jpg"
            ),
            UserPointSummary(
                userId: "bob",
                userName: "ボブ",
                isMe: false,
                monthlyPoint: .init(value: 0),
                achievedCount: 0,
                profileImageStoragePath: "Account/bob/ProfileImages/b.jpg"
            ),
            UserPointSummary(
                userId: "carol",
                userName: "キャロル",
                isMe: false,
                monthlyPoint: .init(value: 0),
                achievedCount: 0
            ),
        ])
        #expect(result == expected)
    }

    @Test("対象月外の家事は集計から除外される")
    func calculatePointSummaries_excludesItemsOutsideTargetMonth() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let feb10 = Date.previewDate(year: 2026, month: 2, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
            .makeForTest(id: 2, indexedDate: feb10, point: 50, state: .completed, executorId: "alice"),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)
        let members = CohabitantMemberList(value: [.init(id: "alice", userName: "アリス")], ownId: "alice")

        // Act
        let result = contribution.calculatePointSummaries(
            month: jan10,
            calendar: calendar,
            members: members,
            myUserId: "alice"
        )

        // Assert
        let expected = AllUserPointSummary(items: [
            UserPointSummary(
                userId: "alice",
                userName: "アリス",
                isMe: true,
                monthlyPoint: .init(value: 30),
                achievedCount: 1
            ),
        ])
        #expect(result == expected)
    }

    @Test("対象月に達成した家事の数がachievedCountに反映される")
    func calculatePointSummaries_includesAchievedCount() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(
                id: 1,
                indexedDate: jan10,
                point: 30,
                state: .completed,
                executorId: "alice"
            ),
            .makeForTest(
                id: 2,
                indexedDate: jan10,
                point: 20,
                state: .completed,
                executorId: "alice"
            ),
            .makeForTest(
                id: 3,
                indexedDate: jan10,
                point: 40,
                state: .completed,
                executorId: "alice"
            ),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)
        let members = CohabitantMemberList(value: [.init(id: "alice", userName: "アリス")], ownId: "alice")

        // Act
        let result = contribution.calculatePointSummaries(
            month: jan10,
            calendar: calendar,
            members: members,
            myUserId: "alice"
        )

        // Assert
        let expected = AllUserPointSummary(items: [
            UserPointSummary(
                userId: "alice",
                userName: "アリス",
                isMe: true,
                monthlyPoint: .init(value: 90),
                achievedCount: 3
            ),
        ])
        #expect(result == expected)
    }

    @Test("対象月外の達成家事はachievedCountに含まれない")
    func calculatePointSummaries_excludesAchievedItemsOutsideTargetMonth() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let feb10 = Date.previewDate(year: 2026, month: 2, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(
                id: 1,
                indexedDate: jan10,
                point: 30,
                state: .completed,
                executorId: "alice"
            ),
            .makeForTest(
                id: 2,
                indexedDate: feb10,
                point: 50,
                state: .completed,
                executorId: "alice"
            ),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)
        let members = CohabitantMemberList(value: [.init(id: "alice", userName: "アリス")], ownId: "alice")

        // Act
        let result = contribution.calculatePointSummaries(
            month: jan10,
            calendar: calendar,
            members: members,
            myUserId: "alice"
        )

        // Assert
        let expected = AllUserPointSummary(items: [
            UserPointSummary(
                userId: "alice",
                userName: "アリス",
                isMe: true,
                monthlyPoint: .init(value: 30),
                achievedCount: 1
            ),
        ])
        #expect(result == expected)
    }

    @Test("対象ユーザーに家事が存在しない場合はゼロのPointSummaryが返る")
    func calculatePointSummaries_noItemsForUser_returnsZeroSummary() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let contribution = HouseworkContribution.make(by: [], calendar: calendar)
        let members = CohabitantMemberList(value: [.init(id: "alice", userName: "アリス")], ownId: "alice")

        // Act
        let result = contribution.calculatePointSummaries(
            month: jan10,
            calendar: calendar,
            members: members,
            myUserId: "alice"
        )

        // Assert
        let expected = AllUserPointSummary(items: [
            UserPointSummary(
                userId: "alice",
                userName: "アリス",
                isMe: true,
                monthlyPoint: .init(value: 0),
                achievedCount: 0
            ),
        ])
        #expect(result == expected)
    }

    @Test("membersに存在しないユーザーの貢献データは集計結果に含まれない")
    func calculatePointSummaries_excludesUsersNotInMembers() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
            .makeForTest(id: 2, indexedDate: jan10, point: 50, state: .completed, executorId: "unknown"),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)
        let members = CohabitantMemberList(value: [.init(id: "alice", userName: "アリス")], ownId: "alice")

        // Act
        let result = contribution.calculatePointSummaries(
            month: jan10,
            calendar: calendar,
            members: members,
            myUserId: "alice"
        )

        // Assert
        let expected = AllUserPointSummary(items: [
            UserPointSummary(
                userId: "alice",
                userName: "アリス",
                isMe: true,
                monthlyPoint: .init(value: 30),
                achievedCount: 1
            ),
        ])
        #expect(result == expected)
    }

}

// MARK: - latestAchievedDate

extension HouseworkContributionTest.LatestAchievedDateCase {

    @Test("完了家事が複数ある場合は最新の日付が返る")
    func latestAchievedDate_multipleItems_returnsLatest() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let feb20 = Date.previewDate(year: 2026, month: 2, day: 20)
        let mar5 = Date.previewDate(year: 2026, month: 3, day: 5)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
            .makeForTest(id: 2, indexedDate: feb20, point: 20, state: .completed, executorId: "alice"),
            .makeForTest(id: 3, indexedDate: mar5, point: 15, state: .completed, executorId: "alice"),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)

        // Act
        let result = contribution.latestAchievedDate

        // Assert
        #expect(result == calendar.startOfDay(for: mar5))
    }

    @Test("完了家事が1件の場合はその日付が返る")
    func latestAchievedDate_singleItem_returnsThatDate() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)

        // Act
        let result = contribution.latestAchievedDate

        // Assert
        #expect(result == calendar.startOfDay(for: jan10))
    }

    @Test("完了家事がない場合はnilが返る")
    func latestAchievedDate_empty_returnsNil() {
        // Arrange
        let contribution = HouseworkContribution.make(by: [], calendar: calendar)

        // Act
        let result = contribution.latestAchievedDate

        // Assert
        #expect(result == nil)
    }

    @Test("複数ユーザーがいる場合は全体での最新日が返る")
    func latestAchievedDate_multipleUsers_returnsOverallLatest() {
        // Arrange
        let jan10 = Date.previewDate(year: 2026, month: 1, day: 10)
        let feb20 = Date.previewDate(year: 2026, month: 2, day: 20)
        let mar5 = Date.previewDate(year: 2026, month: 3, day: 5)
        let items: [HouseworkItem] = [
            .makeForTest(id: 1, indexedDate: jan10, point: 30, state: .completed, executorId: "alice"),
            .makeForTest(id: 2, indexedDate: mar5, point: 20, state: .completed, executorId: "bob"),
            .makeForTest(id: 3, indexedDate: feb20, point: 15, state: .completed, executorId: "alice"),
        ]
        let contribution = HouseworkContribution.make(by: items, calendar: calendar)

        // Act
        let result = contribution.latestAchievedDate

        // Assert
        #expect(result == calendar.startOfDay(for: mar5))
    }

}
