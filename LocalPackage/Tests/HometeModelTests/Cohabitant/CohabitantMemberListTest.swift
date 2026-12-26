//
//  CohabitantMemberListTest.swift
//  LocalPackage
//

import HometeModel
import Testing

struct CohabitantMemberListTest {

    @Test("同じユーザーIDのメンバーを足すと、2人にせず、足したほうに差し替える")
    func insertReplacesSameMember() {
        // Arrange

        var list = CohabitantMemberList(
            value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
            ownId: "own"
        )

        // Act

        list.insert(.init(
            id: "partner",
            userName: "はなちゃん",
            profileImageStoragePath: "Account/partner/ProfileImages/a.jpg"
        ))

        // Assert

        #expect(list.value == [
            .init(id: "own", userName: "たいち"),
            .init(id: "partner", userName: "はなちゃん", profileImageStoragePath: "Account/partner/ProfileImages/a.jpg"),
        ])
    }

}
