//
//  SignInWithAppleFailureReason+Analytics.swift
//  LocalPackage
//

extension SignInWithAppleFailureReason {

    /// `login`イベントの`kind`に送る値
    var analyticsValue: String {
        switch self {
        case .unknown:
            "unknown"

        case .invalidResponse:
            "invalid_response"

        case .notHandled:
            "not_handled"

        case .failed:
            "failed"

        case .notInteractive:
            "not_interactive"

        case let .otherCode(code):
            // 新しいOSで増えたコードも、GA上で数値から引けるようにする
            "code_\(code)"

        case .otherError:
            "other_error"

        case .invalidCredential:
            "invalid_credential"
        }
    }

}
