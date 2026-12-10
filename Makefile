.PHONY: test-core build-core build-mac run-mac app-mac prepare-font

CARGO ?= $(shell command -v cargo || echo "$(HOME)/.cargo/bin/cargo")

test-core:
	$(CARGO) test --manifest-path core/Cargo.toml

build-core:
	$(CARGO) build --release --manifest-path core/Cargo.toml

build-mac: build-core
	cd apps/macos && swift build -c release

prepare-font:
	bash scripts/prepare-export-font.sh

run-mac: build-core prepare-font
	cd apps/macos && swift run GalEverythingMac

app-mac:
	./scripts/package-mac-app.sh
