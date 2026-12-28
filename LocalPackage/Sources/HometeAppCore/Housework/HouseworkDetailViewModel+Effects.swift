//
//  HouseworkDetailViewModel+Effects.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

// MARK: - 副作用

/// Storeを呼ぶ処理。状態は変えず、結果を`Message`にして`update(_:)`へ戻す
extension HouseworkDetailViewModel {

    /// シートを挟まないアクション（やり直し・未完了に戻す・お願いの取り下げ・「やらない」）
    func startCommand(_ action: HouseworkDetailAction, target: HouseworkBoardItem, cohabitantId: String) {
        let account = context.account
        let operatorId = account.id
        run { [houseworkListStore] in
            switch action {
            case .redo:
                try await houseworkListStore.redo(
                    target: target.originalItem,
                    reporter: account,
                    cohabitantId: cohabitantId,
                    step: .detail
                )

            case .returnToIncomplete:
                try await houseworkListStore.returnToIncomplete(
                    target: target.originalItem,
                    cohabitantId: cohabitantId,
                    step: .detail
                )

            case .withdrawRequest:
                try await houseworkListStore.withdrawRequest(
                    targets: [target.originalItem],
                    operatorId: operatorId,
                    cohabitantId: cohabitantId,
                    step: .detail
                )

            case .remove:
                try await houseworkListStore.remove(
                    target: target.originalItem,
                    cohabitantId: cohabitantId,
                    isRegistered: target.isRegistered,
                    step: .detail
                )

            case .complete, .sendThanks, .addThanksMessage, .editThanksMessage, .addHelper, .request,
                 .reassignRequest, .postpone:
                // シートで入力を受け取ってから実行するアクション
                break
            }
        } finished: {
            .commandFinished(action, $0)
        }
    }

    func startMemoSave(
        _ memo: HouseworkMemo,
        target: HouseworkBoardItem,
        cohabitantId: String,
        limitPolicy: HouseworkMemoLimitPolicy
    ) {
        run { [houseworkListStore] in
            try await houseworkListStore.updateMemo(
                target: target.originalItem,
                memo: memo,
                cohabitantId: cohabitantId,
                isRegistered: target.isRegistered,
                step: .detail,
                limitPolicy: limitPolicy
            )
        } finished: {
            .memoSaveFinished($0)
        }
    }

    /// - Parameter target: チェックを切り替える前の家事。失敗したら戻すのに使う
    func startMemoCheckSave(
        _ checklistItemId: HouseworkMemoChecklistItem.ID,
        target: HouseworkBoardItem,
        cohabitantId: String,
        limitPolicy: HouseworkMemoLimitPolicy
    ) {
        run { [houseworkListStore] in
            try await houseworkListStore.toggleMemoChecklistItem(
                target: target.originalItem,
                itemId: checklistItemId,
                cohabitantId: cohabitantId,
                isRegistered: target.isRegistered,
                limitPolicy: limitPolicy
            )
        } finished: {
            .memoCheckSaveFinished(target: target, $0)
        }
    }

    func startPostponeIfNeeded(_ target: HouseworkBoardItem, to date: Date, cohabitantId: String) {
        let templateContext = context.templateContext
        run { [houseworkListStore] in
            try await houseworkListStore.postponeIfNeeded(
                target,
                to: date,
                templateContext: templateContext,
                cohabitantId: cohabitantId,
                step: .detail
            )
        } finished: {
            .postponeFinished($0)
        }
    }

    /// 確認のアラートで了承された家事を、別の日へまわす
    func startPostpone(_ confirmation: HouseworkPostponeConfirmation, cohabitantId: String) {
        let templateContext = context.templateContext
        run { [houseworkListStore] in
            try await houseworkListStore.postpone(
                confirmation,
                templateContext: templateContext,
                cohabitantId: cohabitantId,
                step: .detail
            )
        } finished: {
            .postponeFinished($0)
        }
    }

    /// 家事の一覧が変わるたびに、表示している家事を最新の記録に合わせる
    ///
    /// iOSの`onChange`に頼らず、CLI・行動テストでも同じように合わせるため、このViewModelが一覧を見る。
    func observeStoredItems() {
        withObservationTracking {
            _ = houseworkListStore.items
        } onChange: { [weak self] in
            // 見ている間このViewModelを持ち続けないよう、ここだけは弱参照にする
            guard let self else { return }
            // 変わる直前に呼ばれるので、変わった後の一覧を読めるよう次の順番で合わせる
            Task { @MainActor in
                guard !self.isClosed else { return }
                self.update(.storedItemsChanged)
                self.observeStoredItems()
            }
        }
    }

}

private extension HouseworkDetailViewModel {

    /// 非同期の処理を始め、結果を`Message`にして`update(_:)`へ戻す
    func run<Value>(
        _ operation: @escaping @MainActor () async throws -> Value,
        finished: @escaping @MainActor (Result<Value, any Error>) -> Message
    ) {
        tasks.run {
            let result: Result<Value, any Error>
            do {
                result = try await .success(operation())
            } catch {
                result = .failure(error)
            }
            self.update(finished(result))
        }
    }

}
