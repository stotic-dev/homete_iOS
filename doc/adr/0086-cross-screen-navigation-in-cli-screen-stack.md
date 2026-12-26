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

## 追記: 設定画面から開く画面（2026-12-27）

設定画面から開く画面（通知設定・問い合わせ・サブスクリプション管理・ライセンス・デバッグメニューへのpush、
家事テンプレート・いつもの家事・ペイウォールの全画面、Apple連携・プロフィール設定のシート）を載せるにあたり、次の2つを決めた。

### pushの並びは、設定画面のViewModelの`state.path`のまま持つ

* 設定画面は、`ScreenNavigationPath`を作る前から`SettingViewModel`の`state.path`にpushの並びを持ち、iOSの`NavigationStack`はそれにつないでいる。
  ViewModelは、通知から開く画面（問い合わせの詳細）と、退会の確認から開くサブスクリプション管理を、自分でpathに積む
* `ScreenNavigationPath`へ移すと、これらをViewModelの外へ出すことになり、ViewModelの振る舞いが変わる。移さずに、家事ボード（`detailPath`）と同じく、
  CLIの重ね方（`AgentSession.Root.pushing(onto:path:pop:destination:)`）に、pathを読む関数と戻る関数を渡す。決定事項の「pushの並びは`ScreenNavigationPath`で持つ」は、
  「pushの並びは`HometeAppCore`の値で持つ（`ScreenNavigationPath`か、画面のViewModelの`State`）」と読み替える
* 開く画面をViewModelが作らないことは変えない。CLIでは、シナリオがpathの値から、その画面を一番下に出すシナリオと同じ作り方で作る
* 問い合わせの一覧と詳細は、iOSではどちらも設定画面のpathに積むが、CLIでは1つの画面（`InquiryHosting`）として重ねる。
  問い合わせのシナリオが一覧から詳細を開く操作・戻る操作を持っているため。詳細を開く・閉じると設定画面のpathが変わる点はiOSと同じ

### 全画面・シートも`screenStack`の層にする

* 層の出し方（`ScreenLayer.Presentation`）に`sheet`と`fullScreen`を足し、設定画面から全画面・シートで出した画面も、pushと同じく上に重ねる。
  今までの`settingPushed`・`settingFullScreen`・`settingSheet`（戻る・閉じる操作だけ）をやめ、開いた先の画面の名前・状態・操作を出す。設定のシナリオの出力は変わる
* 全画面・シートは、出した画面が自分の閉じるボタンを持つので、戻る操作（`back`）は足さない。スワイプで閉じられるシート（Apple連携）には`dismiss`を足す。
  `dismiss`を並べるかも`back`と同じく画面自身に答えさせ（`AgentSession.Root.canGoBack`）、連携の途中・確認やエラーのアラートを出している間は並べない
* pushと全画面・シートの組み立ては、重ねた画面の層（`ScreenOverlay`）を下から並べる1つの処理（`AgentSession.Root.layering`）にまとめる。
  pushは戻る操作を、スワイプで閉じられるシートは`dismiss`を持つ層として渡す
* 招待の共有シートはOSのシートで、中身を持たない。層にせず、設定画面の操作（`completeShare`・`cancelShare`）のまま、`currentScreen`を`settingInvitationShare`にする
* 画面の中のシート（完了にするシートなど）を層にするかは、今までどおり決めない。設定画面から出す画面は、それぞれが一番下に出すシナリオを持つ別の画面なので、画面をまたぐものとして扱う

## 追記: ログイン後のタブの画面（2026-12-27）

起動してホームに入った後のタブの画面（iOSの`AppTabView`）を載せるにあたり、次のことを決めた。
設定画面の追記で足した`sheet`・`fullScreen`の層と同じ考え方に合わせている。

### タブは`screenStack`の層にしない

* タブは重ねる画面ではなく、並んでいる画面のどれを出すかなので、層にしない。選んでいるタブはスナップショットの`appTab`（`selectedTab`）に出す
* 選んでいるタブの画面が`screenStack`の一番下（`root`）になる。タブの中でpushした画面は、今までどおりその上に重ねる
* タブの中身（ダッシュボード・家事ボード）は、iOSの`TabView`と同じく初めて選んだときに作って持ち続ける。タブを切り替えても、pushした画面やシートはそのまま残る
* 選んでいるタブをもう一度押したとき、iOSはそのタブの画面を一番上まで戻す。CLIではまだ再現しないので、選んでいないタブだけを受け付ける（`selectAppTab`）
* タブの中身が全画面・シート・アラート・確認を出している間は、iOSではタブバーを押せないので、タブの操作（`selectAppTab`・`openJoin`）を並べない。
  覆っているかは、戻れるか（`canGoBack`）と同じく画面自身が答える（`AgentSession.Root.coversTabBar`）。pushした画面があれば一番上の画面が答え、答えない画面は覆っているとみなす
* タブを切り替えたときは、iOSの`TabView`が送る`onDisappear`・`onAppear`（と`.task`のやり直し）にあたる処理を、隠れるタブ・出るタブの中身へ伝える（`AgentSession.Root.tabVisibilityChanged`）。
  戻れるか・タブバーを覆っているかと同じく、重ねた画面があれば一番上の画面が受け取る。ダッシュボードは、自分の中で分析画面・完了にするシート・全画面を出していないときだけ励ましのカードへ伝え、
  家事ボードは一番上に出ているときに戻るとボードへ`.appeared`を送る。初めて選んだタブは、作るときに出たときと同じ処理を始める

### 招待リンクの参加画面は`fullScreen`の層にする

* 招待リンクの参加画面は、iOSでは`fullScreenCover`でタブの画面ごと覆う。タブの画面（とその中でpushした画面）の上に`fullScreen`の層として重ねる
* 参加の画面は自分の閉じるボタンを持つので、戻る操作（`back`）・スワイプで閉じる操作（`dismiss`）は足さない
* 招待リンクを開くのはアプリの外（ユニバーサルリンク）からなので、ボタンではなく外から届くできごととして`openJoin`で表す（参加の画面だけのシナリオの`openJoin`と同じ名前）

## 参考

* [doc/tech/agent-cli.md](../tech/agent-cli.md)
