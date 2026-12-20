//
//  ProfileSettingBehaviorTests.swift
//  AgentToolsPackage
//

import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// プロフィール設定のシナリオは、Storageを使うのでfixtureだけで動く
@MainActor
@Suite(.supported(by: .profile))
struct ProfileSettingBehaviorTests {

    private let account = Scenario.account
    private let registeredPath = Scenario.registeredProfileImagePath
    /// 最初に上げた画像の保存先
    private let firstUploadedPath = ProfileImage.storagePath(userId: Scenario.account.id, imageId: "image-1")

    // MARK: - ユーザー名

    @Test("ユーザー名を変えて保存すると、自分のアカウントの名前が変わり、ほかの項目はそのままサーバーに書かれ、シートを閉じる")
    func saveUserName() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileWithImage)
        try driver.perform("inputUserName", ["name": "はなこ"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let actual = await Outcome(snapshot: driver.snapshot, serverAccount: driver.profileBackend.account)
        #expect(actual == Outcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: [],
                profileSetting: .init(
                    userName: "はなこ",
                    remainingCharacters: 7,
                    savedUserName: "はなこ",
                    accountUserName: "はなこ",
                    profileImageStoragePath: registeredPath,
                    finished: true
                )
            ),
            serverAccount: account.replacingUserName("はなこ").replacingProfileImageStoragePath(registeredPath)
        ))
    }

    @Test("アカウント登録と同じく、10文字を超えたユーザー名は保存できない")
    func cannotSaveTooLongUserName() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)

        // Act

        try driver.perform("inputUserName", ["name": "あいうえおかきくけこさ"])

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .profileSetting,
            availableActions: profileSettingActions(),
            profileSetting: .init(
                userName: "あいうえおかきくけこさ",
                remainingCharacters: -1,
                savedUserName: "たいち",
                accountUserName: "たいち"
            )
        ))
    }

    @Test("ユーザー名を保存できなかったら、失敗を出して前の名前を残し、入力はそのまま残して保存し直せる")
    func saveUserNameFailed() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileSaveFails)
        try driver.perform("inputUserName", ["name": "はなこ"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let actual = await Outcome(snapshot: driver.snapshot, serverAccount: driver.profileBackend.account)
        #expect(actual == Outcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(canSaveUserName: true, hasError: true),
                profileSetting: .init(
                    userName: "はなこ",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    profileImageStoragePath: registeredPath,
                    error: "userNameSaveFailed"
                )
            ),
            serverAccount: account.replacingProfileImageStoragePath(registeredPath)
        ))
    }

    @Test("閉じるボタンを押すと、何も保存せずにシートを閉じる")
    func close() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)

        // Act

        try driver.perform("close")

        // Assert

        let actual = await Outcome(snapshot: driver.snapshot, serverAccount: driver.profileBackend.account)
        #expect(actual == Outcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: [],
                profileSetting: .init(
                    userName: "たいち",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    finished: true
                )
            ),
            serverAccount: account
        ))
    }

    // MARK: - プロフィール画像

    @Test("写真を選ぶと、新しい画像に差し替え、前の画像はStorageから消す")
    func pickImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileWithImage)

        // Act

        try await driver.performAndSettle("pickImage")

        // Assert

        let actual = await ImageOutcome(
            snapshot: driver.snapshot,
            serverAccount: driver.profileBackend.account,
            imagePaths: driver.profileBackend.imagePaths
        )
        #expect(actual == ImageOutcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(),
                profileSetting: .init(
                    userName: "たいち",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    profileImageStoragePath: firstUploadedPath
                )
            ),
            serverAccount: account.replacingProfileImageStoragePath(firstUploadedPath),
            imagePaths: [firstUploadedPath]
        ))
    }

    @Test("画像を保存できなかったら、失敗を出し、前の画像を残す")
    func pickImageFailed() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileSaveFails)

        // Act

        try await driver.performAndSettle("pickImage")

        // Assert

        let actual = await ImageOutcome(
            snapshot: driver.snapshot,
            serverAccount: driver.profileBackend.account,
            imagePaths: driver.profileBackend.imagePaths
        )
        #expect(actual == ImageOutcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(hasError: true),
                profileSetting: .init(
                    userName: "たいち",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    profileImageStoragePath: registeredPath,
                    error: "imageSaveFailed"
                )
            ),
            serverAccount: account.replacingProfileImageStoragePath(registeredPath),
            imagePaths: [registeredPath]
        ))
    }

    @Test("読み込めない写真を選ぶと、読めない失敗を出し、閉じると消える")
    func pickUnreadableImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try await driver.performAndSettle("pickUnreadableImage")
        let errorSnapshot = driver.snapshot.profileSetting

        // Act

        try driver.perform("dismissError")

        // Assert

        let actual = [errorSnapshot?.error, driver.snapshot.profileSetting?.error]
        #expect(actual == ["imageUnreadable", nil])
    }

}

private extension ProfileSettingBehaviorTests {

    struct Outcome: Equatable {

        let snapshot: AppSnapshot
        let serverAccount: Account

    }

    struct ImageOutcome: Equatable {

        let snapshot: AppSnapshot
        let serverAccount: Account
        let imagePaths: Set<String>

    }

}

/// プロフィール設定で実行できる操作
func profileSettingActions(canSaveUserName: Bool = false, hasError: Bool = false) -> [ActionDescriptor] {
    var actions = [
        ActionDescriptor(name: "inputUserName", summary: "ユーザー名を入力する（入力欄の内容を置き換える）", arguments: ["name"]),
    ]
    if canSaveUserName {
        actions.append(ActionDescriptor(name: "save", summary: "右上の✓を押してユーザー名を保存する（保存できたらシートを閉じる）"))
    }
    actions += [
        ActionDescriptor(name: "pickImage", summary: "「プロフィール画像を変更」から写真を選ぶ"),
        ActionDescriptor(
            name: "pickUnreadableImage",
            summary: "「プロフィール画像を変更」から、読み込めない写真（iCloudから取り寄せられないなど）を選ぶ"
        ),
    ]
    actions.append(ActionDescriptor(name: "close", summary: "左上の閉じるボタンを押す"))
    if hasError {
        actions.append(ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる"))
    }
    return actions
}
