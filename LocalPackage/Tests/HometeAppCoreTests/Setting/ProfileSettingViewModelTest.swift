//
//  ProfileSettingViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
@testable import HometeModel
import Testing

@MainActor
struct ProfileSettingViewModelTest {

    let previousPath = "Account/own/ProfileImages/previous.jpg"
    let newPath = "Account/own/ProfileImages/new.jpg"
    let source = ProfileImageSource(data: Data([0x01]), width: 400, height: 300)
    let croppedJPEG = Data([0xFF, 0xD8])
    let tasks = TaskTracker()

    // MARK: - ユーザー名

    @Test("開いた時点では、保存済みのユーザー名を入力欄に出し、変わっていないので保存できない")
    func initialState() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        let actual = Availability(viewModel.state)

        // Assert

        #expect(actual == Availability(
            state: .init(userName: .init(value: "たいち"), savedUserName: "たいち"),
            canSave: false,
            canPickImage: true,
            canClose: true
        ))
    }

    @Test(
        "ユーザー名は、アカウント登録と同じ規則を満たし、保存済みの名前から変わっているときだけ保存できる",
        arguments: [
            ("はなこ", true),
            ("たいち", false),
            ("", false),
            // アカウント登録と同じく10文字まで
            ("あいうえおかきくけこ", true),
            ("あいうえおかきくけこさ", false),
        ]
    )
    func canSaveUserName(input: String, expected: Bool) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.userNameChanged(input))

        // Assert

        let actual = Availability(viewModel.state)
        #expect(actual == Availability(
            state: .init(userName: .init(value: input), savedUserName: "たいち"),
            canSave: expected,
            canPickImage: true,
            canClose: true
        ))
    }

    // MARK: - 写真を選んで切り抜く

    @Test("写真を選ぶと、読み込む間は写真を選ばせず、読み込めたら画像の短辺いっぱいの範囲で、範囲を決める画面を出す")
    func pickImage() async {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.imagePicked(.init { [source] in source }))
        let preparingAvailability = Availability(viewModel.state)
        await tasks.waitUntilIdle()

        // Assert

        let actual = [preparingAvailability, Availability(viewModel.state)]
        #expect(actual == [
            .init(
                state: .init(userName: .init(value: "たいち"), savedUserName: "たいち", isPreparingImage: true),
                canSave: false,
                canPickImage: false,
                canClose: true
            ),
            .init(
                state: .init(
                    userName: .init(value: "たいち"),
                    savedUserName: "たいち",
                    cropping: .init(
                        source: source,
                        crop: .init(storedImageWidth: 400, imageHeight: 300, zoom: 1, centerX: 200, centerY: 150)
                    )
                ),
                canSave: false,
                canPickImage: true,
                canClose: true
            ),
        ])
    }

    @Test("選んだ写真を読み込めなかったら、読めない失敗を出し、範囲を決める画面は出さない")
    func loadImageFailed() async {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.imagePicked(.init { throw CancellationError() }))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(
            userName: .init(value: "たいち"),
            savedUserName: "たいち",
            error: .imageUnreadable
        ))
    }

    @Test("範囲を変えて「完了」を押すと、その範囲で切り抜いた画像をプレビューに出し、まだ何も保存しない")
    func confirmCrop() async {
        // Arrange

        let croppedRanges = TestBox(value: [ProfileImageCrop]())
        let uploadCount = TestBox(value: 0)
        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(
            accountStore: accountStore,
            imageClient: .init(upload: { _, _ in uploadCount.value += 1 }),
            cropImage: { [croppedJPEG] _, crop in
                croppedRanges.value.append(crop)
                return croppedJPEG
            }
        )
        await pickImage(into: viewModel)
        let movedCrop = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: 2).moved(x: 50, y: 0)
        viewModel.send(.cropChanged(movedCrop))

        // Act

        viewModel.send(.cropConfirmed)
        await tasks.waitUntilIdle()

        // Assert

        let actual = CropOutcome(
            croppedRanges: croppedRanges.value,
            uploadCount: uploadCount.value,
            account: accountStore.account,
            availability: Availability(viewModel.state)
        )
        #expect(actual == CropOutcome(
            croppedRanges: [movedCrop],
            uploadCount: 0,
            account: makeAccount(),
            availability: .init(
                state: .init(
                    userName: .init(value: "たいち"),
                    savedUserName: "たいち",
                    pendingImage: .init(data: croppedJPEG)
                ),
                canSave: true,
                canPickImage: true,
                canClose: true
            )
        ))
    }

    @Test("範囲を決める画面で「キャンセル」を押すと、前のプレビューのまま画面を閉じる")
    func cancelCrop() async {
        // Arrange

        let viewModel = makeViewModel()
        await pickImage(into: viewModel)

        // Act

        viewModel.send(.cropCancelled)

        // Assert

        #expect(viewModel.state == .init(userName: .init(value: "たいち"), savedUserName: "たいち"))
    }

    @Test("切り抜けなかったら、読めない失敗を出し、プレビューは変えない")
    func cropFailed() async {
        // Arrange

        let viewModel = makeViewModel(cropImage: { _, _ in throw DomainError.noNetwork })
        await pickImage(into: viewModel)

        // Act

        viewModel.send(.cropConfirmed)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(
            userName: .init(value: "たいち"),
            savedUserName: "たいち",
            error: .imageUnreadable
        ))
    }

    // MARK: - 保存

    @Test("保存すると、変えたユーザー名と切り抜いた画像をまとめて保存し、自分のアカウントに反映してシートを閉じる")
    func saveUserNameAndImage() async {
        // Arrange

        let uploads = TestBox(value: [Data]())
        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(
            accountStore: accountStore,
            imageClient: .init(upload: { data, _ in uploads.value.append(data) })
        )
        viewModel.send(.userNameChanged("はなこ"))
        await pickAndCropImage(into: viewModel)

        // Act

        viewModel.send(.saveTapped)
        let savingAvailability = Availability(viewModel.state)
        await tasks.waitUntilIdle()

        // Assert

        let actual = SaveOutcome(
            savingAvailability: savingAvailability,
            availability: Availability(viewModel.state),
            account: accountStore.account,
            uploads: uploads.value
        )
        #expect(actual == SaveOutcome(
            savingAvailability: .init(
                state: .init(
                    userName: .init(value: "はなこ"),
                    savedUserName: "たいち",
                    pendingImage: .init(data: croppedJPEG),
                    isSaving: true
                ),
                canSave: false,
                canPickImage: false,
                canClose: false
            ),
            availability: .init(
                state: .init(userName: .init(value: "はなこ"), savedUserName: "はなこ", isFinished: true),
                canSave: false,
                canPickImage: true,
                canClose: true
            ),
            account: makeAccount(userName: "はなこ", profileImageStoragePath: newPath),
            uploads: [croppedJPEG]
        ))
    }

    @Test("ユーザー名だけを変えて保存すると、画像は上げずに名前だけを保存する")
    func saveUserNameOnly() async {
        // Arrange

        let uploadCount = TestBox(value: 0)
        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(
            accountStore: accountStore,
            imageClient: .init(upload: { _, _ in uploadCount.value += 1 })
        )
        viewModel.send(.userNameChanged("はなこ"))

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let actual = SaveOutcome(
            savingAvailability: nil,
            availability: Availability(viewModel.state),
            account: accountStore.account,
            uploads: Array(repeating: croppedJPEG, count: uploadCount.value)
        )
        #expect(actual == SaveOutcome(
            savingAvailability: nil,
            availability: .init(
                state: .init(userName: .init(value: "はなこ"), savedUserName: "はなこ", isFinished: true),
                canSave: false,
                canPickImage: true,
                canClose: true
            ),
            account: makeAccount(userName: "はなこ"),
            uploads: []
        ))
    }

    @Test("画像だけを変えて保存すると、ユーザー名は書かずに画像だけを保存する")
    func saveImageOnly() async {
        // Arrange

        let uploads = TestBox(value: [Data]())
        let accountStore = makeAccountStore(
            accountInfoClient: .init(updateUserName: { _, _ in Issue.record("ユーザー名は書かない") })
        )
        let viewModel = makeViewModel(
            accountStore: accountStore,
            imageClient: .init(upload: { data, _ in uploads.value.append(data) })
        )
        await pickAndCropImage(into: viewModel)

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let actual = SaveOutcome(
            savingAvailability: nil,
            availability: Availability(viewModel.state),
            account: accountStore.account,
            uploads: uploads.value
        )
        #expect(actual == SaveOutcome(
            savingAvailability: nil,
            availability: .init(
                state: .init(userName: .init(value: "たいち"), savedUserName: "たいち", isFinished: true),
                canSave: false,
                canPickImage: true,
                canClose: true
            ),
            account: makeAccount(profileImageStoragePath: newPath),
            uploads: [croppedJPEG]
        ))
    }

    @Test("ユーザー名を保存できなかったら、画像は上げずに失敗を出し、入力とプレビューを残してシートを閉じない")
    func saveUserNameFailed() async {
        // Arrange

        let uploadCount = TestBox(value: 0)
        let accountStore = makeAccountStore(
            accountInfoClient: .init(updateUserName: { _, _ in throw DomainError.noNetwork })
        )
        let viewModel = makeViewModel(
            accountStore: accountStore,
            imageClient: .init(upload: { _, _ in uploadCount.value += 1 })
        )
        viewModel.send(.userNameChanged("はなこ"))
        await pickAndCropImage(into: viewModel)

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let actual = SaveOutcome(
            savingAvailability: nil,
            availability: Availability(viewModel.state),
            account: accountStore.account,
            uploads: Array(repeating: croppedJPEG, count: uploadCount.value)
        )
        #expect(actual == SaveOutcome(
            savingAvailability: nil,
            availability: .init(
                state: .init(
                    userName: .init(value: "はなこ"),
                    savedUserName: "たいち",
                    pendingImage: .init(data: croppedJPEG),
                    error: .userNameSaveFailed
                ),
                canSave: true,
                canPickImage: true,
                canClose: true
            ),
            account: makeAccount(),
            uploads: []
        ))
    }

    @Test("画像を保存できなかったら、保存できたユーザー名は反映し、失敗を出してプレビューを残し、画像だけ保存し直せる")
    func saveImageFailed() async {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(
            accountStore: accountStore,
            imageClient: .init(upload: { _, _ in throw DomainError.noNetwork })
        )
        viewModel.send(.userNameChanged("はなこ"))
        await pickAndCropImage(into: viewModel)

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let actual = SaveOutcome(
            savingAvailability: nil,
            availability: Availability(viewModel.state),
            account: accountStore.account,
            uploads: []
        )
        #expect(actual == SaveOutcome(
            savingAvailability: nil,
            availability: .init(
                state: .init(
                    userName: .init(value: "はなこ"),
                    savedUserName: "はなこ",
                    pendingImage: .init(data: croppedJPEG),
                    error: .imageSaveFailed
                ),
                canSave: true,
                canPickImage: true,
                canClose: true
            ),
            account: makeAccount(userName: "はなこ"),
            uploads: []
        ))
    }

    @Test("保存している間に入力したユーザー名・選んだ写真・押した保存・閉じる操作は受け付けない")
    func ignoreWhileSaving() async {
        // Arrange

        let writeCount = TestBox(value: 0)
        let pickCount = TestBox(value: 0)
        let viewModel = makeViewModel(accountStore: makeAccountStore(
            accountInfoClient: .init(updateUserName: { _, _ in writeCount.value += 1 })
        ))
        viewModel.send(.userNameChanged("はなこ"))
        viewModel.send(.saveTapped)

        // Act

        viewModel.send(.userNameChanged("じろう"))
        viewModel.send(.imagePicked(.init { [source] in
            pickCount.value += 1
            return source
        }))
        viewModel.send(.saveTapped)
        viewModel.send(.closeTapped)
        await tasks.waitUntilIdle()

        // Assert

        let actual: [Int] = [writeCount.value, pickCount.value]
        #expect(actual == [1, 0])
        #expect(viewModel.state == .init(userName: .init(value: "はなこ"), savedUserName: "はなこ", isFinished: true))
    }

}

extension ProfileSettingViewModelTest {

    /// 状態と、そこから決まる押せる操作
    struct Availability: Equatable {

        let state: ProfileSettingViewModel.State
        let canSave: Bool
        let canPickImage: Bool
        let canClose: Bool

        init(state: ProfileSettingViewModel.State, canSave: Bool, canPickImage: Bool, canClose: Bool) {
            self.state = state
            self.canSave = canSave
            self.canPickImage = canPickImage
            self.canClose = canClose
        }

        init(_ state: ProfileSettingViewModel.State) {
            self.init(
                state: state,
                canSave: state.canSave,
                canPickImage: state.canPickImage,
                canClose: state.canClose
            )
        }

    }

    struct CropOutcome: Equatable {

        let croppedRanges: [ProfileImageCrop]
        let uploadCount: Int
        let account: Account?
        let availability: Availability

    }

    struct SaveOutcome: Equatable {

        let savingAvailability: Availability?
        let availability: Availability
        let account: Account?
        let uploads: [Data]

    }

    func makeAccount(userName: String = "たいち", profileImageStoragePath: String? = nil) -> Account {
        .init(
            id: "own",
            userName: userName,
            cohabitantId: nil,
            profileImageStoragePath: profileImageStoragePath ?? previousPath
        )
    }

    func makeAccountStore(accountInfoClient: AccountInfoClient = .init()) -> AccountStore {
        AccountStore(accountInfoClient: accountInfoClient, account: makeAccount())
    }

    func makeViewModel(
        accountStore: AccountStore? = nil,
        imageClient: HouseworkImageClient = .init(),
        cropImage: ProfileImageCropper? = nil
    ) -> ProfileSettingViewModel {
        ProfileSettingViewModel(
            accountStore: accountStore ?? makeAccountStore(),
            useCase: .init(
                accountInfoClient: .init(),
                imageClient: imageClient,
                imageIdGenerator: { "new" }
            ),
            cropImage: cropImage ?? { [croppedJPEG] _, _ in croppedJPEG },
            tasks: tasks
        )
    }

    /// 写真を選び、範囲を決める画面を出す
    func pickImage(into viewModel: ProfileSettingViewModel) async {
        viewModel.send(.imagePicked(.init { [source] in source }))
        await tasks.waitUntilIdle()
    }

    /// 写真を選び、そのままの範囲で切り抜いてプレビューに出す
    func pickAndCropImage(into viewModel: ProfileSettingViewModel) async {
        await pickImage(into: viewModel)
        viewModel.send(.cropConfirmed)
        await tasks.waitUntilIdle()
    }

}
