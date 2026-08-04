.PHONY: bootstrap build test test-fast test-live test-ui test-insertion performance lint run verify-release package clean

bootstrap:
	@Scripts/bootstrap.sh

build: bootstrap
	@Scripts/build.sh

test: bootstrap
	@Scripts/test.sh all

test-fast: bootstrap
	@Scripts/test.sh fast

test-live: bootstrap
	@Scripts/test.sh audio
	@Scripts/live-openai-smoke.sh

test-ui: bootstrap
	@Scripts/test.sh ui

test-insertion: bootstrap
	@Scripts/test.sh insertion

performance: bootstrap
	@Scripts/performance-smoke.sh

lint:
	@Scripts/lint.sh

run: build
	@Scripts/run-dev.sh

verify-release:
	@Scripts/verify-macos-app.sh

package: bootstrap
	@Scripts/package.sh

clean:
	@rm -rf DerivedData build
