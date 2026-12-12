//
//  CohabitantRegistrationPeerIDTest.swift
//  LocalPackage
//

@testable import HometeModel
import Testing

// swiftlint:disable:next convenience_type
enum CohabitantRegistrationPeerIDTest {

    struct MakeCase {}
    struct IsMadeCase {}

    /// テストで使う一意な値（`UUID().uuidString`と同じ36文字）
    static let uniqueId = "123E4567-E89B-12D3-A456-426614174000"

}

extension CohabitantRegistrationPeerIDTest.MakeCase {

    @Test(
        "ユーザー名と一意な値を合わせて63バイトに収まるなら、ユーザー名をそのまま使う",
        arguments: [
            // 半角10文字（10バイト）
            "abcdefghij",
            // 全角8文字（24バイト。ユーザー名に使える26バイトに収まる）
            "あいうえおかきく",
            // 4バイトの絵文字6文字（24バイト）
            "😀😀😀😀😀😀",
        ]
    )
    func make_fitsLimit_keepsUserName(userName: String) {
        // Arrange
        let expected = CohabitantRegistrationPeerID(
            displayName: "\(userName)_123E4567-E89B-12D3-A456-426614174000"
        )

        // Act
        let actual = CohabitantRegistrationPeerID.make(
            userName: userName,
            uniqueId: CohabitantRegistrationPeerIDTest.uniqueId
        )

        // Assert
        #expect(actual == expected)
    }

    @Test(
        "63バイトを超えるなら、ユーザー名を文字の境目で切り詰めて「…」を付ける",
        arguments: [
            // 全角9文字（27バイト）→ 全角7文字（21バイト）＋「…」（3バイト）
            (userName: "あいうえおかきくけ", expectedUserName: "あいうえおかき…"),
            // 全角10文字（30バイト）
            (userName: "あいうえおかきくけこ", expectedUserName: "あいうえおかき…"),
            // 4バイトの絵文字7文字（28バイト）→ 5文字（20バイト）＋「…」
            (userName: "😀😀😀😀😀😀😀", expectedUserName: "😀😀😀😀😀…"),
            // 半角と全角の混在（1＋27バイト）→ 半角1文字＋全角7文字（22バイト）＋「…」
            (userName: "aあいうえおかきくけ", expectedUserName: "aあいうえおかき…"),
            // 1文字で25バイトの合成の絵文字は、途中で切らずに丸ごと落とす
            (userName: "👨‍👩‍👧‍👦👨‍👩‍👧‍👦", expectedUserName: "…"),
        ]
    )
    func make_exceedsLimit_truncatesUserName(userName: String, expectedUserName: String) {
        // Arrange
        let expected = CohabitantRegistrationPeerID(
            displayName: "\(expectedUserName)_123E4567-E89B-12D3-A456-426614174000"
        )

        // Act
        let actual = CohabitantRegistrationPeerID.make(
            userName: userName,
            uniqueId: CohabitantRegistrationPeerIDTest.uniqueId
        )

        // Assert
        #expect(actual == expected)
    }

    @Test(
        "どんなユーザー名でも、displayNameはMCPeerIDの上限（UTF-8で63バイト）に収まる",
        arguments: [
            "abcdefghij",
            "あいうえおかきく",
            "あいうえおかきくけ",
            "あいうえおかきくけこ",
            "😀😀😀😀😀😀😀😀😀😀",
            "👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦",
            "🇯🇵🇯🇵🇯🇵🇯🇵🇯🇵🇯🇵🇯🇵🇯🇵🇯🇵🇯🇵",
        ]
    )
    func make_anyUserName_fitsMCPeerIDLimit(userName: String) {
        // Act
        let actual = CohabitantRegistrationPeerID.make(
            userName: userName,
            uniqueId: CohabitantRegistrationPeerIDTest.uniqueId
        )

        // Assert
        #expect(actual.displayName.utf8.count <= 63)
    }

    @Test("切り詰めたIDの一覧に出す名前は、切り詰めたユーザー名になる")
    func make_truncated_userNameIsTruncatedName() {
        // Arrange
        let peerID = CohabitantRegistrationPeerID.make(
            userName: "あいうえおかきくけこ",
            uniqueId: CohabitantRegistrationPeerIDTest.uniqueId
        )

        // Act
        let actual = peerID.userName

        // Assert
        #expect(actual == "あいうえおかき…")
    }

}

extension CohabitantRegistrationPeerIDTest.IsMadeCase {

    @Test(
        "同じユーザー名で作ったIDなら使い回せる",
        arguments: [
            // 修正前のアプリが保存したID（切り詰めなし）
            (displayName: "たろう_123E4567-E89B-12D3-A456-426614174000", userName: "たろう"),
            // 切り詰めたID
            (displayName: "あいうえおかき…_123E4567-E89B-12D3-A456-426614174000", userName: "あいうえおかきくけこ"),
            // ユーザー名に`_`を含むID
            (displayName: "taro_jiro_123E4567-E89B-12D3-A456-426614174000", userName: "taro_jiro"),
        ]
    )
    func isMade_sameUserName_returnsTrue(displayName: String, userName: String) {
        // Arrange
        let peerID = CohabitantRegistrationPeerID(displayName: displayName)

        // Act
        let actual = peerID.isMade(byUserName: userName)

        // Assert
        #expect(actual == true)
    }

    @Test(
        "違うユーザー名で作ったIDは使い回さない",
        arguments: [
            // ユーザー名を変えた
            (displayName: "たろう_123E4567-E89B-12D3-A456-426614174000", userName: "じろう"),
            // 前方だけが一致する（修正前は`hasPrefix`で比べていたため使い回していた）
            (displayName: "たろう_123E4567-E89B-12D3-A456-426614174000", userName: "たろ"),
            // 切り詰め後が同じでも、切り詰める前のユーザー名が上限に収まるなら別のID
            (displayName: "あいうえおかき…_123E4567-E89B-12D3-A456-426614174000", userName: "あいうえおかき"),
            // 区切りの無い値
            (displayName: "たろう", userName: "たろう"),
        ]
    )
    func isMade_differentUserName_returnsFalse(displayName: String, userName: String) {
        // Arrange
        let peerID = CohabitantRegistrationPeerID(displayName: displayName)

        // Act
        let actual = peerID.isMade(byUserName: userName)

        // Assert
        #expect(actual == false)
    }

}
