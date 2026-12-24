#!/bin/bash
# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

# Open one fixture scene at a time in the guest and save its settled window as a PNG.
# guest_check.py runs this with G set to the guest job folder.
set -eu
umask 077
case "${TEST_RUNNER_COPYNEST_UI_GUEST:-}" in
  copynest-mac-test) ;;
  *) exit 64 ;;
esac
[[ "$(/usr/sbin/sysctl -n hw.model)" == VirtualMac* ]] || exit 1
[[ "$(stat -f %Su /dev/console)" == "$(id -un)" ]] || exit 1
evidence=$1
test -d "$evidence"
shift
host="$G/dd/Build/Products/Debug/CopyNestUITestHost.app/Contents/MacOS/CopyNestUITestHost"
test -x "$host"
if pgrep -x CopyFrost >/dev/null || pgrep -x CopyNest >/dev/null || pgrep -x CopyNestUITestHost >/dev/null; then echo 'Existing session, not starting'; exit 75; fi
pid=
finish_fixture(){
 if [ -n "$pid" ]; then
   if kill -0 "$pid" >/dev/null 2>&1; then
     kill -TERM "$pid"
     # An open dialog blocks a normal quit, and the job would wait for it forever.
     for _ in $(seq 1 15); do kill -0 "$pid" 2>/dev/null || break; sleep .2; done
     kill -KILL "$pid" 2>/dev/null || true
   fi
   wait "$pid" 2>/dev/null || true
   pid=
 fi
}
trap finish_fixture EXIT
run_case(){
  local appearance=$1 scene=$2 variant=$3 offset=$4
  local flag=()
  local opt=()
  local delay="4.25"
  local name="$appearance-$scene-$variant"
  case "$appearance" in
    systemdark) appearance=dark; opt=(--fixture-system-theme);;
    systemlight) appearance=light; opt=(--fixture-system-theme);;
    light|dark) ;;
    *) exit 64;;
  esac
  case "$variant" in
    photo) flag=(--fixture-match photo) ;;
    copyonly) flag=(--fixture-match manualCopy) ;;
    alerts) flag=(--fixture-menu-alerts) ;;
    setbasic) flag=(--fixture-match setBasic) ;;
    setcode) flag=(--fixture-match setCode) ;;
    setai) flag=(--fixture-match setAI) ;;
    setdocs) flag=(--fixture-match setDocs) ;;
    setwriting) flag=(--fixture-match setWriting) ;;
    setdata) flag=(--fixture-match setData) ;;
    setdesign) flag=(--fixture-match setDesign) ;;
    setvideo) flag=(--fixture-match setVideo) ;;
    setaudio) flag=(--fixture-match setAudio) ;;
    setmedia) flag=(--fixture-match setMedia) ;;
    list) flag=(--fixture-list-only) ;;
    wrap) flag=(--fixture-list-only --fixture-wrap-filters) ;;
    no-match) flag=(--fixture-no-match) ;;
    wildcard) flag=(--fixture-wildcard) ;;
    skip) flag=(--fixture-setup-skipped) ;;
    full) flag=(--fixture-history-full) ;;
    combined) flag=(--fixture-history-full --fixture-setup-skipped) ;;
    masteroff) flag=(--fixture-state after) ;;
    picker) flag=(--fixture-wrap-filters) ;;
    keyboard) flag=(--fixture-list-only --fixture-space-peek) ;;
    one) flag=(--fixture-strip-count 15 --fixture-match oneRow) ;;
    strippeek) flag=(--fixture-strip-count 15 --fixture-match stripPeek) ;;
    proxies) flag=(--fixture-match stripProxies --fixture-strip-count 15) ;;
    statuses) flag=(--fixture-match stripStatus --fixture-strip-count 15) ;;
    all) flag=(--fixture-match allProxies) ;;
    proxyfilter) flag=(--fixture-match filterProxies) ;;
    later) flag=(--fixture-match later) ;;
    mixed|personal|secret|json|yaml|xml|python|html|swift|document) flag=(--fixture-match "$variant") ;;
    txt) flag=(--fixture-match plainFile) ;;
    two) flag=(--fixture-strip-rows 2 --fixture-strip-count 26) ;;
    three) flag=(--fixture-strip-rows 3 --fixture-match third) ;;
    four) flag=(--fixture-strip-rows 4 --fixture-match fourth) ;;
    sparse) flag=(--fixture-strip-rows 4 --fixture-strip-count 9 --fixture-match oneRow) ;;
    noicons) flag=(--fixture-strip-count 26 --fixture-no-icons) ;;
    large) flag=(--fixture-large-content) ;;
    legacy) flag=(--fixture-legacy-media) ;;
    both) flag=(--fixture-row-buttons --fixture-mask --fixture-recording) ;;
    motion-fox|motion-paws|motion-clipboard)
      test "$scene" = cf
      scene=history
      flag=(--paper-flow "$variant")
      ;;
    showsetup) flag=(--paper-flow setup) ;;
    setup[1-7]) flag=(--paper-flow setup --paper-guide-step "${variant#setup}") ;;
    setupstrip) flag=(--paper-flow setup --paper-guide-step 4 --paper-guide-layout strip --paper-guide-rows 1) ;;
    setuprows) flag=(--paper-flow setup --paper-guide-step 4 --paper-guide-layout strip --paper-guide-rows 4) ;;
    setupcustom) flag=(--paper-flow setup --paper-guide-step 2 --paper-guide-custom-rule) ;;
    setuphidden) flag=(--paper-flow setup --paper-guide-step 2 --paper-guide-custom-rule --paper-guide-names-hidden) ;;
    setuppaused) flag=(--paper-flow setup --paper-guide-step 5 --paper-guide-paused) ;;
    setupreview) flag=(--paper-flow setup --paper-guide-step 7 --paper-guide-custom-rule --paper-guide-paused) ;;
    showtour) flag=(--paper-flow tour) ;;
    showcleanup) flag=(--paper-flow cleanup) ;;
    showsave) flag=(--paper-flow export) ;;
    settings[0-9]*) ;;
    recipes[0-9]*) ;;
    before|after) flag=(--fixture-state "$variant") ;;
    recording) flag=(--fixture-recording) ;;
    masked) flag=(--fixture-mask --fixture-recording) ;;
    locked) flag=(--fixture-locked) ;;
    auth) flag=(--fixture-menu-auth) ;;
    filtered) flag=(--fixture-filtered) ;;
    manual) flag=(--fixture-mask) ;;
    bin) flag=(--fixture-match inBin) ;;
    deleted|unavailable) flag=(--fixture-match "$variant") ;;
    small) flag=(--fixture-small-settings) ;;
    noimages) flag=(--fixture-no-thumbnails) ;;
    buttons) flag=(--fixture-row-buttons) ;;
    custommask) flag=(--fixture-mask --fixture-recording --fixture-row-buttons) ;;
    click) flag=(--fixture-paste-click) ;;
    *) exit 64;;
  esac
  case "$scene" in history|peek|resize|strip|menu|proxies|notices|keyboard|empty|about|settings-general|settings-view|settings-capture|settings-cleanup|settings-security|settings-transforms|settings-keyboard|settings-permissions|settings-logs|settings-telemetry|settings-activities|settings-filters|filter-editor|markdown-editor|markdown-preview|code-preview|code-editor|text-editor|first-use|image-preview|image-compact|image-rich|video-preview|audio-preview|pdf-preview|media-strip|media-menu|proxy-history|color-preview|expiration|terminal-review|color-review|text-review|json-review|invalid-review|editable-file|link-preview|capture-menu) ;; *) exit 64;; esac
  case "$scene:$variant" in
    settings-general:settings0) opt+=(--fixture-part setup) ;;
    settings-general:settings1) opt+=(--fixture-part startup) ;;
    settings-general:settings2) opt+=(--fixture-part delivery) ;;
    settings-general:settings3) opt+=(--fixture-part reset) ;;
    settings-view:settings0) opt+=(--fixture-part layout) ;;
    settings-view:settings1) opt+=(--fixture-part rows) ;;
    settings-view:settings2) opt+=(--fixture-part content) ;;
    settings-view:settings3) opt+=(--fixture-part strip) ;;
    settings-view:settings4) opt+=(--fixture-part font) ;;
    settings-capture:settings0) opt+=(--fixture-part limits) ;;
    settings-capture:settings1) opt+=(--fixture-part proxies) ;;
    settings-capture:settings2) opt+=(--fixture-part media) ;;
    settings-capture:settings3) opt+=(--fixture-part excluded) ;;
    settings-security:settings0) opt+=(--fixture-part recording) ;;
    settings-security:settings1) opt+=(--fixture-part lock) ;;
    settings-security:settings2) opt+=(--fixture-part expiration) ;;
    settings-security:settings3) opt+=(--fixture-part history) ;;
    settings-transforms:recipes0) opt+=(--fixture-part recipes) ;;
    settings-transforms:recipes1) opt+=(--fixture-part format) ;;
    settings-transforms:recipes2) opt+=(--fixture-part rules) ;;
    settings-transforms:recipes3) opt+=(--fixture-part builtins) ;;
    settings-keyboard:settings0) opt+=(--fixture-part keys) ;;
    settings-keyboard:settings1) opt+=(--fixture-part keys) ;;
    settings-keyboard:settings2) opt+=(--fixture-part panel) ;;
    settings-permissions:settings0) opt+=(--fixture-part macos) ;;
    settings-permissions:settings1) opt+=(--fixture-part app) ;;
    settings-permissions:settings2) opt+=(--fixture-part protection) ;;
    settings-transforms:before) opt+=(--fixture-part pinned) ;;
  esac
  if [[ "$offset" =~ ^[0-9]+$ ]];then
    opt+=(--fixture-scroll "$offset")
    delay=2
  fi
  local win="" verify="" attempt matched=0
  for word in ${flag[@]+"${flag[@]}"}; do
    if [[ "$word" = "--fixture-match" ]]; then matched=1;fi
  done
  local testline="" geometry="" wid="" after="" stable=0 frame expected=""
  if [ "$scene" = media-strip ];then
    case "$variant" in
      two) expected=322 ;;
      three) expected=443 ;;
      four) expected=564 ;;
      # One card row, the gap and a Peek with a 218 pt poster, its caption, the size line and the actions.
      strippeek) expected=512 ;;
      # One card row under the recording notice.
      masked) expected=241 ;;
      *) expected=174 ;;
    esac
  fi
  for attempt in 1 2 3; do
    if /usr/bin/pgrep -x CopyFrost >/dev/null || /usr/bin/pgrep -x CopyNest >/dev/null || /usr/bin/pgrep -x CopyNestUITestHost >/dev/null;then exit 75;fi
    COPYNEST_UI_GUEST="$TEST_RUNNER_COPYNEST_UI_GUEST" "$host" --debug-allow-screen-capture --fixture-gallery --fixture-scene "$scene" --fixture-appearance "$appearance" ${flag[@]+"${flag[@]}"} ${opt[@]+"${opt[@]}"} > "$evidence/$name.launch" 2>&1 &
    pid=$!
    for count in $(seq 1 84); do
      kill -0 "$pid" 2>/dev/null || break
      win=$("$G/window" "$pid") && break || true
      sleep .2
    done
    testline="";geometry=""
    if [ "$matched" -eq 1 ]; then
      for check in $(seq 1 100); do
        if grep -q '^CN_SAMPLE ' "$evidence/$name.launch"|| ! kill -0 "$pid" 2>/dev/null;then break;fi
        sleep .1
      done
      testline=$(grep '^CN_SAMPLE ' "$evidence/$name.launch"||true)
      case "$variant" in
        setvideo|setmedia|setaudio) sleep 4 ;;
        *) sleep 2.15 ;;
      esac
    elif [[ "$offset" =~ ^[0-9]+$ ]];then
      for check in $(seq 1 100); do
        if grep -q '^CN_SCROLL ' "$evidence/$name.launch"|| ! kill -0 "$pid" 2>/dev/null;then break;fi
        sleep .1
      done
      geometry=$(grep '^CN_SCROLL ' "$evidence/$name.launch"||true)
      sleep .75
    else
      case "$scene" in
        video-preview|audio-preview) sleep 5.2 ;;
        *) sleep "$delay" ;;
      esac
    fi
    if kill -0 "$pid" 2>/dev/null && verify=$("$G/window" "$pid"); then
      local qualified=yes
      if [ "$matched" -eq 1 ] && ! [[ "$testline" =~ ^CN_SAMPLE[[:space:]][a-zA-Z]+[[:space:]]verified$ ]];then qualified=no;fi
      if [[ "$offset" =~ ^[0-9]+$ ]] && ! [[ "$geometry" =~ ^CN_SCROLL([[:space:]][0-9]+){7}$ ]];then qualified=no;fi
      if [ "$qualified" = yes ];then
        local previousBytes=0 bytes=0
        for check in $(seq 1 20);do
          sleep .18
          frame=$("$G/window" "$pid") || break
          if [ "$frame" != "$verify" ];then verify=$frame;continue;fi
          if [ -n "$expected" ]&&[ "$(echo "$verify"|cut -d' ' -f5)" != "$expected" ];then continue;fi
          wid="${verify%% *}"
          [[ "$wid" =~ ^[0-9]+$ ]]
          /usr/sbin/screencapture -x -o -l "$wid" "$evidence/$name.png" || break
          test -s "$evidence/$name.png" || break
          after=$("$G/window" "$pid") || break
          if [ "$verify" = "$after" ];then
            bytes=$(stat -f %z "$evidence/$name.png")
            if [ "$previousBytes" -gt 0 ] && [ "$((bytes*100))" -ge "$((previousBytes*99))" ] && [ "$((bytes*100))" -le "$((previousBytes*101))" ]; then stable=1; break;fi
            previousBytes=$bytes
            sleep .65
          else
            previousBytes=0
            verify=$after
          fi
        done
      fi
    fi
    if [ "$stable" -eq 1 ]; then break;fi
    finish_fixture
    if grep -Eq '^CN_FIXTURE_MISMATCH (row|window|selection|loading|subject)$' "$evidence/$name.launch";then
      grep -E '^CN_FIXTURE_MISMATCH (row|window|selection|loading|subject)$' "$evidence/$name.launch"|head -1
    fi
    if [ "$attempt" -eq 3 ];then echo "No verified window for $name $verify";exit 74;fi
    echo "$name retry after a transient launch failure" >> "$evidence/retries"
    sleep 1
  done
  test "$stable" = 1
  if [ "$matched" -eq 1 ];then echo "$name $testline" >> "$evidence/samples";fi
  if [[ "$offset" =~ ^[0-9]+$ ]];then echo "$name $geometry" >> "$evidence/offsets";fi
  echo "$name $verify $(shasum -a 256 "$evidence/$name.png" | cut -d ' ' -f1)" | tee -a "$evidence/receipt"
  finish_fixture
}
for param in "$@"; do
 IFS=: read -r appearance scene variant offset <<< "$param"
 [[ "$scene" =~ ^[a-z-]+$ && "$variant" =~ ^[a-z0-9-]+$ && "$offset" =~ ^([0-9]+|n)$ ]]
 run_case "$appearance" "$scene" "$variant" "$offset"
done
test -z "$pid"
echo verified
