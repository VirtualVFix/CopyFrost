# CopyFrost build entry point.
#
# Single source of truth for every build / run / test variant. Run `make`
# (or `make help`) to list them.
# VS Code tasks (.vscode/tasks.json) and the UI-automation skill call these targets too. # dev only
#
# Local configuration lives in `.env` (gitignored; copy it from `.env.example`). The
# variables are loaded below and exported into the recipe environment.
# The feature flags in it decide what a Release build contains. # dev only
# Use plain `KEY=value` lines (Make syntax: no quotes, no spaces around =).
-include .env
export

# Code signing for the .app targets: when DEVELOPMENT_TEAM is set (in .env) build
# signed with it; otherwise compile-check unsigned so no Apple team is required.
SIGN := $(if $(strip $(DEVELOPMENT_TEAM)),CODE_SIGNING_ALLOWED=YES DEVELOPMENT_TEAM=$(strip $(DEVELOPMENT_TEAM)),CODE_SIGNING_ALLOWED=NO)

# dev only >>>
# Optional features: `debug` puts one in Debug builds, 1 also in Release and 0 in neither.
# `make app-release COPYFROST_FEEDBACK=1` outranks .env for one build. Package.swift reads the
# exported variable, the app target gets a build setting. Release never gets DEBUG_FEATURES.
# A feature in DEFAULT_FEATURES is in Release without a value too, so the last line of a Release
# build names it when it is left out.
RELEASE_FEATURES := COPYFROST_NEW_FILTER COPYFROST_NEW_TRANSFORM COPYFROST_FEEDBACK COPYFROST_BUG_REPORT \
	COPYFROST_FEATURE_REQUEST COPYFROST_LOGS COPYFROST_AUTO_PASTE
DEFAULT_FEATURES := COPYFROST_AUTO_PASTE
DEBUG_FEATURES := COPYFROST_TELEMETRY COPYFROST_CODE_TOOLS
FEATURES := $(RELEASE_FEATURES) $(DEBUG_FEATURES)

# A comment after a value leaves a space behind, so strip first. xcodebuild would ignore a wrong
# value or name without a word, so every target stops here instead.
$(foreach name,$(FEATURES),$(eval override $(name) := $(strip $($(name)))))
$(foreach name,$(FEATURES),$(if $(filter-out debug 1 0,$($(name)))$(word 2,$($(name))),\
	$(error Set $(name) to debug, 1 or 0)))
$(foreach name,$(filter-out $(FEATURES),$(filter COPYFROST_%,$(.VARIABLES))),\
	$(if $(filter file command,$(origin $(name))),$(error $(name) is not a feature flag)))

IN_DEBUG := $(strip $(foreach name,$(FEATURES),$(if $(filter 0,$($(name))),,$(name))))
IN_RELEASE := $(strip $(foreach name,$(RELEASE_FEATURES),\
	$(if $(filter 1,$(or $($(name)),$(if $(filter $(name),$(DEFAULT_FEATURES)),1))),$(name))))
ADDED := $(filter-out $(DEFAULT_FEATURES),$(IN_RELEASE))
LEFT_OUT := $(filter-out $(IN_RELEASE),$(DEFAULT_FEATURES))
CHANGES := $(strip $(if $(ADDED),added $(ADDED)) $(if $(LEFT_OUT),left out $(LEFT_OUT)))
SHOW_DEBUG := @echo 'Optional features in this Debug build: $(or $(IN_DEBUG),none)'
SHOW_RELEASE := @echo '$(if $(CHANGES),WARNING: not the default Release build: $(CHANGES). )Optional features in this Release build: $(or $(IN_RELEASE),none)'

XCODEBUILD := xcodebuild -project CopyFrost.xcodeproj -scheme CopyFrost \
	$(foreach name,$(FEATURES),$(if $($(name)),$(name)=$($(name))))
# <<< dev only
# main only: XCODEBUILD := xcodebuild -project CopyFrost.xcodeproj -scheme CopyFrost

.PHONY: help build build-release build-tests test project open app app-release app-signed run-app-signed archive clean
.PHONY: run run-capture build-signed run-signed dev-cert dev-cert-remove run-app-local reset-app-local xcbuild bump # dev only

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

# dev only >>>
# --- Unbundled smoke run: debug, no Info.plist / entitlements / LSUIElement ---

run: ## Run CopyFrostApp unbundled; signs with DEV_SIGN_ID when that cert exists (else ad-hoc). Honors .env
	swift build
	@$(SIGN_IF_PRESENT)
	"$(DEV_BIN)"

# The history panel is screenshot-excluded by default (security, design 6.5). This
# passes the DEBUG-only opt-in flag explicitly so UI automation can capture it; the
# same is achieved by DEBUG_ALLOW_SCREEN_CAPTURE=1 in .env (then `make run`).
# A release build ignores the flag entirely.
run-capture: ## Run with the history panel made screenshot-able (DEBUG only); signs when DEV_SIGN_ID exists
	swift build
	@$(SIGN_IF_PRESENT)
	"$(DEV_BIN)" --debug-allow-screen-capture

# The plain `make run` binary is ad-hoc signed, so its code hash changes on every
# build. The master key (ai.copyfrost.MasterKey) lives in the login keychain with an
# ACL bound to the creating binary, so after a rebuild macOS no longer recognizes the
# caller and re-prompts ("enter login keychain password / Always Allow") each launch.
# Signing the binary with a STABLE self-signed identity fixes that: after one Always
# Allow the ACL keeps matching across rebuilds. Dev-only; never touches a shipped build.
#
# One-time setup: create a self-signed Code Signing certificate named like DEV_SIGN_ID.
#   Keychain Access > Certificate Assistant > Create a Certificate
#   Name: CopyFrost Dev   Identity Type: Self Signed Root   Certificate Type: Code Signing
# Override the name with DEV_SIGN_ID in .env if you used a different one.
DEV_SIGN_ID ?= CopyFrost Dev
DEV_BIN := .build/debug/CopyFrostApp
DEV_ENTITLEMENTS := scripts/dev-codesign.entitlements

# The one codesign invocation shared by every signed path (SIGN_IF_PRESENT and build-signed), so the
# flags / entitlements stay in one place.
CODESIGN_DEV = codesign --force --sign "$(DEV_SIGN_ID)" --entitlements "$(DEV_ENTITLEMENTS)" "$(DEV_BIN)"

# Sign the just-built DEV_BIN with the stable dev identity IF that cert exists; otherwise run
# ad-hoc and warn that the master-key Keychain prompt may return. Keeps every run path quiet for
# devs who ran `make dev-cert`, without breaking a fresh checkout or CI with no cert. Shared by
# `run` and `run-capture`; build-signed / run-signed hard-require the cert instead.
SIGN_IF_PRESENT = security find-identity -p codesigning | grep -qF "$(DEV_SIGN_ID)" \
	&& $(CODESIGN_DEV) \
	|| echo "note: no '$(DEV_SIGN_ID)' code signing cert; running ad-hoc -- the master-key Keychain prompt may return. Run 'make dev-cert' to silence it."

# IMPORTANT: the SwiftPM/linker stamps a FRESH ad-hoc signature on every relink, and
# an ad-hoc signature's designated requirement is a per-build cdhash -- so the login-
# keychain ACL on the master key never matches twice and macOS re-prompts each build.
# Signing with the fixed DEV_SIGN_ID cert gives a STABLE `identifier + leaf cert` DR, so
# the ACL keeps matching. This must be the LAST step before launch on EVERY run path
# (plain `make run`, `swift run`, the bare binary, and a Cmd+B build all revert it to
# ad-hoc). build-signed is shared by run-signed AND the VS Code debugger preLaunchTask.
# get-task-allow (DEV_ENTITLEMENTS) keeps LLDB able to attach after the re-sign.
build-signed: ## swift build + sign with DEV_SIGN_ID (stable identity, debuggable). Used by run-signed and the debugger
	@# No -v: a self-signed cert is untrusted (CSSMERR_TP_NOT_TRUSTED) so -v hides it, but
	@# codesign signs with it fine (trust gates verification, not signing).
	@security find-identity -p codesigning | grep -qF "$(DEV_SIGN_ID)" || { \
		echo "error: code signing identity '$(DEV_SIGN_ID)' not found."; \
		echo "Run 'make dev-cert' to create it (or set DEV_SIGN_ID in .env to one you have)."; \
		exit 1; }
	swift build
	$(CODESIGN_DEV)

run-signed: build-signed ## Run the standalone dev binary without custom transforms
	@echo 'This standalone binary has no transform service. Use make run-app-signed for custom recipes.'
	"$(DEV_BIN)"

dev-cert: ## One-time: create the self-signed DEV_SIGN_ID code signing cert for run-signed
	./scripts/make-dev-cert.sh

dev-cert-remove: ## Remove (revoke) the self-signed DEV_SIGN_ID cert + key + trust setting created by dev-cert
	@security find-identity -p codesigning | grep -qF "$(DEV_SIGN_ID)" || { \
		echo "No '$(DEV_SIGN_ID)' code signing identity found. Nothing to remove."; exit 0; }
	@# Drop the code-signing trust setting first (best-effort; needs the cert file before delete).
	-@f=$$(mktemp); security find-certificate -c "$(DEV_SIGN_ID)" -p > "$$f" 2>/dev/null \
		&& security remove-trusted-cert "$$f" 2>/dev/null; rm -f "$$f"
	security delete-identity -c "$(DEV_SIGN_ID)" "$$HOME/Library/Keychains/login.keychain-db"
	@echo "Removed code signing identity + trust for '$(DEV_SIGN_ID)'. Next 'make run' reverts to ad-hoc signing."

# <<< dev only
# --- Signed .app via the generated Xcode project -----------------------------

project: ## Generate CopyFrost.xcodeproj from project.yml (needs: brew install xcodegen)
	./scripts/generate-project.sh

open: project ## Generate the project and open it in Xcode
	open CopyFrost.xcodeproj

app: project ## Build the .app (Debug). Signed if DEVELOPMENT_TEAM is set in .env, else unsigned
	$(XCODEBUILD) -configuration Debug $(SIGN) build
	$(SHOW_DEBUG) # dev only

app-release: project ## Build the .app (Release). Signed if DEVELOPMENT_TEAM is set, else unsigned
	$(XCODEBUILD) -configuration Release $(SIGN) build
	$(SHOW_RELEASE) # dev only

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
	$(SHOW_RELEASE) # dev only

run-app-signed: app-signed ## Launch the verified app bundle with custom transform support
	/usr/bin/open "$(SIGNED_APP)"

# dev only >>>
# --- Release app in /Applications without an Apple team, to try a first start ---
#
# No sandbox, no Secure Enclave key and no custom transforms: those need app-signed.

LOCAL_BUILD_ROOT := $(CURDIR)/.build/CopyFrostLocal
LOCAL_BUILT := $(LOCAL_BUILD_ROOT)/Build/Products/Release/CopyFrost.app
LOCAL_APP := /Applications/CopyFrost.app
APP_ID := ai.copyfrost.CopyFrost
# DEV_SIGN_ID keeps the Accessibility and Keychain permissions across rebuilds. Without it: ad-hoc.
LOCAL_SIGN = security find-identity -p codesigning | grep -qF "$(DEV_SIGN_ID)" && id="$(DEV_SIGN_ID)" || id=-
NOT_RUNNING = @! pgrep -x 'CopyFrost|CopyFrostApp' >/dev/null || { echo 'Quit CopyFrost first.' >&2; exit 1; }

run-app-local: ## Build the Release app without a team, install it in /Applications and open it
	$(NOT_RUNNING)
	./scripts/generate-project.sh
	$(XCODEBUILD) -configuration Release -derivedDataPath "$(LOCAL_BUILD_ROOT)" CODE_SIGNING_ALLOWED=NO build
	@$(LOCAL_SIGN); set -ex; \
		codesign --force --sign "$$id" "$(LOCAL_BUILT)/Contents/XPCServices/CopyFrostTransformService.xpc"; \
		codesign --force --sign "$$id" "$(LOCAL_BUILT)"; \
		codesign --verify --deep --strict "$(LOCAL_BUILT)"
	$(NOT_RUNNING)
	rm -rf "$(LOCAL_APP)"
	ditto "$(LOCAL_BUILT)" "$(LOCAL_APP)"
	$(SHOW_RELEASE)
	open "$(LOCAL_APP)"

# `make run` uses the same folder and key. A sandboxed app keeps its data in a container and is left alone.
reset-app-local: ## Delete the history, settings and key of run-app-local and make run, after a question
	$(NOT_RUNNING)
	@[ ! -e "$$HOME/Library/Containers/$(APP_ID)" ] || { \
		echo 'A signed CopyFrost has data on this Mac. This reset is only for the app without a team.' >&2; exit 1; }
	@echo 'This deletes the CopyFrost history, settings and encryption key on this Mac. It cannot be undone.'
	@printf 'Type delete to go on: '; read -r answer; [ "$$answer" = delete ] || { echo 'Nothing was deleted.'; exit 1; }
	-@for id in $(APP_ID) CopyFrostApp; do defaults delete $$id 2>/dev/null; done; true
	rm -rf "$$HOME/Library/Application Support/CopyFrost"
	-@security delete-generic-password -s ai.copyfrost.MasterKey >/dev/null 2>&1
	-@tccutil reset Accessibility $(APP_ID)
	@echo 'Done. The next start of CopyFrost is a first start.'

# <<< dev only
ARCHIVE := $(CURDIR)/.build/CopyFrostArchive/CopyFrost.xcarchive

# Archive here and not in Xcode: Xcode does not read .env and would use the default features. # dev only
archive: ## Archive the signed Release app for App Store Connect
	$(REQUIRE_TEAM)
	./scripts/generate-project.sh
	$(XCODEBUILD) -configuration Release -derivedDataPath "$(SIGNED_BUILD_ROOT)" -archivePath "$(ARCHIVE)" \
		CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES DEVELOPMENT_TEAM="$$DEVELOPMENT_TEAM" archive
	/usr/bin/python3 -I -B scripts/check-transform-app.py "$(ARCHIVE)/Products/Applications/CopyFrost.app" "$$DEVELOPMENT_TEAM"
	@echo "Verified archive at $(ARCHIVE)"
	$(SHOW_RELEASE) # dev only

# dev only >>>
xcbuild: app ## Alias for `app` (kept for the copyfrost-ui-automation skill)

bump: ## Raise the version: make bump PART=patch (or minor, major, build, 1.4.0)
	@python3 -B scripts/bump_version.py $(PART)

# <<< dev only
clean: ## Remove .build and the generated Xcode project
	rm -rf .build CopyFrost.xcodeproj
