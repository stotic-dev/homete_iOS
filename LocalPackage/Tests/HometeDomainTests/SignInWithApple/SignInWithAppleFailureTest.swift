//
//  SignInWithAppleFailureTest.swift
//  LocalPackage
//

// AuthenticationServicesはAppleのプラットフォームにしか無いため、Linuxではこのテストを流さない（doc/adr/0080）
#if canImport(AuthenticationServices)
import AuthenticationServices
@testable import HometeDomain
import Testing

struct SignInWithAppleFailureTest {

    @Test(
        "Appleのシートから返ったエラーのコードを、キャンセルと失敗の種類に置き換える",
        arguments: [
            (ASAuthorizationError.Code.canceled, SignInWithAppleFailure.canceled),
            (.unknown, .failed(.unknown)),
            (.invalidResponse, .failed(.invalidResponse)),
            (.notHandled, .failed(.notHandled)),
            (.failed, .failed(.failed)),
            (.notInteractive, .failed(.notInteractive)),
            (.matchedExcludedCredential, .failed(.otherCode(1006))),
        ]
    )
    func initWithAuthorizationError(code: ASAuthorizationError.Code, expected: SignInWithAppleFailure) {
        // Arrange

        let error = ASAuthorizationError(code)

        // Act

        let actual = SignInWithAppleFailure(authorizationError: error)

        // Assert

        #expect(actual == expected)
    }

    @Test("ASAuthorizationErrorではないエラーは、その他のエラーによる失敗にする")
    func initWithOtherError() {
        // Arrange

        let error = DomainError.failAuth

        // Act

        let actual = SignInWithAppleFailure(authorizationError: error)

        // Assert

        #expect(actual == .failed(.otherError))
    }

}
#endif
