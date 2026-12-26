//
//  ScreenNavigationPathTest.swift
//  LocalPackage
//

@testable import HometeAppCore
import Testing

struct ScreenNavigationPathTest {

    @Test("pushすると、積んだ画面の並びの一番上に足す")
    func pushAppendsRoute() {
        // Arrange

        let navigation = ScreenNavigationPath<DashboardRoute>(path: [.thanksTargetList])

        // Act

        navigation.push(.pastThanksTargetList)

        // Assert

        #expect(navigation.path == [.thanksTargetList, .pastThanksTargetList])
    }

    @Test("popすると、一番上の画面だけを外す")
    func popRemovesLastRoute() {
        // Arrange

        let navigation = ScreenNavigationPath<DashboardRoute>(path: [.thanksTargetList, .pastThanksTargetList])

        // Act

        navigation.pop()

        // Assert

        #expect(navigation.path == [.thanksTargetList])
    }

    @Test("何も積んでいないときにpopしても、何も起きない")
    func popOnEmptyPathDoesNothing() {
        // Arrange

        let navigation = ScreenNavigationPath<DashboardRoute>()

        // Act

        navigation.pop()

        // Assert

        #expect(navigation.path == [])
    }

}
