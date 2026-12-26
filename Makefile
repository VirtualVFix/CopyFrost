# CopyFrost build entry point.
#
# Single source of truth for every build / run / test variant. Run `make`
# (or `make help`) to list them.
#
# Local configuration lives in `.env` (gitignored; copy it from `.env.example`). The
# variables are loaded below and exported into the recipe environment.
# Use plain `KEY=value` lines (Make syntax: no quotes, no spaces around =).
-include .env
export

# Code signing for the .app targets: when DEVELOPMENT_TEAM is set (in .env) build
# signed with it; otherwise compile-check unsigned so no Apple team is required.
SIGN := $(if $(strip $(DEVELOPMENT_TEAM)),CODE_SIGNING_ALLOWED=YES DEVELOPMENT_TEAM=$(strip $(DEVELOPMENT_TEAM)),CODE_SIGNING_ALLOWED=NO)

XCODEBUILD := xcodebuild -project CopyFrost.xcodeproj -scheme CopyFrost

.PHONY: help build build-release build-tests test project open app app-release app-signed run-app-signed archive clean

help: ## List the available targets
	@echo "CopyFrost build targets (see .env.example for the .env variables):"
	@grep -E '^[a-zA-Z0-9_-]+:.*## ' $(firstword $(MAKEFILE_LIST)) | awk 'BEGIN{FS=":.*## "}{printf "  make %-14s %s\n", $$1, $$2}'

# --- SwiftPM: libraries + executable -----------------------------------------

build: ## Debug build of the libs + CopyFrostApp (swift build)
	swift build

build-release: ## Optimized release build (swift build -c release)
	swift build -c release

build-tests: ## Compile everything including the test bundles, without running
	swift build --build-tests

test: ## Run the full test suite (swift test)
	swift test

# --- Signed .app via the generated Xcode project -----------------------------

project: ## Generate CopyFrost.xcodeproj from project.yml (needs: brew install xcodegen)
	./scripts/generate-project.sh

open: project ## Generate the project and open it in Xcode
	open CopyFrost.xcodeproj

app: project ## Build the .app (Debug). Signed if DEVELOPMENT_TEAM is set in .env, else unsigned
	$(XCODEBUILD) -configuration Debug $(SIGN) build

app-release: project ## Build the .app (Release). Signed if DEVELOPMENT_TEAM is set, else unsigned
	$(XCODEBUILD) -configuration Release $(SIGN) build

# A fixed path keeps the signed Release product separate from the SwiftPM
# executable, unsigned compile checks and older copies in DerivedData.
SIGNED_BUILD_ROOT := $(CURDIR)/.build/CopyFrostSigned
SIGNED_APP := $(SIGNED_BUILD_ROOT)/Build/Products/Release/CopyFrost.app

REQUIRE_TEAM = @printf '%s\n' "$$DEVELOPMENT_TEAM" | /usr/bin/grep -Eq '^[A-Z0-9]{10}$$' || { \
	echo 'Set DEVELOPMENT_TEAM to your ten-character Apple Developer Team ID.' >&2; \
	exit 1; }

app-signed: ## Build the sandboxed Release app with its signed custom-transform helper
	$(REQUIRE_TEAM)
	./scripts/generate-project.sh
	$(XCODEBUILD) -configuration Release -derivedDataPath "$(SIGNED_BUILD_ROOT)" \
		CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES DEVELOPMENT_TEAM="$$DEVELOPMENT_TEAM" build
	/usr/bin/python3 -I -B scripts/check-transform-app.py "$(SIGNED_APP)" "$$DEVELOPMENT_TEAM"
	@echo "Verified app bundle at $(SIGNED_APP)"

run-app-signed: app-signed ## Launch the verified app bundle with custom transform support
	/usr/bin/open "$(SIGNED_APP)"

ARCHIVE := $(CURDIR)/.build/CopyFrostArchive/CopyFrost.xcarchive

archive: ## Archive the signed Release app for App Store Connect
	$(REQUIRE_TEAM)
	./scripts/generate-project.sh
	$(XCODEBUILD) -configuration Release -derivedDataPath "$(SIGNED_BUILD_ROOT)" -archivePath "$(ARCHIVE)" \
		CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES DEVELOPMENT_TEAM="$$DEVELOPMENT_TEAM" archive
	/usr/bin/python3 -I -B scripts/check-transform-app.py "$(ARCHIVE)/Products/Applications/CopyFrost.app" "$$DEVELOPMENT_TEAM"
	@echo "Verified archive at $(ARCHIVE)"

clean: ## Remove .build and the generated Xcode project
	rm -rf .build CopyFrost.xcodeproj
