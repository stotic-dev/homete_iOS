//
//  HouseworkBoardView.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/09/06.
//

import HometeModel
import HometeUI
import SwiftUI

/// 家事ボードのUI
///
/// 渡された値を描画してタップを伝えるだけで、Storeの操作・シートの表示・画面遷移は
/// `HouseworkBoardScreen`が行う。チュートリアルでも同じViewにサンプルの家事を渡して表示するため、
/// ここに`Environment`の依存やプレゼンテーションロジックを持ち込まない。
/// `NavigationStack`の中に置く前提で、ナビゲーションバーのボタンもここで並べる。
public struct HouseworkBoardView<RowMenu: View, ProfileIconContent: View>: View {

    @Binding var dateList: HouseworkDateList
    @Binding var selectedHouseworkState: HouseworkState
    @Binding var isSelecting: Bool
    /// 複数選択モードで選択中の家事のID
    @Binding var selectedHouseworkIDs: Set<String>

    let houseworkBoardList: HouseworkBoardList
    let members: CohabitantMemberList
    /// プロフィール画像の保存先から表示する画像。読み込みはロジックを持つ側（`HouseworkFeature`）が行う
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    let ownUserId: String
    /// 家事の購読に失敗している場合のエラー内容
    let loadFailure: DomainError?
    /// 昨日以前で、まだ終わっていない家事がある日付。日付の行に印を付ける
    var pastIncompleteDates: Set<Date> = []
    /// 選んだ家事を同居人にお願いできるか（一括操作に「お願いする…」を並べるか）。判断はViewModelが行う
    var canRequest = false
    let onTapRetry: () -> Void
    let onTapAdd: () -> Void
    let onTapItem: (HouseworkBoardItem) -> Void
    let onTapComplete: (HouseworkBoardItem) -> Void
    let onTapThanks: (HouseworkBoardItem) -> Void
    let onTapYearMonth: () -> Void
    let onTapStorageLimit: () -> Void
    let onTapHouseworkTemplate: () -> Void
    let onTapBulkAction: (HouseworkQuickAction) -> Void
    /// 家事のセルを長押ししたときと、その他ボタンのメニューの中身
    @ViewBuilder let rowMenu: (HouseworkBoardItem) -> RowMenu

    public init(
        dateList: Binding<HouseworkDateList>,
        selectedHouseworkState: Binding<HouseworkState>,
        isSelecting: Binding<Bool>,
        selectedHouseworkIDs: Binding<Set<String>>,
        houseworkBoardList: HouseworkBoardList,
        members: CohabitantMemberList,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        ownUserId: String,
        loadFailure: DomainError?,
        pastIncompleteDates: Set<Date> = [],
        canRequest: Bool = false,
        onTapRetry: @escaping () -> Void,
        onTapAdd: @escaping () -> Void,
        onTapItem: @escaping (HouseworkBoardItem) -> Void,
        onTapComplete: @escaping (HouseworkBoardItem) -> Void,
        onTapThanks: @escaping (HouseworkBoardItem) -> Void,
        onTapYearMonth: @escaping () -> Void,
        onTapStorageLimit: @escaping () -> Void,
        onTapHouseworkTemplate: @escaping () -> Void,
        onTapBulkAction: @escaping (HouseworkQuickAction) -> Void,
        @ViewBuilder rowMenu: @escaping (HouseworkBoardItem) -> RowMenu
    ) {
        _dateList = dateList
        _selectedHouseworkState = selectedHouseworkState
        _isSelecting = isSelecting
        _selectedHouseworkIDs = selectedHouseworkIDs
        self.houseworkBoardList = houseworkBoardList
        self.members = members
        self.profileIcon = profileIcon
        self.ownUserId = ownUserId
        self.loadFailure = loadFailure
        self.pastIncompleteDates = pastIncompleteDates
        self.canRequest = canRequest
        self.onTapRetry = onTapRetry
        self.onTapAdd = onTapAdd
        self.onTapItem = onTapItem
        self.onTapComplete = onTapComplete
        self.onTapThanks = onTapThanks
        self.onTapYearMonth = onTapYearMonth
        self.onTapStorageLimit = onTapStorageLimit
        self.onTapHouseworkTemplate = onTapHouseworkTemplate
        self.onTapBulkAction = onTapBulkAction
        self.rowMenu = rowMenu
    }

    public var body: some View {
        // 一覧をタブバーの裏まで伸ばすと、一覧側からは下端のセーフエリアが見えなくなる。
        // 伸ばす前のここで測っておき、一覧の終端の余白として足し直す
        GeometryReader { proxy in
            boardBody(bottomSafeAreaInset: proxy.safeAreaInsets.bottom)
        }
        .background(.backgroundScreen)
        .softTopScrollEdgeEffect()
        .leadingToolbarItem {
            if isSelecting {
                cancelSelectingButton()
            }
        }
        .trailingToolbarItem {
            if !isSelecting {
                defaultToolbarContent()
            } else if !selection.availableActions.isEmpty {
                // 中身が空でもツールバーの項目を置くと背景だけが残るため、押せるボタンがないあいだは何も置かない
                bulkActionContent()
            }
        }
        .onChange(of: selectedHouseworkState) {
            withAnimation {
                isSelecting = false
            }
        }
        // 選択モードの出入りで選択を持ち越さない（タブの切り替えも選択モードの終了を経由する）
        .onChange(of: isSelecting) {
            selectedHouseworkIDs = []
        }
    }

}

// MARK: - UI定義

private extension HouseworkBoardView {

    /// 表示中のタブと選択状態から組み立てた、複数選択の判定
    var selection: HouseworkSelection {
        .init(
            items: houseworkBoardList.items(matching: selectedHouseworkState),
            selectedIDs: selectedHouseworkIDs,
            ownUserId: ownUserId,
            canRequest: canRequest
        )
    }

    func boardBody(bottomSafeAreaInset: CGFloat) -> some View {
        ZStack {
            if let loadFailure {
                LoadErrorView(error: loadFailure, onTapRetry: onTapRetry)
            } else {
                boardContent(bottomSafeAreaInset: bottomSafeAreaInset)
            }
        }
        // 一覧の下に追加ボタンの分の余白を作り、終端までスクロールしても最後の家事行と重ならないようにする。
        // `overlay`で浮かせると一覧の上に乗るだけで余白ができず、行の右側（ポイント）が隠れてしまう
        .safeAreaInset(edge: .bottom, alignment: .trailing) {
            if loadFailure == nil {
                AddHouseworkButton(action: onTapAdd)
                    .tutorialSpotlightTarget(.houseworkAddButton)
                    .padding(.trailing, .space24)
                    .padding(.bottom, .space24)
            }
        }
    }

    func boardContent(bottomSafeAreaInset: CGFloat) -> some View {
        VStack(spacing: .space16) {
            HouseworkDateHeaderContent(
                dateList: $dateList,
                pastIncompleteDates: pastIncompleteDates,
                onTapYearMonth: onTapYearMonth,
                onTapStorageLimit: onTapStorageLimit
            )
            VStack(spacing: .space16) {
                HouseworkBoardSegmentedControl(selectedHouseworkState: $selectedHouseworkState)
                TabView(selection: $selectedHouseworkState) {
                    ForEach(HouseworkState.pageableCases) { state in
                        HouseworkBoardListContent(
                            state: state,
                            list: houseworkBoardList,
                            memberList: members,
                            profileIcon: profileIcon,
                            ownUserId: ownUserId,
                            bottomContentInset: bottomSafeAreaInset,
                            selectedHouseworkState: $selectedHouseworkState,
                            isSelecting: $isSelecting,
                            // 選択に合わせて一括操作のボタンや選べない行の表示が切り替わるので、急に変わらないようにする
                            selectedIDs: $selectedHouseworkIDs.animation(),
                            onCreateTapped: onTapAdd,
                            onTapItem: onTapItem,
                            onTapComplete: onTapComplete,
                            onTapThanks: onTapThanks,
                            rowMenu: rowMenu
                        )
                        .tag(state)
                    }
                }
                #if os(iOS)
                .tabViewStyle(.page(indexDisplayMode: .never))
                #endif
                // 一覧をタブバーの裏まで伸ばし、スクロールした中身がタブバー越しに透けて見えるようにする
                .ignoresSafeArea(edges: .bottom)
            }
            .padding(.horizontal, .space16)
        }
    }

    /// 選択モードでないときのナビゲーションバー右側（選択モードへの入口とテンプレート）
    func defaultToolbarContent() -> some View {
        HStack(spacing: .space16) {
            Button(.localized("選択")) {
                withAnimation {
                    isSelecting = true
                }
            }
            .tutorialSpotlightTarget(.houseworkSelectButton)
            NavigationBarButton(label: .houseworkTemplate, action: onTapHouseworkTemplate)
                .tutorialSpotlightTarget(.houseworkTemplateButton)
        }
    }

    /// 選択モードを抜けるボタン。左上に置いて、選択モードに入っていること自体を分かりやすくする
    func cancelSelectingButton() -> some View {
        NavigationBarButton(label: .close) {
            withAnimation {
                isSelecting = false
            }
        }
        .accessibilityLabel(.localized("選択をやめる"))
    }

    func bulkActionContent() -> some View {
        HouseworkBulkActionToolbarContent(
            actions: selection.availableActions,
            onTap: onTapBulkAction
        )
    }

}

#if DEBUG
#Preview {
    let list = HouseworkBoardList(items: [
        .makeForPreview(
            title: "洗濯",
            point: 20
        ),
    ])
    NavigationStack {
        HouseworkBoardView(
            dateList: .constant(.init(
                anchorDate: .distantPast,
                selectedDate: .distantPast,
                calendar: .japanese
            )),
            selectedHouseworkState: .constant(.incomplete),
            isSelecting: .constant(false),
            selectedHouseworkIDs: .constant([]),
            houseworkBoardList: list,
            members: .init(value: [], ownId: "ownUserId"),
            profileIcon: ProfileIcon.preview,
            ownUserId: "ownUserId",
            loadFailure: nil,
            onTapRetry: {},
            onTapAdd: {},
            onTapItem: { _ in },
            onTapComplete: { _ in },
            onTapThanks: { _ in },
            onTapYearMonth: {},
            onTapStorageLimit: {},
            onTapHouseworkTemplate: {},
            onTapBulkAction: { _ in },
            rowMenu: { _ in EmptyView() }
        )
    }
    .apply(theme: .init())
    .setupEnvironmentForPreview()
    .environment(\.now, .distantPast)
}

#Preview("HouseworkBoardView_選択モード") {
    let list = HouseworkBoardList(items: [
        .makeForPreview(
            id: "1",
            title: "洗濯",
            point: 20
        ),
        .makeForPreview(
            id: "2",
            title: "掃除",
            point: 100
        ),
    ])
    NavigationStack {
        HouseworkBoardView(
            dateList: .constant(.init(
                anchorDate: .distantPast,
                selectedDate: .distantPast,
                calendar: .japanese
            )),
            selectedHouseworkState: .constant(.incomplete),
            isSelecting: .constant(true),
            selectedHouseworkIDs: .constant(["1"]),
            houseworkBoardList: list,
            members: .init(value: [], ownId: "ownUserId"),
            profileIcon: ProfileIcon.preview,
            ownUserId: "ownUserId",
            loadFailure: nil,
            onTapRetry: {},
            onTapAdd: {},
            onTapItem: { _ in },
            onTapComplete: { _ in },
            onTapThanks: { _ in },
            onTapYearMonth: {},
            onTapStorageLimit: {},
            onTapHouseworkTemplate: {},
            onTapBulkAction: { _ in },
            rowMenu: { _ in EmptyView() }
        )
    }
    .apply(theme: .init())
    .setupEnvironmentForPreview()
    .environment(\.now, .distantPast)
}

#Preview("HouseworkBoardView_選択モード_お願いできる") {
    let list = HouseworkBoardList(items: [
        .makeForPreview(
            id: "1",
            title: "洗濯",
            point: 20
        ),
        .makeForPreview(
            id: "2",
            title: "掃除",
            point: 100
        ),
    ])
    NavigationStack {
        HouseworkBoardView(
            dateList: .constant(.init(
                anchorDate: .distantPast,
                selectedDate: .distantPast,
                calendar: .japanese
            )),
            selectedHouseworkState: .constant(.incomplete),
            isSelecting: .constant(true),
            selectedHouseworkIDs: .constant(["1", "2"]),
            houseworkBoardList: list,
            members: .init(value: [], ownId: "ownUserId"),
            profileIcon: ProfileIcon.preview,
            ownUserId: "ownUserId",
            loadFailure: nil,
            canRequest: true,
            onTapRetry: {},
            onTapAdd: {},
            onTapItem: { _ in },
            onTapComplete: { _ in },
            onTapThanks: { _ in },
            onTapYearMonth: {},
            onTapStorageLimit: {},
            onTapHouseworkTemplate: {},
            onTapBulkAction: { _ in },
            rowMenu: { _ in EmptyView() }
        )
    }
    .apply(theme: .init())
    .setupEnvironmentForPreview()
    .environment(\.now, .distantPast)
}

#Preview("HouseworkBoardView_完了") {
    let list = HouseworkBoardList(items: [
        .makeForPreview(
            id: "1",
            title: "洗濯",
            point: 20,
            state: .completed,
            executorId: "otherUserId"
        ),
        .makeForPreview(
            id: "2",
            title: "掃除",
            point: 100,
            state: .completed,
            executorId: "ownUserId"
        ),
    ])
    NavigationStack {
        HouseworkBoardView(
            dateList: .constant(.init(
                anchorDate: .distantPast,
                selectedDate: .distantPast,
                calendar: .japanese
            )),
            selectedHouseworkState: .constant(.completed),
            isSelecting: .constant(false),
            selectedHouseworkIDs: .constant([]),
            houseworkBoardList: list,
            members: .init(
                value: [
                    .init(id: "ownUserId", userName: "たろう"),
                    .init(id: "otherUserId", userName: "はなこ"),
                ],
                ownId: "ownUserId"
            ),
            profileIcon: ProfileIcon.preview,
            ownUserId: "ownUserId",
            loadFailure: nil,
            onTapRetry: {},
            onTapAdd: {},
            onTapItem: { _ in },
            onTapComplete: { _ in },
            onTapThanks: { _ in },
            onTapYearMonth: {},
            onTapStorageLimit: {},
            onTapHouseworkTemplate: {},
            onTapBulkAction: { _ in },
            rowMenu: { _ in EmptyView() }
        )
    }
    .apply(theme: .init())
    .setupEnvironmentForPreview()
    .environment(\.now, .distantPast)
}

#Preview("HouseworkBoardView_読み込みエラー") {
    NavigationStack {
        HouseworkBoardView(
            dateList: .constant(.init(
                anchorDate: .distantPast,
                selectedDate: .distantPast,
                calendar: .japanese
            )),
            selectedHouseworkState: .constant(.incomplete),
            isSelecting: .constant(false),
            selectedHouseworkIDs: .constant([]),
            houseworkBoardList: .init(items: []),
            members: .init(value: [], ownId: "ownUserId"),
            profileIcon: ProfileIcon.preview,
            ownUserId: "ownUserId",
            loadFailure: .noNetwork,
            onTapRetry: {},
            onTapAdd: {},
            onTapItem: { _ in },
            onTapComplete: { _ in },
            onTapThanks: { _ in },
            onTapYearMonth: {},
            onTapStorageLimit: {},
            onTapHouseworkTemplate: {},
            onTapBulkAction: { _ in },
            rowMenu: { _ in EmptyView() }
        )
    }
    .apply(theme: .init())
    .setupEnvironmentForPreview()
    .environment(\.now, .distantPast)
}

#Preview("HouseworkBoardView_家事が多い") {
    let list = HouseworkBoardList(items: (1 ... 10).map { index in
        HouseworkBoardItem.makeForPreview(
            id: "\(index)",
            title: "家事\(index)",
            point: index * 10
        )
    })
    NavigationStack {
        HouseworkBoardView(
            dateList: .constant(.init(
                anchorDate: .distantPast,
                selectedDate: .distantPast,
                calendar: .japanese
            )),
            selectedHouseworkState: .constant(.incomplete),
            isSelecting: .constant(false),
            selectedHouseworkIDs: .constant([]),
            houseworkBoardList: list,
            members: .init(value: [], ownId: "ownUserId"),
            profileIcon: ProfileIcon.preview,
            ownUserId: "ownUserId",
            loadFailure: nil,
            onTapRetry: {},
            onTapAdd: {},
            onTapItem: { _ in },
            onTapComplete: { _ in },
            onTapThanks: { _ in },
            onTapYearMonth: {},
            onTapStorageLimit: {},
            onTapHouseworkTemplate: {},
            onTapBulkAction: { _ in },
            rowMenu: { _ in EmptyView() }
        )
    }
    .apply(theme: .init())
    .setupEnvironmentForPreview()
    .environment(\.now, .distantPast)
}
#endif
