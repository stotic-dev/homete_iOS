//
//  ScreenLifecycle.swift
//  AgentToolsPackage
//

/// 画面に出ている間だけ出入りを受け取るViewModel（iOSの`onAppear`・`onDisappear`・`.task`を持つ画面）（doc/adr/0086）
///
/// 画面ごとの操作（タブの切り替え・push・全画面など）では送らない。`AppIntrospector`が操作の前後で見えているものを比べ、
/// 見えなくなったものに`disappeared`、見えるようになったものに`appeared`を1か所で送る
@MainActor
struct ScreenLifecycle {

    /// 同じViewModelかを見分ける
    let id: ObjectIdentifier
    let appeared: @MainActor () -> Void
    let disappeared: @MainActor () -> Void

    init(
        _ viewModel: AnyObject,
        appeared: @escaping @MainActor () -> Void,
        disappeared: @escaping @MainActor () -> Void = {}
    ) {
        id = ObjectIdentifier(viewModel)
        self.appeared = appeared
        self.disappeared = disappeared
    }

}

/// 前に見えていたものと比べて、出入りを送る
@MainActor
final class ScreenLifecycleTracker {

    private var visible: [ObjectIdentifier: ScreenLifecycle] = [:]

    /// - Returns: 何か送ったか（送った先が非同期の処理を始めたら、もう一度待つため）
    @discardableResult
    func update(_ current: [ScreenLifecycle]) -> Bool {
        let next = Dictionary(current.map { ($0.id, $0) }) { first, _ in first }
        let gone = visible.filter { next[$0.key] == nil }
        let came = current.filter { visible[$0.id] == nil }
        visible = next
        gone.values.forEach { $0.disappeared() }
        came.forEach { $0.appeared() }
        return !gone.isEmpty || !came.isEmpty
    }

}
