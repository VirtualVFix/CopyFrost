#!/bin/bash
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

# Open one fixture scene at a time in the guest and save its settled window as a PNG.
# guest_check.py runs this with G set to the guest job folder.
set -eu
umask 077
case "${TEST_RUNNER_COPYFROST_UI_GUEST:-}" in
  copyfrost-mac-test) ;;
  *) exit 64 ;;
esac
[[ "$(/usr/sbin/sysctl -n hw.model)" == VirtualMac* ]] || exit 1
[[ "$(stat -f %Su /dev/console)" == "$(id -un)" ]] || exit 1
evidence=$1
test -d "$evidence"
shift
host="$G/dd/Build/Products/Debug/CopyFrostUITestHost.app/Contents/MacOS/CopyFrostUITestHost"
test -x "$host"
if pgrep -x CopyFrost >/dev/null || pgrep -x CopyFrostUITestHost >/dev/null; then echo 'Existing session, not starting'; exit 75; fi
# A language and its region, such as "de de_DE", so that dates and numbers follow it too.
spoken=()
speak(){
  spoken=()
  [ -z "$1" ] || spoken=(-AppleLanguages "(${1% *})" -AppleLocale "${1#* }")
}
# "Paste into active app" is off in a new install. A paste round turns it on, so that every button says Paste.
pasting=()
[ -z "${COPYFROST_SHOT_PASTE:-}" ] || pasting=(--fixture-auto-paste)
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
# The motion pages are taller than the room above the Dock, so it hides while they are taken.
dock_was=
hide_dock(){
 [ -z "$dock_was" ] || return 0
 dock_was=$(defaults read com.apple.dock autohide 2>/dev/null || echo unset)
 defaults write com.apple.dock autohide -bool true
 killall Dock; sleep 3
}
restore_dock(){
 [ -n "$dock_was" ] || return 0
 case "$dock_was" in
   unset) defaults delete com.apple.dock autohide ;;
   1) defaults write com.apple.dock autohide -bool true ;;
   *) defaults write com.apple.dock autohide -bool false ;;
 esac
 killall Dock; dock_was=
}
trap 'finish_fixture; restore_dock' EXIT
# States that only a click or a key opens: the fixture presses its own controls.
open_state(){
  local steps= before=()
  local tour=('' 'Favorite filters' 'Favorite transforms' 'Save any record to a file' 'Choose your view' 'CopyFrost in Light and Dark')
  case "$1" in
    do-details) steps='wait:1500;press:preview.info;wait:1500;see:preview.info.done' ;;
    do-showdetails) steps='details;wait:1000;see:preview.info.done' ;;
    do-showdetailspeek) before=(--fixture-list-only --fixture-space-peek); steps='details;wait:1000;see:preview.info.done' ;;
    # The fifth row is the movie; its More button opens the menu, and the fourth entry is Save to File.
    # A key can get lost while the rows load, so the steps look for the movie before they go on.
    do-save) steps='wait:1500;key:down;key:down;key:down;key:down;wait:2500;see:preview.video.poster;menu:preview.more/4' ;;
    # The system save panel with its format row, opened from the export fixture.
    do-savepanel) before=(--paper-flow export); steps='menu:Save to File…' ;;
    # The pictures of the user guide: Swift code beside the list, Markdown in Space peek, the code card in the strip.
    do-pickcode) steps='key:down;key:down;key:down;key:down;key:down;wait:1500' ;;
    do-peekmarkdown) before=(--fixture-list-only --fixture-space-peek); steps='key:down;key:down;key:down;key:space;wait:1500' ;;
    do-stripcode) before=(--fixture-strip-count 15); steps='key:right;key:right;key:right;key:right;key:right;wait:1500' ;;
    # The open menus of the tutorial: the transforms of a text, and the activity sets.
    do-transforms) steps='wait:1500;click:preview.transform' ;;
    do-sets) steps='wait:1500;click:history.filterSet' ;;
    # The question after Replace item… in a review.
    do-replace) steps='wait:1000;press:transform.replace;wait:1000;see:transform.confirm' ;;
    do-delete) steps='press:history.row.delete' ;;
    do-protect) steps='press:Move to Secrets' ;;
    do-secretdelete) before=(--fixture-match secret); steps='press:history.row.delete' ;;
    do-discard) steps='wait:1500;type: more;press:preview.editor.cancel' ;;
    do-clearlogs) steps='press:logs.clear' ;;
    do-removefilter) steps='press:activity.filters.add;focus:filter.editor.name;type:Review;focus:filter.editor.value.0;type:note;press:filter.editor.run;wait:1500;press:filter.editor.save;wait:1000;focus:activity.filters.search;type:Review;wait:500;press:Edit Review;wait:1000;press:Remove filter…' ;;
    do-view) steps='press:history.viewOptions' ;;
    do-secret) before=(--fixture-match secret); steps='press:preview.info;wait:1500;see:preview.info.protected' ;;
    do-stripoptions) before=(--fixture-strip-count 15 --fixture-match oneRow); steps='press:Quick strip options' ;;
    do-menudelete) steps='press:menu.row.delete' ;;
    do-reveal) before=(--fixture-match secret); steps='press:Reveal…' ;;
    do-large) before=(--fixture-large-history); steps='wait:2000' ;;
    do-largereview) before=(--fixture-large-history); steps='wait:2000;press:cleanup.review' ;;
    do-largedone) before=(--fixture-large-history); steps='wait:2000;press:cleanup.review;press:cleanup.delete;wait:5000' ;;
    do-wild) steps='wait:6000;focus:cleanup.search;type:*review*' ;;
    do-none) steps='wait:6000;focus:cleanup.search;type:zzz' ;;
    do-all) steps='wait:6000;toggle:Include pinned items;wait:3000;press:cleanup.selectAll;wait:1000;press:cleanup.review' ;;
    do-review) steps='press:cleanup.review' ;;
    do-done) steps='press:cleanup.review;press:cleanup.delete' ;;
    # An empty "type:" leaves the focus on the first field, as the design shows it.
    do-feedback) before=(--paper-flow support); steps='press:Send Feedback…;type:' ;;
    do-bug) before=(--paper-flow support); steps='press:Report a Bug…;type:' ;;
    do-feature) before=(--paper-flow support); steps='press:Suggest a Feature…;type:' ;;
    do-feedbackreview|do-feedbackdone|do-feedbackdiscard)
      before=(--paper-flow support); steps='press:Send Feedback…;type:Row spacing;key:tab;type:The rows are easy to read.'
      case "$1" in
        *discard) steps+=';key:escape' ;;
        *done) steps+=';press:Review…;press:Copy' ;;
        *) steps+=';press:Review…' ;;
      esac ;;
    do-bugproblem) before=(--paper-flow support); steps='press:Report a Bug…;type:;press:Review…' ;;
    do-bugreview) before=(--paper-flow support)
      steps='press:Report a Bug…;type:Preview stays empty;key:tab;type:Open a preview;key:tab;type:An image;key:tab;type:Nothing'
      steps+=';toggle:support.logs;wait:1000;press:Review…' ;;
    do-soon) before=(--paper-flow support); steps='press:Getting Started' ;;
    do-tour[1-5]) before=(--paper-flow tour); steps="press:${tour[${1#do-tour}]}" ;;
    do-licenses) steps='press:Acknowledgements' ;;
    do-search) steps='press:Find in Settings;type:lock' ;;
    do-searchwild) steps='press:Find in Settings;type:*lock*' ;;
    do-steps) steps='press:New transform…' ;;
    do-code) steps='press:New transform…;press:Code' ;;
    do-newfilter) steps='press:New filter…' ;;
    do-filtercode) steps='press:New filter…;press:Code' ;;
    # The end of the same sheets. A low guest screen cuts them off.
    do-filtertest) steps='press:New filter…;press:Run test' ;;
    do-codetest) steps='press:New filter…;press:Code;press:Run test' ;;
    do-steplimits) steps='press:New transform…;press:Limits & errors' ;;
    do-steptest) steps='press:New transform…;press:Run test;wait:2000' ;;
    *) exit 64 ;;
  esac
  flag=(${before[@]+"${before[@]}"} --fixture-steps "$steps")
}
failed=0
run_case(){
  local appearance=$1 scene=$2 variant=$3 offset=$4 language=$5
  local flag=()
  local opt=()
  local delay="4.25"
  # A language round takes a hundred scenes. Two equal pictures in a row still prove that each one has settled.
  [ ${#spoken[@]} -eq 0 ] || delay=2.25
  local name="$appearance-$scene-$variant${language:+-$language}"
  case "$appearance" in
    systemdark) appearance=dark; opt=(--fixture-system-theme);;
    systemlight) appearance=light; opt=(--fixture-system-theme);;
    light|dark) ;;
    *) exit 64;;
  esac
  # The same scene after Replace item… in JSON pretty-print
  case "$variant" in tidy-*) variant=${variant#tidy-}; opt+=(--fixture-tidy) ;; esac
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
    damaged) flag=(--fixture-damaged) ;;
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
    # The setup of somebody who picks Code and turns on Paste into active app in step 5.
    setupcode[1-5]) flag=(--paper-flow setup --paper-guide-step "${variant#setupcode}" --paper-guide-activity code) ;;
    setupcodepaste[5-7]) flag=(--paper-flow setup --paper-guide-step "${variant#setupcodepaste}" --paper-guide-activity code --paper-guide-paste --paper-guide-allowed) ;;
    sample-*) flag=(--fixture-sample "${variant#sample-}") ;;
    setupstrip) flag=(--paper-flow setup --paper-guide-step 4 --paper-guide-layout strip --paper-guide-rows 1) ;;
    setuprows) flag=(--paper-flow setup --paper-guide-step 4 --paper-guide-layout strip --paper-guide-rows 4) ;;
    setupcustom) flag=(--paper-flow setup --paper-guide-step 2 --paper-guide-custom-rule) ;;
    setuppaste) flag=(--paper-flow setup --paper-guide-step 5 --paper-guide-paste) ;;
    # The setup opened again by somebody who has Paste into active app on: its small preview says Paste, too.
    setuppaste[1-7]) flag=(--paper-flow setup --paper-guide-step "${variant#setuppaste}" --paper-guide-paste --paper-guide-allowed) ;;
    setuphidden) flag=(--paper-flow setup --paper-guide-step 2 --paper-guide-custom-rule --paper-guide-names-hidden) ;;
    setuppaused) flag=(--paper-flow setup --paper-guide-step 5 --paper-guide-paused) ;;
    setupreview) flag=(--paper-flow setup --paper-guide-step 7 --paper-guide-custom-rule --paper-guide-paused) ;;
    showtour) flag=(--paper-flow tour) ;;
    showcleanup) flag=(--paper-flow cleanup) ;;
    showsave) flag=(--paper-flow export) ;;
    saved) flag=(--paper-flow saved) ;;
    savedprotected) flag=(--paper-flow saved-protected) ;;
    settings[0-9]*|language) ;;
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
    paused) flag=(--fixture-paused) ;;
    do-*) open_state "$variant" ;;
    *) exit 64;;
  esac
  case "$scene" in history|peek|resize|strip|menu|proxies|notices|keyboard|empty|about|settings-general|settings-view|settings-capture|settings-cleanup|settings-security|settings-transforms|settings-keyboard|settings-permissions|settings-logs|settings-telemetry|settings-activities|settings-filters|filter-editor|markdown-editor|markdown-preview|code-preview|code-editor|text-editor|first-use|image-preview|image-compact|image-rich|video-preview|audio-preview|pdf-preview|media-strip|media-menu|proxy-history|color-preview|expiration|terminal-review|color-review|text-review|json-review|invalid-review|editable-file|link-preview|capture-menu) ;; *) exit 64;; esac
  case "$scene:$variant" in
    settings-general:settings0) opt+=(--fixture-part setup) ;;
    settings-general:settings1) opt+=(--fixture-part startup) ;;
    # The design chooses Deutsch. A German round needs another language, or nothing waits for a restart.
    settings-general:language) opt+=(--fixture-part startup --fixture-language "$([[ "${COPYFROST_SHOT_LANGUAGE:-}" == de* ]] && echo ja || echo de)") ;;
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
  # In another language the names for VoiceOver go into the .launch file too.
  if [ ${#spoken[@]} -gt 0 ]; then
    case "$variant" in
      do-save|do-savepanel) ;;
      do-*) flag[${#flag[@]}-1]+=';names' ;;
      *) flag+=(--fixture-steps names) ;;
    esac
  fi
  local win="" verify="" attempt matched=0 steps=0
  for word in ${flag[@]+"${flag[@]}"}; do
    if [[ "$word" = "--fixture-match" ]]; then matched=1;fi
    if [[ "$word" = "--fixture-steps" ]]; then steps=1;fi
  done
  local testline="" geometry="" wid="" after="" stable=0 frame expected=""
  # A popover opened by a step may reach past the strip.
  if [ "$scene" = media-strip ] && [[ "$variant" != do-* ]];then
    case "$variant" in
      two) expected=322 ;;
      three) expected=443 ;;
      four) expected=564 ;;
      # One card row, the gap and a Peek with a 218 pt poster, its caption, the size line and the actions.
      # The design's picture has no caption.
      strippeek) expected=494 ;;
      # One card row under the recording notice.
      masked) expected=242 ;;
      *) expected=174 ;;
    esac
  fi
  for attempt in 1 2 3; do
    if /usr/bin/pgrep -x CopyFrost >/dev/null || /usr/bin/pgrep -x CopyFrostUITestHost >/dev/null;then exit 75;fi
    COPYFROST_UI_GUEST="$TEST_RUNNER_COPYFROST_UI_GUEST" "$host" --debug-allow-screen-capture --fixture-gallery --fixture-design --fixture-scene "$scene" --fixture-appearance "$appearance" ${flag[@]+"${flag[@]}"} ${opt[@]+"${opt[@]}"} ${pasting[@]+"${pasting[@]}"} ${spoken[@]+"${spoken[@]}"} > "$evidence/$name.launch" 2>&1 &
    pid=$!
    for count in $(seq 1 84); do
      kill -0 "$pid" 2>/dev/null || break
      win=$("$G/window" "$pid") && break || true
      sleep .2
    done
    if [[ "$win" = covered* ]]; then
      finish_fixture
      echo "The app is $win. Answer the question in the test Mac first, then take the pictures again."
      exit 78
    fi
    testline="";geometry=""
    if [ "$steps" -eq 1 ]; then
      for check in $(seq 1 150); do
        if grep -Eq '^CN_(STEPS done|FIXTURE_MISMATCH)' "$evidence/$name.launch"|| ! kill -0 "$pid" 2>/dev/null;then break;fi
        sleep .1
      done
    fi
    if [[ "$variant" = do-* ]]; then sleep 1;fi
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
      if [ "$steps" -eq 1 ] && ! grep -q '^CN_STEPS done' "$evidence/$name.launch";then qualified=no;fi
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
          # The screen region, not the window alone: glass only takes the fixture's desktop color there.
          local x y w h
          read -r _ x y w h _ <<< "$verify"
          /usr/sbin/screencapture -x -R "$x,$y,$w,$h" "$evidence/$name.png" || break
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
    if grep -Eq '^CN_FIXTURE_MISMATCH (row|window|selection|loading|subject|step [0-9]+)$' "$evidence/$name.launch";then
      grep -E '^CN_FIXTURE_MISMATCH (row|window|selection|loading|subject|step [0-9]+)$' "$evidence/$name.launch"|head -1
    fi
    # One scene that never settles must not cost the rest of a queued job.
    # A step that finds no control finds none on a second launch either.
    if [ "$attempt" -eq 3 ] || grep -q '^CN_FIXTURE_MISMATCH step' "$evidence/$name.launch";then
      echo "No verified window for $name $verify"; cp "$evidence/$name.launch" "$evidence/$name.failed"; failed=1; return 0
    fi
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
 # The last two parts are only there for a scene in a language of its own, such as "de:de_DE".
 IFS=: read -r appearance scene variant offset language region <<< "$param"
 [[ "$scene" =~ ^[a-z-]+$ && "$variant" =~ ^[a-z0-9-]+$ && "$offset" =~ ^([0-9]+|n)$ ]]
 case "$variant" in motion-*) hide_dock ;; *) restore_dock ;; esac
 speak "${language:+$language $region}"
 [ -n "$language" ] || speak "${COPYFROST_SHOT_LANGUAGE:-}"
 run_case "$appearance" "$scene" "$variant" "$offset" "$language"
done
test -z "$pid"
if [ "$failed" -ne 0 ];then exit 74;fi
echo verified
