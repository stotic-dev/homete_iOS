//
//  FixtureMemoEditHost.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 家事メモの編集シートを開く元の画面の代役
///
/// iOSでテンプレート・いつもの家事の編集がするのと同じく、保存されたメモをそのまま自分のメモにする
/// （すべて消したメモも空のメモとして残す。ADR-0034）。
/// 追加するチェックリストの項目のIDは、`item-1`から順に振る。
@MainActor
public final class FixtureMemoEditHost: MemoEditHosting {

    public private(set) var memo: HouseworkMemo?
    public private(set) var memoEdit: HouseworkMemoEditViewModel?

    private let isPremium: Bool
    private var addedItemCount = 0

    public init(memo: HouseworkMemo?, isPremium: Bool) {
        self.memo = memo
        self.isPremium = isPremium
    }

    public func openMemoEdit() {
        memoEdit = HouseworkMemoEditViewModel(
            memo: memo,
            isPremium: isPremium,
            makeItemId: { [weak self] in
                self?.makeItemId() ?? "item"
            },
            onFinish: { [weak self] outcome in
                self?.finishedMemoEdit(outcome)
            }
        )
    }

    public func dismissMemoEdit() {
        memoEdit?.close()
        memoEdit = nil
    }

}

private extension FixtureMemoEditHost {

    func makeItemId() -> String {
        addedItemCount += 1
        return "item-\(addedItemCount)"
    }

    func finishedMemoEdit(_ outcome: HouseworkMemoEditViewModel.Outcome) {
        memoEdit = nil
        if case let .saved(memo) = outcome {
            self.memo = memo
        }
    }

}
