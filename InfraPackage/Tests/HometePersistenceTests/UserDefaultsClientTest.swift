//
//  UserDefaultsClientTest.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometePersistence
import Testing

/// UserDefaultsを使うClientのテスト
/// - Note: キーを変えると、アップデート前に保存した値が読めなくなる。既存のキーに入れた値を読めることも確かめる
enum UserDefaultsClientTest {

    struct AppReviewStateCase {}
    struct EncouragementCommentCacheCase {}
    struct SentInvitationCase {}
    struct FlagCase {}
    struct ScreenTutorialStateCase {}

}

private let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)

extension UserDefaultsClientTest.AppReviewStateCase {

    @Test("保存した記録を読み出す")
    func loadSavedState() throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = AppReviewStateClient.live(userDefaults: defaults.userDefaults)
        let state = AppReviewState(
            startedAt: referenceDate,
            thanksCountedUntil: referenceDate.addingTimeInterval(3600),
            thanksCountedKeysAtMarker: [.init(houseworkId: "laundry", senderId: "partner")],
            receivedThanksCount: 3,
            requestedTriggers: [.purchase],
            lastRequestedAt: referenceDate.addingTimeInterval(7200)
        )
        client.save(state)

        // Act

        let actual = client.load()

        // Assert

        #expect(actual == state)
    }

    @Test("記録が無ければnilを返す")
    func loadWithoutState() throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = AppReviewStateClient.live(userDefaults: defaults.userDefaults)

        // Act

        let actual = client.load()

        // Assert

        #expect(actual == nil)
    }

    @Test("既存のキーに読めない値が入っていれば、記録が無いものとしてnilを返す")
    func loadBrokenState() throws {
        // Arrange

        let defaults = try TestUserDefaults()
        defaults.userDefaults.set(Data("broken".utf8), forKey: "appReviewState")
        let client = AppReviewStateClient.live(userDefaults: defaults.userDefaults)

        // Act

        let actual = client.load()

        // Assert

        #expect(actual == nil)
    }

}

extension UserDefaultsClientTest.EncouragementCommentCacheCase {

    @Test("保存したコメントを読み出す")
    func loadSavedCache() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = EncouragementCommentCacheClient.live(userDefaults: defaults.userDefaults)
        let cache = EncouragementCommentCache(
            userId: "own",
            day: referenceDate,
            milestone: .inProgress,
            comment: .init(text: "おつかれさま", kind: .selfPraise, source: .generated)
        )
        await client.save(cache)

        // Act

        let actual = await client.load()

        // Assert

        #expect(actual == cache)
    }

    @Test("既存のキーに読めない値が入っていれば、保存していないものとしてnilを返す")
    func loadBrokenCache() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        defaults.userDefaults.set(Data("broken".utf8), forKey: "encouragementCommentCache")
        let client = EncouragementCommentCacheClient.live(userDefaults: defaults.userDefaults)

        // Act

        let actual = await client.load()

        // Assert

        #expect(actual == nil)
    }

}

extension UserDefaultsClientTest.SentInvitationCase {

    @Test("保存した招待を読み出す")
    func loadSavedInvitation() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = SentInvitationClient.live(userDefaults: defaults.userDefaults)
        let invitation = SentCohabitantInvitation(accountId: "own", token: "token", expiresAt: referenceDate)
        await client.save(invitation)

        // Act

        let actual = await client.load()

        // Assert

        #expect(actual == invitation)
    }

    @Test("消した後はnilを返す")
    func loadAfterClear() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = SentInvitationClient.live(userDefaults: defaults.userDefaults)
        await client.save(.init(accountId: "own", token: "token", expiresAt: referenceDate))
        await client.clear()

        // Act

        let actual = await client.load()

        // Assert

        #expect(actual == nil)
    }

    @Test("既存のキーに読めない値が入っていれば、送っていないものとしてnilを返す")
    func loadBrokenInvitation() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        defaults.userDefaults.set(Data("broken".utf8), forKey: "sentCohabitantInvitation")
        let client = SentInvitationClient.live(userDefaults: defaults.userDefaults)

        // Act

        let actual = await client.load()

        // Assert

        #expect(actual == nil)
    }

}

extension UserDefaultsClientTest.FlagCase {

    @Test("通知の案内: 未設定ならfalse、既存のキーにtrueがあればtrue、保存した値を読み出す")
    func notificationGuideState() async throws {
        // Arrange

        let unset = try TestUserDefaults()
        let stored = try TestUserDefaults()
        stored.userDefaults.set(true, forKey: "hasGuidedNotificationPermissionOnOnboarding")
        let saved = try TestUserDefaults()
        await NotificationGuideStateClient.live(userDefaults: saved.userDefaults).saveHasGuidedOnOnboarding(true)

        // Act

        let actual = await [unset, stored, saved].asyncMap {
            await NotificationGuideStateClient.live(userDefaults: $0.userDefaults).loadHasGuidedOnOnboarding()
        }

        // Assert

        #expect(actual == [false, true, true])
    }

    @Test("グループ登録後のチュートリアル: 未設定ならfalse、既存のキーにtrueがあればtrue、保存した値を読み出す")
    func registrationTutorialState() async throws {
        // Arrange

        let unset = try TestUserDefaults()
        let stored = try TestUserDefaults()
        stored.userDefaults.set(true, forKey: "isPendingRegistrationTutorial")
        let saved = try TestUserDefaults()
        await RegistrationTutorialStateClient.live(userDefaults: saved.userDefaults).saveIsPending(true)

        // Act

        let actual = await [unset, stored, saved].asyncMap {
            await RegistrationTutorialStateClient.live(userDefaults: $0.userDefaults).loadIsPending()
        }

        // Assert

        #expect(actual == [false, true, true])
    }

}

extension UserDefaultsClientTest.ScreenTutorialStateCase {

    @Test("見たと記録した画面だけtrueを返し、既存のキーに入れた画面もtrueを返す")
    func loadHasSeenPerScreen() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        defaults.userDefaults.set(true, forKey: "hasSeenScreenTutorial_housework_template")
        let client = ScreenTutorialStateClient.live(userDefaults: defaults.userDefaults)
        await client.saveHasSeen(.registerHousework, true)

        // Act

        let actual = await ScreenTutorial.allCases.asyncMap { await client.loadHasSeen($0) }

        // Assert

        #expect(actual == [true, true])
    }

    @Test("記録が無ければ、どの画面もfalseを返す")
    func loadHasSeenWithoutRecord() async throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = ScreenTutorialStateClient.live(userDefaults: defaults.userDefaults)

        // Act

        let actual = await ScreenTutorial.allCases.asyncMap { await client.loadHasSeen($0) }

        // Assert

        #expect(actual == [false, false])
    }

}

private extension Sequence {

    func asyncMap<T>(_ transform: (Element) async -> T) async -> [T] {
        var results: [T] = []
        for element in self {
            await results.append(transform(element))
        }
        return results
    }

}
