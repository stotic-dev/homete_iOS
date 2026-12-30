//
//  HouseworkDetailViewModel+ChildSheets.swift
//  LocalPackage
//

import Foundation
import HometeDomain

// MARK: - 子のシート

/// 子のViewModelを持つシートの出し入れ。詳細の`state`は変えず、子のViewModelだけを作って手放す
extension HouseworkDetailViewModel {

    func presentCompletion() {
        guard completion == nil else { return }
        completion = HouseworkCompleteViewModel(
            item: state.item,
            step: .detail,
            members: context.members,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                // 閉じた後に完了が失敗したら、家事詳細でエラーを出す。シートはもう閉じている
                if case let .failed(error) = outcome {
                    self?.update(.completionFailed(error))
                    return
                }
                self?.closeCompletion()
            }
        )
    }

    func closeCompletion() {
        completion?.close()
        completion = nil
    }

    func presentThanks() {
        guard thanks == nil else { return }
        thanks = HouseworkThanksViewModel(
            item: state.item,
            sentThanks: state.item.sentThanks(ownUserId: context.account.id),
            step: .thanks,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                self?.thanksFinished(outcome)
            }
        )
    }

    func closeThanks() {
        thanks?.close()
        thanks = nil
    }

    func presentAddHelper() {
        guard addHelper == nil else { return }
        addHelper = HouseworkAddHelperViewModel(
            item: state.item,
            step: .detail,
            members: context.members,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] _ in
                self?.closeAddHelper()
            }
        )
    }

    func closeAddHelper() {
        addHelper?.close()
        addHelper = nil
    }

    func presentRequest() {
        guard request == nil else { return }
        request = HouseworkRequestViewModel(
            items: [state.item],
            step: .detail,
            members: context.members,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] _ in
                self?.closeRequest()
            }
        )
    }

    func closeRequest() {
        request?.close()
        request = nil
    }

    func presentMemoEdit() {
        guard memoEdit == nil, state.item.originalItem.canEditMemo else { return }
        memoEdit = HouseworkMemoEditViewModel(
            memo: state.item.originalItem.memo,
            isPremium: context.isPremium,
            makeItemId: makeMemoItemId,
            onFinish: { [weak self] outcome in
                self?.memoEditFinished(outcome)
            }
        )
    }

    func closeMemoEdit() {
        memoEdit?.close()
        memoEdit = nil
    }

}
