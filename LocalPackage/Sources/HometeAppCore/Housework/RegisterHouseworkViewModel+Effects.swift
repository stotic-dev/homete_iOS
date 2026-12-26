//
//  RegisterHouseworkViewModel+Effects.swift
//  LocalPackage
//

import Foundation
import HometeDomain

public extension RegisterHouseworkViewModel {

    /// 登録に使うStore・Client
    struct Dependencies {

        public let houseworkListStore: HouseworkListStore
        /// 同居人グループに未所属などで用意されていない場合は`nil`。くり返す家事を登録できない
        public let houseworkTemplateListStore: HouseworkTemplateListStore?
        /// 同居人グループに未所属などで用意されていない場合は`nil`。いつもの家事に保存しない
        public let frequentHouseworkStore: FrequentHouseworkStore?
        public let houseworkEntryHistoryClient: HouseworkEntryHistoryClient
        /// 選んだ画像を読み込み、上げられる大きさに縮小・圧縮する。画像IDはViewModelが振り直す
        public let loadImages: @Sendable (_ originals: [@Sendable () async -> Data?]) async throws
            -> [HouseworkImageUpload]

        /// - Parameter loadImages: iOS・CLIでは`HouseworkImageUpload.loadForUpload(_:)`を渡す。
        ///   テストでは、縮小した後のデータを決まった値にするために差し替える
        public init(
            houseworkListStore: HouseworkListStore,
            houseworkTemplateListStore: HouseworkTemplateListStore?,
            frequentHouseworkStore: FrequentHouseworkStore?,
            houseworkEntryHistoryClient: HouseworkEntryHistoryClient,
            loadImages: @escaping @Sendable (_ originals: [@Sendable () async -> Data?]) async throws
                -> [HouseworkImageUpload]
        ) {
            self.houseworkListStore = houseworkListStore
            self.houseworkTemplateListStore = houseworkTemplateListStore
            self.frequentHouseworkStore = frequentHouseworkStore
            self.houseworkEntryHistoryClient = houseworkEntryHistoryClient
            self.loadImages = loadImages
        }

    }

}

// MARK: - 状態から求める値

public extension RegisterHouseworkViewModel {

    /// 登録予定リスト（選択中のいつもの家事 → 続けて入力 → 入力中の順）
    var pendingEntries: [PendingEntry] {
        state.draft.pendingEntries(context: context.frequentHouseworkContext)
    }

    /// 登録できるか。繰り返しの入力が途中のときは、入力中の家事を含めて登録できない
    var canRegister: Bool {
        !pendingEntries.isEmpty && state.draft.input.recurrenceInput.isValid
    }

    /// 入力中の家事を「いつもの家事に保存する」にできるか
    var saveAsFrequentState: RegisterHouseworkDraft.SaveAsFrequentState {
        state.draft.saveAsFrequentState(context: context.frequentHouseworkContext, limitPolicy: limitPolicy)
    }

    /// 「いつもの家事」タブで選べない家事（無料プランで上限を超えた分）
    var unusableFrequentItemIds: Set<String> {
        limitPolicy.unusableItemIds(in: context.frequentHouseworkContext)
    }

    /// 画像の追加ボタンの状態
    /// - Note: くり返す家事はテンプレートに登録するため、画像を添えられない。選んだ画像は入力に残したまま隠し、
    ///         くり返しをやめたらまた出す（登録予定リストには載せない）
    var imageAddState: HouseworkImageAddState {
        .make(
            canAdd: state.draft.input.canAttachImages,
            policy: imagePolicy,
            currentCount: state.draft.input.images.count
        )
    }

    /// あと添えられる画像の枚数
    var remainingImageCount: Int {
        imagePolicy.addableCount(currentCount: state.draft.input.images.count)
    }

    var limitPolicy: FrequentHouseworkLimitPolicy {
        .init(isPremium: context.isPremium)
    }

}

extension RegisterHouseworkViewModel {

    var memoLimitPolicy: HouseworkMemoLimitPolicy {
        .init(isPremium: context.isPremium)
    }

    var imagePolicy: HouseworkImagePolicy {
        .init(isPremium: context.isPremium)
    }

}

// MARK: - 副作用

/// Storeを呼ぶ処理。状態は変えず、結果を`Message`にして`update(_:)`へ戻す
extension RegisterHouseworkViewModel {

    /// 入力履歴を読む
    /// - Note: 履歴は入力を助けるための端末内の控えなので、読み書きに失敗しても家事の登録は止めない
    func startLoadingHistory() {
        tasks.run { [client = dependencies.houseworkEntryHistoryClient] in
            do {
                let history = try await client.fetch()
                self.update(.historyLoaded(history))
            } catch {
                print("Failed loading housework entry history: \(error)")
            }
        }
    }

    func startSavingHistory(_ history: HouseworkHistoryList) {
        tasks.run { [client = dependencies.houseworkEntryHistoryClient] in
            await Self.saveHistory(history, client: client)
        }
    }

    /// 選んだ画像を縮小・圧縮して、入力中の家事に添える（上げるのは登録するとき）
    func startLoadingImages(_ originals: [@Sendable () async -> Data?]) {
        // 縮小は呼び出し元のアクターの外で行うため、IDは先にここで作っておき、読み込めた画像に順に振る
        let imageIds = originals.map { _ in makeId() }
        tasks.run { [loadImages = dependencies.loadImages] in
            let result: Result<[HouseworkImageUpload], any Error>
            do {
                let uploads = try await loadImages(originals)
                result = .success(zip(imageIds, uploads).map { HouseworkImageUpload(id: $0, data: $1.data) })
            } catch {
                result = .failure(error)
            }
            self.update(.imagesLoaded(result))
        }
    }

    /// 登録予定リストをまとめて登録する
    /// - Note: 家事の登録に失敗した場合はシートを閉じずに知らせ、登録予定リストを残す。
    ///         いつもの家事への保存だけ失敗した場合は、家事は登録できているため知らせたうえで閉じる
    /// - Parameter historyToSave: 登録した家事を加えた入力履歴。「新しく入力」で登録した家事が無ければ`nil`
    func startRegister(_ entries: [PendingEntry], cohabitantId: String, historyToSave: HouseworkHistoryList?) {
        let newItems = entries
            .filter { $0.recurrence == nil }
            .map { NewHouseworkEntry(item: makeHouseworkItem($0), source: $0.registerSource, images: $0.images) }
        let templateItems = entries.compactMap { entry -> TemplateEntry? in
            guard let recurrence = entry.recurrence else { return nil }
            return .init(item: makeTemplateItem(entry), recurrence: recurrence, newTemplateId: makeId())
        }
        let frequentInputs = entries
            .filter(\.savesAsFrequent)
            .map { FrequentHouseworkInput(title: $0.title, point: $0.point, categoryId: $0.categoryId, memo: $0.memo) }

        let request = RegisterRequest(
            cohabitantId: cohabitantId,
            uploaderId: context.account.id,
            step: step,
            memoLimitPolicy: memoLimitPolicy,
            imagePolicy: imagePolicy,
            limitPolicy: limitPolicy
        )
        tasks.run { [dependencies] in
            if let historyToSave {
                await Self.saveHistory(historyToSave, client: dependencies.houseworkEntryHistoryClient)
            }
            let result = await Self.register(
                newItems: newItems,
                templateItems: templateItems,
                frequentInputs: frequentInputs,
                request: request,
                dependencies: dependencies
            )
            self.update(.registerFinished(result))
        }
    }

}

private extension RegisterHouseworkViewModel {

    /// 登録に使う、画面の外から決まる値
    struct RegisterRequest {

        let cohabitantId: String
        let uploaderId: String
        let step: HouseworkAnalyticsStep
        let memoLimitPolicy: HouseworkMemoLimitPolicy
        let imagePolicy: HouseworkImagePolicy
        let limitPolicy: FrequentHouseworkLimitPolicy

    }

    /// テンプレートに追加する、くり返す家事
    struct TemplateEntry {

        let item: HouseworkTemplateItem
        let recurrence: HouseworkRecurrence
        /// くり返しに合うテンプレートが無いときに作るテンプレートのID
        let newTemplateId: String

    }

    /// 繰り返しなしはその日の家事として一括で、繰り返しありはテンプレートに追加し、そのあといつもの家事に保存する
    static func register(
        newItems: [NewHouseworkEntry],
        templateItems: [TemplateEntry],
        frequentInputs: [FrequentHouseworkInput],
        request: RegisterRequest,
        dependencies: Dependencies
    ) async -> RegisterResult {
        do {
            try await dependencies.houseworkListStore.register(
                newItems: newItems,
                cohabitantId: request.cohabitantId,
                step: request.step,
                memoLimitPolicy: request.memoLimitPolicy,
                imagePolicy: request.imagePolicy,
                uploaderId: request.uploaderId
            )
            if let houseworkTemplateListStore = dependencies.houseworkTemplateListStore {
                for entry in templateItems {
                    try await houseworkTemplateListStore.appendItemCreatingTemplateIfNeeded(
                        entry.item,
                        recurrence: entry.recurrence,
                        cohabitantId: request.cohabitantId,
                        memoLimitPolicy: request.memoLimitPolicy,
                        newTemplateId: entry.newTemplateId
                    )
                }
            }
        } catch {
            print("Failed registering new housework items: \(error)")
            return .failed(error)
        }

        guard !frequentInputs.isEmpty, let frequentHouseworkStore = dependencies.frequentHouseworkStore else {
            return .registered
        }
        do {
            try await frequentHouseworkStore.add(
                frequentInputs,
                limitPolicy: request.limitPolicy,
                memoLimitPolicy: request.memoLimitPolicy,
                step: .register,
                cohabitantId: request.cohabitantId
            )
            return .registered
        } catch {
            print("Failed saving frequent housework: \(error)")
            return .frequentSaveFailed
        }
    }

    static func saveHistory(_ history: HouseworkHistoryList, client: HouseworkEntryHistoryClient) async {
        do {
            try await client.save(history)
        } catch {
            print("Failed saving housework entry history: \(error)")
        }
    }

    func makeHouseworkItem(_ entry: PendingEntry) -> HouseworkItem {
        .init(
            id: makeId(),
            title: entry.title,
            point: entry.point,
            metaData: houseworkMetaData,
            memo: entry.memo
        )
    }

    func makeTemplateItem(_ entry: PendingEntry) -> HouseworkTemplateItem {
        .init(
            id: .init(id: makeId()),
            title: entry.title,
            point: entry.point,
            updatedAt: now(),
            memo: entry.memo
        )
    }

}
