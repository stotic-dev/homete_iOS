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
    private let registeredPath = "Account/own/ProfileImages/registered.jpg"
    /// 最初に上げた画像の保存先
    private let firstUploadedPath = "Account/own/ProfileImages/image-1.jpg"

    // MARK: - ユーザー名

    @Test("ユーザー名を変えて保存すると、自分のアカウントの名前だけが変わってサーバーに書かれ、シートを閉じる")
    func saveUserName() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileWithImage)
        try driver.perform("inputUserName", ["name": "はなこ"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let actual = await outcome(driver)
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
            serverAccount: makeServerAccount(userName: "はなこ", profileImageStoragePath: registeredPath),
            imagePaths: [registeredPath]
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

    // MARK: - 写真を選んで切り抜く

    @Test("写真を選ぶと、画像の短辺いっぱいの範囲で、範囲を決める画面を出す")
    func pickImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)

        // Act

        try await driver.performAndSettle("pickImage")

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .profileImageCrop,
            availableActions: profileImageCropActions,
            profileSetting: .init(
                userName: "たいち",
                remainingCharacters: 7,
                savedUserName: "たいち",
                accountUserName: "たいち",
                crop: .init(imageWidth: 400, imageHeight: 300, zoom: 1, originX: 50, originY: 0, side: 300)
            )
        ))
    }

    @Test("範囲を決める画面でピンチ・ドラッグすると、画像からはみ出さない範囲で枠を拡大・移動する")
    func zoomAndMoveCrop() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try await driver.performAndSettle("pickImage")

        // Act

        try driver.perform("zoomCrop", ["scale": "2"])
        try driver.perform("moveCrop", ["x": "1000", "y": "-20"])

        // Assert

        // 拡大率2で一辺150。右へは画像の端（x=250から400）で止まり、上へは20動く
        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .profileImageCrop,
            availableActions: profileImageCropActions,
            profileSetting: .init(
                userName: "たいち",
                remainingCharacters: 7,
                savedUserName: "たいち",
                accountUserName: "たいち",
                crop: .init(imageWidth: 400, imageHeight: 300, zoom: 2, originX: 250, originY: 55, side: 150)
            )
        ))
    }

    @Test("範囲を決める画面で「完了」を押すと、切り抜いた画像をプレビューに出し、まだ何も保存しない")
    func confirmCrop() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileWithImage)
        try await driver.performAndSettle("pickImage")

        // Act

        try await driver.performAndSettle("confirmCrop")

        // Assert

        let actual = await outcome(driver)
        #expect(actual == Outcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(canSave: true),
                profileSetting: .init(
                    userName: "たいち",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    profileImageStoragePath: registeredPath,
                    hasPendingImage: true
                )
            ),
            serverAccount: makeServerAccount(profileImageStoragePath: registeredPath),
            imagePaths: [registeredPath]
        ))
    }

    @Test("範囲を決める画面で「キャンセル」を押すと、プレビューを変えずに閉じる")
    func cancelCrop() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try await driver.performAndSettle("pickImage")

        // Act

        try driver.perform("cancelCrop")

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .profileSetting,
            availableActions: profileSettingActions(),
            profileSetting: .init(
                userName: "たいち",
                remainingCharacters: 7,
                savedUserName: "たいち",
                accountUserName: "たいち"
            )
        ))
    }

    @Test("読み込めない写真を選ぶと、読めない失敗を出し、閉じると消える")
    func pickUnreadableImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try await driver.performAndSettle("pickUnreadableImage")
        let errorSnapshot = driver.snapshot

        // Act

        try driver.perform("dismissError")

        // Assert

        let actual = [errorSnapshot, driver.snapshot]
        #expect(actual == [
            AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(hasError: true),
                profileSetting: .init(
                    userName: "たいち",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    error: "imageUnreadable"
                )
            ),
            AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(),
                profileSetting: .init(
                    userName: "たいち",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち"
                )
            ),
        ])
    }

    // MARK: - 保存

    @Test("名前と画像を変えて保存すると、まとめて保存して前の画像をStorageから消し、シートを閉じる")
    func saveUserNameAndImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileWithImage)
        try driver.perform("inputUserName", ["name": "はなこ"])
        try await driver.performAndSettle("pickImage")
        try await driver.performAndSettle("confirmCrop")

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let actual = await outcome(driver)
        #expect(actual == Outcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: [],
                profileSetting: .init(
                    userName: "はなこ",
                    remainingCharacters: 7,
                    savedUserName: "はなこ",
                    accountUserName: "はなこ",
                    profileImageStoragePath: firstUploadedPath,
                    finished: true
                )
            ),
            serverAccount: makeServerAccount(userName: "はなこ", profileImageStoragePath: firstUploadedPath),
            imagePaths: [firstUploadedPath]
        ))
    }

    @Test("保存できなかったら、失敗を出して前の名前と画像を残し、入力とプレビューは残して保存し直せる")
    func saveFailed() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profileSaveFails)
        try driver.perform("inputUserName", ["name": "はなこ"])
        try await driver.performAndSettle("pickImage")
        try await driver.performAndSettle("confirmCrop")

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let actual = await outcome(driver)
        #expect(actual == Outcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: profileSettingActions(canSave: true, hasError: true),
                profileSetting: .init(
                    userName: "はなこ",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    profileImageStoragePath: registeredPath,
                    hasPendingImage: true,
                    error: "userNameSaveFailed"
                )
            ),
            serverAccount: makeServerAccount(profileImageStoragePath: registeredPath),
            imagePaths: [registeredPath]
        ))
    }

    // MARK: - 閉じる

    @Test("変更が無ければ、閉じるボタンで何も保存せずにシートを閉じる")
    func close() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)

        // Act

        try driver.perform("close")

        // Assert

        let actual = await outcome(driver)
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
            serverAccount: account,
            imagePaths: []
        ))
    }

    @Test(
        "ユーザー名を変えたまま閉じようとすると、閉じずに破棄の確認を出す",
        arguments: ["close", "dismiss"]
    )
    func closeWithUserNameChanges(action: String) async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try driver.perform("inputUserName", ["name": "はなこ"])

        // Act

        try driver.perform(action)

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .profileSetting,
            availableActions: discardConfirmProfileActions,
            profileSetting: .init(
                userName: "はなこ",
                remainingCharacters: 7,
                savedUserName: "たいち",
                accountUserName: "たいち",
                isPresentedDiscardConfirm: true
            )
        ))
    }

    @Test("切り抜いた画像を保存しないまま閉じようとすると、閉じずに破棄の確認を出す")
    func closeWithImageChanges() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try await driver.performAndSettle("pickImage")
        try await driver.performAndSettle("confirmCrop")

        // Act

        try driver.perform("dismiss")

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .profileSetting,
            availableActions: discardConfirmProfileActions,
            profileSetting: .init(
                userName: "たいち",
                remainingCharacters: 7,
                savedUserName: "たいち",
                accountUserName: "たいち",
                hasPendingImage: true,
                isPresentedDiscardConfirm: true
            )
        ))
    }

    @Test("破棄の確認で「破棄して閉じる」を押すと、何も保存せずにシートを閉じる")
    func confirmDiscard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try driver.perform("inputUserName", ["name": "はなこ"])
        try await driver.performAndSettle("pickImage")
        try await driver.performAndSettle("confirmCrop")
        try driver.perform("close")

        // Act

        try await driver.performAndSettle("confirmDiscard")

        // Assert

        let actual = await outcome(driver)
        #expect(actual == Outcome(
            snapshot: AppSnapshot(
                currentScreen: .profileSetting,
                availableActions: [],
                profileSetting: .init(
                    userName: "はなこ",
                    remainingCharacters: 7,
                    savedUserName: "たいち",
                    accountUserName: "たいち",
                    hasPendingImage: true,
                    finished: true
                )
            ),
            serverAccount: account,
            imagePaths: []
        ))
    }

    @Test("破棄の確認で「編集を続ける」を押すと、入力を残したまま編集を続けられる")
    func cancelDiscard() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.profile)
        try driver.perform("inputUserName", ["name": "はなこ"])
        try driver.perform("close")

        // Act

        try driver.perform("cancelDiscard")

        // Assert

        #expect(driver.snapshot == AppSnapshot(
            currentScreen: .profileSetting,
            availableActions: profileSettingActions(canSave: true),
            profileSetting: .init(
                userName: "はなこ",
                remainingCharacters: 7,
                savedUserName: "たいち",
                accountUserName: "たいち"
            )
        ))
    }

}

private extension ProfileSettingBehaviorTests {

    struct Outcome: Equatable {

        let snapshot: AppSnapshot
        let serverAccount: Account
        let imagePaths: Set<String>

    }

    func outcome(_ driver: BehaviorDriver) async -> Outcome {
        await Outcome(
            snapshot: driver.snapshot,
            serverAccount: driver.profileBackend.account,
            imagePaths: driver.profileBackend.imagePaths
        )
    }

    /// 保存した後のサーバーのアカウント。名前と画像の保存先のほかは、シナリオのアカウントのまま残っていることを確かめる
    func makeServerAccount(userName: String = "たいち", profileImageStoragePath: String?) -> Account {
        Account(
            id: "own",
            userName: userName,
            cohabitantId: "fixture-cohabitant",
            isPremium: false,
            profileImageStoragePath: profileImageStoragePath
        )
    }

}

/// プロフィール設定で実行できる操作
func profileSettingActions(canSave: Bool = false, hasError: Bool = false) -> [ActionDescriptor] {
    var actions = [
        ActionDescriptor(name: "inputUserName", summary: "ユーザー名を入力する（入力欄の内容を置き換える）", arguments: ["name"]),
        ActionDescriptor(
            name: "pickImage",
            summary: "「プロフィール画像を変更」から写真（横400×縦300ピクセル）を選ぶ（範囲を決める画面を出す）"
        ),
        ActionDescriptor(
            name: "pickUnreadableImage",
            summary: "「プロフィール画像を変更」から、読み込めない写真（iCloudから取り寄せられないなど）を選ぶ"
        ),
    ]
    if canSave {
        actions.append(ActionDescriptor(
            name: "save",
            summary: "右上の✓を押して、変えたユーザー名と画像をまとめて保存する（保存できたらシートを閉じる）"
        ))
    }
    actions += [
        ActionDescriptor(name: "close", summary: "左上の閉じるボタンを押す（変更があれば破棄の確認を出す）"),
        ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプする（変更があれば閉じずに破棄の確認を出す）"),
    ]
    if hasError {
        actions.append(ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる"))
    }
    return actions
}

/// プロフィール画像にする範囲を決める画面で実行できる操作
let profileImageCropActions = [
    ActionDescriptor(
        name: "zoomCrop",
        summary: "ピンチして、枠の中心を保ったまま拡大・縮小する（scale: 倍率。1より大きいと拡大）",
        arguments: ["scale"]
    ),
    ActionDescriptor(
        name: "moveCrop",
        summary: "ドラッグして、枠を画像の上で動かす（x・y: 動かす量。画像のピクセル）",
        arguments: ["x", "y"]
    ),
    ActionDescriptor(name: "confirmCrop", summary: "「完了」を押す（切り抜いた画像をプレビューに出す。まだ保存しない）"),
    ActionDescriptor(name: "cancelCrop", summary: "「キャンセル」を押す（前のプレビューのまま閉じる）"),
]

/// プロフィール設定で、破棄の確認を出しているときに実行できる操作
let discardConfirmProfileActions = [
    ActionDescriptor(name: "confirmDiscard", summary: "破棄の確認で「破棄して閉じる」を押す"),
    ActionDescriptor(name: "cancelDiscard", summary: "破棄の確認で「編集を続ける」を押す"),
]
