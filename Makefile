.PHONY: test-core build-core build-mac run-mac app-mac

CARGO ?= $(shell command -v cargo || echo "$(HOME)/.cargo/bin/cargo")

test-core:
	$(CARGO) test --manifest-path core/Cargo.toml

build-core:
	$(CARGO) build --release --manifest-path core/Cargo.toml

build-mac: build-core
	cd apps/macos && swift build -c release

run-mac: build-core
	cd apps/macos && swift run GalEverythingMac

app-mac:
	./scripts/package-mac-app.sh
