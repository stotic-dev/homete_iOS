//
//  UserDefaultsClientTest+EncouragementDisplayRecord.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometePersistence
import Testing

extension UserDefaultsClientTest {

    struct EncouragementDisplayRecordCase {}

}

private let referenceDay = Date(timeIntervalSince1970: 1_800_000_000)

extension UserDefaultsClientTest.EncouragementDisplayRecordCase {

    @Test("保存した届いたありがとうの記録を読み出す")
    func loadSavedReceivedThanks() throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = EncouragementDisplayRecordClient.live(userDefaults: defaults.userDefaults)
        let record = ReceivedThanksDisplayRecord(
            day: referenceDay,
            shownCount: 2,
            dismissedLatestSentAt: referenceDay.addingTimeInterval(3600)
        )
        client.saveReceivedThanks(record)

        // Act

        let actual = client.loadReceivedThanks()

        // Assert

        #expect(actual == record)
    }

    @Test("保存した過去の促しの記録を読み出す")
    func loadSavedPastThanksPrompt() throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = EncouragementDisplayRecordClient.live(userDefaults: defaults.userDefaults)
        let record = PastThanksPromptDisplayRecord(day: referenceDay, shownCount: 1)
        client.savePastThanksPrompt(record)

        // Act

        let actual = client.loadPastThanksPrompt()

        // Assert

        #expect(actual == record)
    }

    @Test("記録が無ければ、まだ出していない記録を返す")
    func loadWithoutRecord() throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let client = EncouragementDisplayRecordClient.live(userDefaults: defaults.userDefaults)

        // Act

        let actual = (client.loadReceivedThanks(), client.loadPastThanksPrompt())

        // Assert

        #expect(actual == (ReceivedThanksDisplayRecord(), PastThanksPromptDisplayRecord()))
    }

    @Test("@AppStorageで保存していた頃のキーに入っている記録を読み出す")
    func loadRecordSavedWithAppStorage() throws {
        // Arrange

        let defaults = try TestUserDefaults()
        let receivedThanks = ReceivedThanksDisplayRecord(day: referenceDay, shownCount: 3)
        let pastThanksPrompt = PastThanksPromptDisplayRecord(day: referenceDay, shownCount: 2)
        defaults.userDefaults.set(receivedThanks.rawValue, forKey: "receivedThanksDisplayRecord")
        defaults.userDefaults.set(pastThanksPrompt.rawValue, forKey: "pastThanksPromptDisplayRecord")
        let client = EncouragementDisplayRecordClient.live(userDefaults: defaults.userDefaults)

        // Act

        let actual = (client.loadReceivedThanks(), client.loadPastThanksPrompt())

        // Assert

        #expect(actual == (receivedThanks, pastThanksPrompt))
    }

}
