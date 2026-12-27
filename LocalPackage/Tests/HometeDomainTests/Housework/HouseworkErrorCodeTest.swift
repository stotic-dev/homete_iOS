//
//  HouseworkErrorCodeTest.swift
//  hometeTests
//

import HometeDomain
import Testing

struct HouseworkErrorCodeTest {

    @Test(
        "理由のコードがあれば、同じテンプレートの家事の重複だけ登録済みにし、ほかのコードと知らないコードは同居人が先に変更したにする",
        arguments: [
            ("template-housework-already-exists", DomainError.houseworkAlreadyRegistered),
            ("housework-state-mismatch", .houseworkChangedByOther),
            ("housework-not-completed", .houseworkChangedByOther),
            ("housework-not-incomplete", .houseworkChangedByOther),
            ("executor-point-total-mismatch", .houseworkChangedByOther),
            ("invalid-housework-point", .houseworkChangedByOther),
            ("unknown-code", .houseworkChangedByOther),
        ]
    )
    func withServerCode(serverCode: String, expected: DomainError) {
        // Act

        // メッセージが重複の書き出しでも、コードを優先する
        let actual = DomainError.houseworkPreconditionFailed(
            serverCode: serverCode,
            message: "Template housework daily-1 already exists for 2026-01-01"
        )

        // Assert

        #expect(actual == expected)
    }

    @Test(
        "理由のコードが無い（homete_backend #49より前の）サーバーなら、メッセージの書き出しで同じテンプレートの家事の重複を見分ける",
        arguments: [
            ("Template housework daily-1 already exists for 2026-01-01", DomainError.houseworkAlreadyRegistered),
            ("Housework state does not match expectedState", .houseworkChangedByOther),
            ("", .houseworkChangedByOther),
        ]
    )
    func withoutServerCode(message: String, expected: DomainError) {
        // Act

        let actual = DomainError.houseworkPreconditionFailed(serverCode: nil, message: message)

        // Assert

        #expect(actual == expected)
    }

}
