//
//  SignInWithAppleFailure.swift
//  LocalPackage
//

// AuthenticationServicesはAppleのプラットフォームにしか無いため、Linux（CLI・行動テスト）ではAppleのエラーからの置き換えをビルドしない（doc/adr/0080）
#if canImport(AuthenticationServices)
import AuthenticationServices
#endif

/// Sign in with Appleで、Firebaseへのサインインに進む前に失敗したこと
public enum SignInWithAppleFailure: Error, Equatable, Sendable {

    /// ユーザーがAppleのシートを閉じた
    case canceled
    /// キャンセル以外の理由で失敗した
    case failed(SignInWithAppleFailureReason)

}

#if canImport(AuthenticationServices)
public extension SignInWithAppleFailure {

    /// Appleのシートから返ったエラーを、失敗の種類に置き換える
    /// - Parameter error: `ASAuthorizationController`から返ったエラー
    init(authorizationError error: any Error) {
        guard let authorizationError = error as? ASAuthorizationError else {
            self = .failed(.otherError)
            return
        }

        switch authorizationError.code {
        case .canceled:
            self = .canceled

        case .unknown:
            self = .failed(.unknown)

        case .invalidResponse:
            self = .failed(.invalidResponse)

        case .notHandled:
            self = .failed(.notHandled)

        case .failed:
            self = .failed(.failed)

        case .notInteractive:
            self = .failed(.notInteractive)

        default:
            self = .failed(.otherCode(authorizationError.code.rawValue))
        }
    }

}
#endif

/// Sign in with Appleがキャンセル以外で失敗した理由
public enum SignInWithAppleFailureReason: Equatable, Sendable {

    /// `ASAuthorizationError.unknown`（Appleアカウントにサインインしていない端末などで返る）
    case unknown
    /// `ASAuthorizationError.invalidResponse`
    case invalidResponse
    /// `ASAuthorizationError.notHandled`
    case notHandled
    /// `ASAuthorizationError.failed`
    case failed
    /// `ASAuthorizationError.notInteractive`
    case notInteractive
    /// 上のどれでもない`ASAuthorizationError`のコード
    case otherCode(Int)
    /// `ASAuthorizationError`ではないエラー
    case otherError
    /// 認証は通ったが、受け取った資格情報からトークンを取り出せなかった
    case invalidCredential

}
