## タイトル: 画面をまたぐpushの並びをHometeAppCoreの値で持ち、CLIでは一番下の画面の上に重ねて`screenStack`で表す

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-27
* 関連: [ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、[ADR-0078](0078-housework-detail-view-model-and-host-fixture.md)、[ADR-0085](0085-introspection-root-as-per-screen-closures.md)、Issue #560

## 文脈、背景や問題点の説明

CLI・行動テストは、一番下の画面と、そのViewModelが持つシート（完了にするシート・分析画面など）までしか追えなかった。
ダッシュボードから今日の未完了の家事の一覧・ありがとうの一覧へのpush、家事ボードから家事詳細へのpush、設定から各画面へのpushなど、
画面（スコープ）をまたぐ遷移は、開いた先の画面を別のシナリオか代役（ADR-0078）から一番下に出して確かめていた。
pushの並びは`HometeUI`の`AppNavigationPath`と、Featureの中のRoute（`RegisteredContentRoute`など）で持っていて、CLIからは見えない。
画面をまたぐ遷移を、1つのセッションでどうたどり、`AppSnapshot`でどう表すか。

## 決定事項

* pushの並びは、`HometeAppCore`の`ScreenNavigationPath<Route>`（`@Observable`。`path`・`push`・`pop`）で持ち、Routeの値も`HometeAppCore`に置く（ダッシュボードは`DashboardRoute`）
  * iOSでは、今までどおり`NavigationStack`を持つView（ダッシュボードは`HomeView`）が`@State`で持ち、各コンポーネントがEnvironmentから積む。Featureの中のRouteは`HometeAppCore`のRouteの別名にする
  * 開く画面はViewModelが作らない。iOSは`navigationDestination`で画面を作り、CLIはシナリオが同じ値から、その画面を一番下に出すシナリオと同じ作り方で作る（`PushedScreen`）
* CLIでは、一番下の画面（`AgentSession.Root`）の上に、pushした画面を重ねる（`AgentSession.Root.pushing(onto:navigation:destination:didPopToBase:)`）
  * 積んでいる間は、一番上の画面の状態・操作を出し、`AppSnapshot.screenStack`に一番下から一番上までの画面（`ScreenLayer`。`screen`と`presentation`の`root`・`push`）を入れる
  * `screenStack`は、画面をまたいで2つ以上重ねているときだけ入れる。今までの画面の中のシート（完了にするシートなど）は、今までどおり`currentScreen`だけで表し、既存のシナリオの出力は変えない
  * 一番上の画面が今戻るボタンを押せるときだけ、戻る操作（`back`）を並べる。押せるかは画面自身が答える（`AgentSession.Root.canGoBack`）。アラート・確認を出している間も画面の名前は変わらないので、名前の比較では決めない。シート・アラート・確認を出している間と、iOSが戻るボタンを隠している間（ありがとうの一覧の複数選択モード）は押せない。自分で戻る操作を並べる画面は`canGoBack`を持たず、重ねる側は`back`を足さない。戻って一番下の画面が出たら、iOSの`onAppear`にあたる処理を送る（ダッシュボードは励ましのカードの`.appeared`）。積んだときは`onDisappear`にあたる処理を送る
* 画面をまたぐ遷移は、開く元の画面ごとに順に載せる。まずダッシュボードから、ありがとうの一覧（今日・過去）と今日の未完了の家事の一覧へのpush。家事詳細へのpush・家事ボード・設定・`AppTabView`のシートは、続くPRで同じ形に載せる
* 画面の中のシートも`screenStack`に`sheet`・`fullScreen`として並べるかは、開く元の画面を載せるときに、その画面のシナリオの出力を変えてよいかと合わせて決める（今は決めない）

## 考慮した選択肢

* **pushの並びを親のViewModelの`State`に持ち、開く画面の子のViewModelも親が作る**: ViewModelだけで遷移を確かめられるが、
  ダッシュボードのViewModelが家事詳細・ありがとうの一覧などの依存をすべて受け取ることになる。iOSで`NavigationStack`を持つのは`HomeView`で、
  ダッシュボードのViewModelはその中で作られるので、pathの持ち主とも合わない
* **開いた先の画面は今までどおり別のシナリオ・代役で確かめる（何もしない）**: 変更は無いが、「ダッシュボードから一覧を開いて戻る」のような遷移と、
  隠れている間の振る舞い（#650で直した、隠れている間に分析イベントを送らないことなど）を、1つのセッションで確かめられない
* **`currentScreen`を、全部の画面の並びを表す配列に変える**: 表し方はそろうが、既存のシナリオ・行動テストの期待値がすべて変わる
* **pushの並びを`HometeAppCore`の値で持ち、CLIでは重ねた画面を`screenStack`で表す（採用）**

## 決定結果

### 決定にあたり考慮したメリット

* iOSと同じpathの値から開く画面が決まるので、CLIで「どの画面から何を開けるか」をそのまま確かめられる
* 開く画面の作り方は、その画面を一番下に出すシナリオと同じものを使うので、画面ごとの操作・状態を作り直さずに済む（ADR-0085）
* 既存のシナリオの出力は、新しく足した操作（ダッシュボードの`openThanksPrompt`など）のほかは変わらない

### 決定にあたり考慮したデメリット

* 一番下の画面のViewModelは、pushしたことを知らない。積むときの処理（コンポーネントがpathへ積む・励ましのカードへ`.disappeared`を送る）は、iOSではViewに、CLIではIntrospectionにあり、両方をそろえておく必要がある
* 画面の中のシートと、画面をまたぐpushで表し方が違う（前者は`currentScreen`だけ、後者は`screenStack`も）。そろえるときに、既存の期待値を変える
* `HometeUI`の`AppNavigationPath`と`HometeAppCore`の`ScreenNavigationPath`が並ぶ。ほかの画面のpushを載せるときに、順に`ScreenNavigationPath`へ移す

## 追記: ログイン後のタブの画面（2026-12-27）

起動してホームに入った後のタブの画面（iOSの`AppTabView`）を載せるにあたり、次のことを決めた。
設定画面の追記（#666）で足す`sheet`・`fullScreen`の層と同じ考え方に合わせている。

### タブは`screenStack`の層にしない

* タブは重ねる画面ではなく、並んでいる画面のどれを出すかなので、層にしない。選んでいるタブはスナップショットの`appTab`（`selectedTab`）に出す
* 選んでいるタブの画面が`screenStack`の一番下（`root`）になる。タブの中でpushした画面は、今までどおりその上に重ねる
* タブの中身（ダッシュボード・家事ボード）は、iOSの`TabView`と同じく初めて選んだときに作って持ち続ける。タブを切り替えても、pushした画面やシートはそのまま残る
* 選んでいるタブをもう一度押したとき、iOSはそのタブの画面を一番上まで戻す。CLIではまだ再現しないので、選んでいないタブだけを受け付ける（`selectAppTab`）
* タブの中身が全画面・シート・アラート・確認を出している間は、iOSではタブバーを押せないので、タブの操作（`selectAppTab`・`openJoin`）を並べない。
  覆っているかは、戻れるか（`canGoBack`）と同じく画面自身が答える（`AgentSession.Root.coversTabBar`）。pushした画面があれば一番上の画面が答え、答えない画面は覆っているとみなす

### 招待リンクの参加画面は`fullScreen`の層にする

* 招待リンクの参加画面は、iOSでは`fullScreenCover`でタブの画面ごと覆う。タブの画面（とその中でpushした画面）の上に`fullScreen`の層として重ねる
* 参加の画面は自分の閉じるボタンを持つので、戻る操作（`back`）・スワイプで閉じる操作（`dismiss`）は足さない
* 招待リンクを開くのはアプリの外（ユニバーサルリンク）からなので、ボタンではなく外から届くできごととして`openJoin`で表す（参加の画面だけのシナリオの`openJoin`と同じ名前）

## 参考

* [doc/tech/agent-cli.md](../tech/agent-cli.md)
