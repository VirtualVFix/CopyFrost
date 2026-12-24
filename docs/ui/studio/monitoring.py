# SPDX-License-Identifier: GPL-3.0-or-later
"""Saving starts when the first setup is finished or skipped. Pause is independent of setup."""


def apply(source, replace):
    # Keep translation lookup keys intact so rewritten strings fall back to English.
    start = source.index('const setupTranslations={')
    catalog = source[start:source.index('function setupText(source)', start)]
    source = replace(source, catalog, '/* setup translations */')
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    def line(prefix, new):
        old = next(row for row in source.splitlines() if row.startswith(prefix))
        edit(old, new)

    edit("capture:false,media:true", "media:true")
    edit("'Choose one or more activities for suggested shortcuts, or continue with Basic.'",
         "w.initial?'Choose activities for suggested shortcuts or skip setup to use Basic. CopyFrost starts saving new copies when you finish or skip.':'Choose activities for suggested shortcuts. Your current settings stay in place until you apply changes.'")
    edit("Saving is off by default. Turn it on to reuse an earlier copy after you’ve copied something else.",
         "Choose which media to keep and how to paste saved items.")
    line("   setting('Save new copies to History'", "")
    line("  group('Clipboard',setting('Save new copies to History'", "")
    edit("Save pictures and video clips when saving is on.", "Keep pictures and video clips you copy.")
    edit("Save songs and voice notes when saving is on.", "Keep songs and voice notes you copy.")
    edit("summaryLine('Save new copies',c.capture?'On':'Off','wiz-step','4')+", "")
    line(' <p class="note finish-guide">${c.capture?', """ <p class="note finish-guide">${S.paused?'Monitoring will stay paused. Choose Resume in the menu bar when you’re ready.':w.initial?'CopyFrost starts saving new copies when you finish. Choose Pause in the menu bar to take a break.':'CopyFrost saves new copies automatically. Choose Pause in the menu bar to take a break.'}</p>""")
    line(" notice('Setup complete in this preview.", " notice(S.paused?'Setup complete. Monitoring is still paused.':'Setup complete. New copies are saved automatically.')")
    line(" notice('Basic is active.", " notice(S.paused?'Basic is active. Monitoring is still paused.':'Basic is active. New copies are saved automatically.')")
    # Illustrate eligibility without implying that setup can change a running pause.
    line("  const badge=eligible?", "  const badge=eligible?'Included':'Skipped';")
    edit("tag(badge,eligible&&c.capture?", "tag(badge,eligible?")
    line(" const message=captureOnly?alertBox(", """ const message=captureOnly?alertBox(S.paused?'Monitoring paused':'Automatic history',S.paused?'Resume from the menu bar to save new copies.':(w.initial?'CopyFrost starts saving when you finish or skip setup. ':'')+'Choose Pause in the menu bar to stop saving new copies. Your History stays available.','','clipboard'):""")
    line(" const status=captureOnly?", """ const status=captureOnly?`${icon('clipboard')}<strong>Sample copies</strong>${grow}${c.limit} unpinned + pins`:""")
    line("   body=section('What goes into History'", """   body=section('What goes into History',(w.initial?'Nothing is saved until you finish or skip setup. After that, ':'')+'CopyFrost saves eligible new copies on this Mac while it runs. Choose Pause in the menu bar to skip new copies and keep using History. Resume saves only future copies. Quit closes CopyFrost.')+""")
    line("    example('Example · Copying a meeting link'", """    example('Example · Copying a meeting link','If you copy a link while monitoring is paused, it stays on the macOS clipboard until replaced. Resuming does not add it to History.')+""")
    edit('The image, video and audio choices apply only when saving is on.', 'Media choices apply to future copies.')
    line("    example(w.initial?'Finish setup'", """    example(w.initial?'Finish setup':'Apply changes','Your preferences take effect together. Applying them never ends a pause.')+""")
    edit("Keep Basic with saving off.", "Use Basic and start saving new copies.")
    edit("Skip setup leaves saving off on a new installation.", "Skip setup uses Basic and starts saving new copies.")
    edit("Turn on Save new copies to History to keep future copies on this Mac.", "New copies are saved automatically on this Mac.")
    edit("S.wiz.config.capture=true;", "")
    edit("   if(S.step>=4)S.wiz.config.capture=true", "")
    edit("const pause=!c.capture?'Enable capture':S.paused?'Resume capture':'Pause';", "const pause=S.paused?'Resume':'Pause';")
    edit("!c.capture?'Capture off':", "")
    edit("quick(!c.capture||S.paused?", "quick(S.paused?")
    edit("if(!p.capture){p.capture=true;S.paused=false}else S.paused=!S.paused;", "S.paused=!S.paused;")
    edit("    if(v==='capture')S.paused=false;", "")
    line("    if(v==='capture')notice(", "    break;")
    line("  :prefs().capture?", """  :S.paused?'Choose Resume in the menu bar to save new copies.':'Copy something to see it here. Pinned items stay until you unpin them.';""")
    edit("state.consent=p.capture;state.paused=!p.capture;", "state.consent=true;state.paused=!!S.paused;")
    edit("const p=prefs(),consent=p.capture;\n Object.assign(p,freshPrefs(),{capture:consent});", "const p=prefs();\n Object.assign(p,freshPrefs());")
    edit("Object.assign(c,{capture:!!source.consent,delivery:", "Object.assign(c,{delivery:")
    # The embedded reference cases have their own first-use menu and controls.
    edit("case 'first':s.consent=false;", "case 'first':s.consent=true;")
    edit("Only new copies made after Enable capture are saved.", "New copies are saved automatically. Pause from the menu bar.")
    edit("Enable capture from the menu bar.", "Pause or resume from the menu bar.")
    edit("!state.consent?firstUseCard():", "")
    edit("!state.consent?'Capture off':", "")
    edit("!state.consent||state.paused?'play':'pause',!state.consent?'Enable capture':state.paused?'Resume capture':'Pause capture',state.consent?'pause':'enable'", "state.paused?'play':'pause',state.paused?'Resume':'Pause','pause'")
    edit("state.consent?'Copy something to see it here. Pinned items stay until you unpin them.':'Enable capture to save new copies on this Mac.'", "'Copy something to see it here. Pinned items stay until you unpin them.'")
    line("    if(!state.consent)return banner('Capture is off'", "")
    for start, end in [("  function firstUseCard() {", "  function noticeCard() {"),
                       ("    if(name==='enable'){", "    if(name==='pause'){")]:
        edit(source[source.index(start):source.index(end, source.index(start))], "")
    return replace(source, '/* setup translations */', catalog)
