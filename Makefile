.PHONY: help resolve-packages build-local-package build-ui-package build-infra-package build-cli test-behavior test-behavior-simulator test-emulator-clients emulator-start emulator-stop run-cli cli-monkey cli-monkey-replay test-packages test-packages-fast affected build-affected test-affected snapshot-affected clean-vrt-derived-data check-previews check-translations setup-project install-hooks format copy-xcode-cloud-secret xcode-cloud

.DEFAULT_GOAL := setup-project

help: ## ヘルプを表示
	@grep -E '^[a-zA-Z0-9_-]+:.*## .*' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

resolve-packages: ## SwiftPM依存を取得（Claude Codeのサンドボックスでは.git/configに書けないため、サンドボックス外で流す）
	scripts/resolve-swift-packages.sh

build-local-package: ## LocalPackageをiOSシミュレーター向けにビルド（自worktree内の多重実行はロックで直列化、他worktreeには影響しない）
	scripts/with-local-package-lock.sh $(CURDIR)/LocalPackage -- \
		swift build --package-path $(CURDIR)/LocalPackage --disable-sandbox --sdk $(shell xcrun --sdk iphonesimulator --show-sdk-path) --triple arm64-apple-ios26.2-simulator

build-ui-package: ## UIPackage（HometeUI・Feature・FeatureUIなどSwiftUIで描くモジュール）をiOSシミュレーター向けにビルド
	scripts/with-local-package-lock.sh $(CURDIR)/UIPackage -- \
		swift build --package-path $(CURDIR)/UIPackage --disable-sandbox --sdk $(shell xcrun --sdk iphonesimulator --show-sdk-path) --triple arm64-apple-ios26.2-simulator

build-infra-package: ## InfraPackage（HometePersistence・HometeFirebaseClients・HometeInfrastructure・AppRoot）をiOSシミュレーター向けにビルド。HometeDomainのプロトコルを変えたときの実装側の追従漏れはここで分かる
	scripts/with-local-package-lock.sh $(CURDIR)/InfraPackage -- \
		swift build --package-path $(CURDIR)/InfraPackage --disable-sandbox --sdk $(shell xcrun --sdk iphonesimulator --show-sdk-path) --triple arm64-apple-ios26.2-simulator

test-packages: ## LocalPackageのテストを実行（自worktree内の多重実行はロックで直列化、他worktreeには影響しない）
	scripts/with-local-package-lock.sh $(CURDIR)/LocalPackage -- \
		swift test --package-path $(CURDIR)/LocalPackage --disable-sandbox --enable-code-coverage

test-packages-fast: ## カバレッジなしでLocalPackageのテストを実行。FILTER=<テストターゲット/Suite名>で絞り込める（例: make test-packages-fast FILTER=HometeAppCoreTests）
	scripts/with-local-package-lock.sh $(CURDIR)/LocalPackage -- \
		swift test --package-path $(CURDIR)/LocalPackage --disable-sandbox $(if $(FILTER),--filter '$(FILTER)')

# 変更の起点。affected系のターゲットは、ここからの分岐点以降のコミットと未コミットの変更を見る
BASE ?= origin/main
SIM_SDK = --sdk $(shell xcrun --sdk iphonesimulator --show-sdk-path) --triple arm64-apple-ios26.2-simulator

affected: ## 変更に関係するモジュールと、必要なビルド・テスト・VRTを表示（BASE=<ref>、既定はorigin/main）
	@python3 scripts/affected-modules.py summary --base $(BASE)

build-affected: ## 変更に関係するLocalPackage・UIPackageのターゲットだけiOS向けにビルドし、必要ならInfraPackageもビルド（BASE=<ref>）
	@targets="$$(python3 scripts/affected-modules.py build-targets --base $(BASE))"; \
	if [ -z "$$targets" ]; then echo "iOS向けにビルドするLocalPackage・UIPackageのターゲットはありません。"; fi; \
	echo "$$targets" | while read -r package target; do \
		[ -z "$$target" ] && continue; \
		echo "=== $$package/$$target ==="; \
		scripts/with-local-package-lock.sh $(CURDIR)/$$package -- \
			swift build --package-path $(CURDIR)/$$package --disable-sandbox $(SIM_SDK) --target $$target || exit 1; \
	done || exit 1; \
	if [ "$$(python3 scripts/affected-modules.py infra --base $(BASE))" = yes ]; then \
		$(MAKE) build-infra-package; \
	else \
		echo "InfraPackageのビルドは不要です。"; \
	fi

test-affected: ## 変更に関係するテストターゲットだけ実行（BASE=<ref>）。COVERAGE=1でカバレッジ付き（CI用）
	@filter="$$(python3 scripts/affected-modules.py test-filter --base $(BASE))"; \
	if [ -z "$$filter" ]; then echo "変更に関係するテストターゲットが無いので、テストは流しません。"; exit 0; fi; \
	echo "テスト対象: $$filter"; \
	scripts/with-local-package-lock.sh $(CURDIR)/LocalPackage -- \
		swift test --package-path $(CURDIR)/LocalPackage --disable-sandbox $(if $(COVERAGE),--enable-code-coverage) --filter "$$filter"

build-cli: ## CLI（homete-cli）と行動テストをビルド（AgentToolsPackage。ホストのmacOS向け）
	scripts/with-local-package-lock.sh $(CURDIR)/AgentToolsPackage -- \
		swift build --package-path $(CURDIR)/AgentToolsPackage --disable-sandbox --build-tests

# macOSでエミュレーターに向けるときに、テストのプロセスへ読み込ませるKeychainの差し替え（doc/adr/0081）
KEYCHAIN_SHIM_DYLIB := $(CURDIR)/AgentToolsPackage/.build/debug/libHometeKeychainShim.dylib

test-behavior: ## HometeAppCoreのViewModelをCLIと同じ入口で動かす行動テストを実行。FILTER=<Suite名>で絞り込める。BACKEND=emulatorでFirebase Emulator Suiteに向ける（macOS。先に make emulator-start。doc/tech/agent-cli.md）
ifeq ($(BACKEND),emulator)
	@# /usr/bin/swift はSIPで守られていて、子プロセスにDYLD_*を渡さない。ツールチェーンのswift-testを直接呼んで、
	@# テストのプロセスにKeychainの差し替えを読み込ませる。テストバンドルにリンクしただけでは差し替わらない。
	@# エミュレーターは1つなので、シナリオごとに中身を入れ直すテストを並べずに1件ずつ流す。
	@# ほかのエミュレーターのテストとも同時に流さない（with-emulator-lock.sh）。ロックを取る/usr/bin/perlもSIPで守られていて
	@# DYLD_*を落とすので、環境変数はenvの引数で渡す
	scripts/with-local-package-lock.sh $(CURDIR)/AgentToolsPackage -- \
		swift build --package-path $(CURDIR)/AgentToolsPackage --disable-sandbox --build-tests
	scripts/with-emulator-lock.sh env HOMETE_BACKEND=emulator DYLD_INSERT_LIBRARIES=$(KEYCHAIN_SHIM_DYLIB) \
		FIRESTORE_EMULATOR_HOST=$(or $(FIRESTORE_EMULATOR_HOST),127.0.0.1:8080) \
		FIREBASE_AUTH_EMULATOR_HOST=$(or $(FIREBASE_AUTH_EMULATOR_HOST),127.0.0.1:9099) \
		"$$(dirname "$$(xcrun --find swift)")/swift-test" --package-path $(CURDIR)/AgentToolsPackage --disable-sandbox \
		--skip-build --no-parallel $(if $(FILTER),--filter '$(FILTER)')
else
	scripts/with-local-package-lock.sh $(CURDIR)/AgentToolsPackage -- \
		swift test --package-path $(CURDIR)/AgentToolsPackage --disable-sandbox $(if $(FILTER),--filter '$(FILTER)')
endif

test-behavior-simulator: ## 行動テストを、iOSシミュレーターでFirebase Emulator Suiteに向けて流す。先に make emulator-start。FILTER=<Suite名>で絞り込める。xq run --sim で流す（doc/tech/agent-cli.md）
	scripts/with-emulator-lock.sh scripts/test-behavior-simulator.sh $(FILTER)

# InfraPackageのエミュレーターのテストで読み込ませるKeychainの差し替え。CLI・行動テストの分とは別に、KeychainShimのパッケージだけでビルドする
EMULATOR_CLIENT_TESTS_SHIM_DYLIB := $(CURDIR)/AgentToolsPackage/KeychainShim/.build/debug/libHometeKeychainShim.dylib

test-emulator-clients: ## HometeFirebaseClientsのClientを、Firebase Emulator Suiteに向けて本物のSDK・ルール・Functionsで確かめる（macOS。先に make emulator-start。FILTER=<Suite名など>で絞り込める。doc/tech/agent-cli.md）
	@curl -fsS -o /dev/null --max-time 3 "http://$(or $(FIRESTORE_EMULATOR_HOST),127.0.0.1:8080)/" || \
		{ echo "error: Firestoreのエミュレーターに届かない。先に make emulator-start で起動する" >&2; exit 1; }
	scripts/with-local-package-lock.sh $(CURDIR)/AgentToolsPackage/KeychainShim -- \
		swift build --package-path $(CURDIR)/AgentToolsPackage/KeychainShim --disable-sandbox --product HometeKeychainShim
	@# --build-tests は、macOSでビルドできないAppRoot（UIPackageはiOSだけ）まで含める。テストバンドルのプロダクトだけをビルドする
	scripts/with-local-package-lock.sh $(CURDIR)/InfraPackage -- \
		swift build --package-path $(CURDIR)/InfraPackage --disable-sandbox --product InfraPackagePackageTests
	@# 流すのはHometeFirebaseClientsTestsだけ。HometeEmulatorSupportTestsはエミュレーターの中身を全部消すので混ぜない。
	@# 環境変数をenvの引数で渡す理由は test-behavior と同じ
	scripts/with-emulator-lock.sh env DYLD_INSERT_LIBRARIES=$(EMULATOR_CLIENT_TESTS_SHIM_DYLIB) \
		FIRESTORE_EMULATOR_HOST=$(or $(FIRESTORE_EMULATOR_HOST),127.0.0.1:8080) \
		FIREBASE_AUTH_EMULATOR_HOST=$(or $(FIREBASE_AUTH_EMULATOR_HOST),127.0.0.1:9099) \
		"$$(dirname "$$(xcrun --find swift)")/swift-test" --package-path $(CURDIR)/InfraPackage --disable-sandbox \
		--skip-build --no-parallel --filter 'HometeFirebaseClientsTests\..*$(FILTER)'

emulator-start: ## エミュレーター版の行動テスト・CLIのためにFirebase Emulator Suiteをバックグラウンドで起動する（HOMETE_BACKEND_DIR=<homete_backend>、既定は../homete_backend）
	scripts/firebase-emulator.sh start

emulator-stop: ## make emulator-start で起動したエミュレーターを止める
	scripts/firebase-emulator.sh stop

run-cli: ## CLIを起動する。標準入力の ls / do <JSON> に標準出力のJSONで答える（SCENARIO=<名前>、既定はtoday。BACKEND=emulatorでFirebase Emulator Suiteに向ける。macOSだけ）
	@scripts/with-local-package-lock.sh $(CURDIR)/AgentToolsPackage -- \
		swift build --package-path $(CURDIR)/AgentToolsPackage --disable-sandbox --product homete-cli 1>&2
	@$(CURDIR)/AgentToolsPackage/.build/debug/homete-cli --scenario $(or $(SCENARIO),today) --backend $(or $(BACKEND),fixture)

CLI_MONKEY_LOCK := $(if $(filter emulator,$(BACKEND)),scripts/with-emulator-lock.sh)

cli-monkey: ## CLIをランダムに操作して、クラッシュ・ハング・不整合を探す（SEEDS=5 STEPS=200 START_SEED=0 JOBS=4 SCENARIOS="<名前> …" BACKEND=fixture|emulator）。ローカル専用
	@scripts/with-local-package-lock.sh $(CURDIR)/AgentToolsPackage -- \
		swift build --package-path $(CURDIR)/AgentToolsPackage --disable-sandbox --product homete-cli 1>&2
	@# エミュレーター向けは、ほかのエミュレーターのテストと中身を消し合わないよう、実行全体でロックを取る（with-emulator-lock.sh）
	$(CLI_MONKEY_LOCK) python3 scripts/cli-monkey.py run --seeds $(or $(SEEDS),5) --steps $(or $(STEPS),200) \
		--start-seed $(or $(START_SEED),0) --jobs $(or $(JOBS),4) --backend $(or $(BACKEND),fixture) \
		$(foreach s,$(SCENARIOS),--scenario $(s)) --out $(CURDIR)/Build/cli-monkey

cli-monkey-replay: ## make cli-monkey で見つけた問題の最小の手順を流し直す（INDEX=<report.jsonのissuesの番号>、REPORT=<report.json>）
	$(CLI_MONKEY_LOCK) python3 scripts/cli-monkey.py replay $(or $(REPORT),$(CURDIR)/Build/cli-monkey/report.json) --index $(or $(INDEX),0) \
		--backend $(or $(BACKEND),fixture)

snapshot-affected: ## 直接変えたHometeUI・FeatureUIのプレビューだけ、ローカルでVRTを流す（BASE=<ref>）。参照スナップショットは更新しない
	scripts/run-affected-snapshots.sh $(BASE)

clean-vrt-derived-data: ## ローカルVRTがworktreeごとに作るDerivedDataのうち、worktreeがもう無いものを消す
	scripts/clean-vrt-derived-data.sh --stale

check-previews: ## VRT(Prefire)のビルドが壊れる#Previewを静的に検出
	python3 scripts/check-prefire-previews.py

check-translations: ## String Catalogの英訳の抜けと、使われなくなった文言を検出
	python3 scripts/check-missing-translations.py

copy-xcode-cloud-secret: ## Xcode Cloudに貼るSECRET_XCCONFIGをクリップボードへコピー。ENV=devでSECRET_XCCONFIG_DEV（例: make copy-xcode-cloud-secret ENV=dev）
	scripts/copy-xcode-cloud-secret.sh $(or $(ENV),prod)

xcode-cloud: ## Xcode Cloudのビルドの状態・issue・テスト結果・artifactを確認（例: make xcode-cloud ARGS="status 458"。コマンド一覧は make xcode-cloud ARGS=help）
	scripts/xcode-cloud.sh $(ARGS)

install-hooks: ## git hooks（pre-commitでSwiftFormat実行）を有効化
	git config core.hooksPath scripts/git-hooks
	@echo "✅ git hooksを scripts/git-hooks に設定しました"

format: ## プロダクション+テストコード全体にSwiftFormatを実行
	swift package --package-path ProjectTools --disable-sandbox plugin \
		--allow-writing-to-package-directory \
		--allow-writing-to-directory $(CURDIR) \
		swiftformat --config .swiftformat \
		homete hometeSnapshotTests hometeEmulatorHost hometeEmulatorTests LocalPackage UIPackage InfraPackage AgentToolsPackage

setup-project: ## iOSプロジェクトのセットアップ
	@bash scripts/setup_ruby.sh
	@echo "Bundler依存関係をインストール中..."
	rbenv exec bundle config set --local path 'vendor/bundle'
	rbenv exec bundle install
	@echo "ProjectToolsをビルド中..."
	swift build --package-path ProjectTools --scratch-path ProjectTools/.build
	@echo "開発用プロビジョニングプロファイルを取得中..."
	rbenv exec bundle exec fastlane install_dev_profile
	@echo "本番用プロビジョニングプロファイルを取得中..."
	rbenv exec bundle exec fastlane install_prod_profile
	@$(MAKE) install-hooks
	@echo "✅ セットアップ完了！"
