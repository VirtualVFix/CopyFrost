# SPDX-License-Identifier: GPL-3.0-or-later
"""Copy by default. The person turns on automatic paste, and only then macOS asks. Support and the privacy policy are on GitHub."""


ACCESS = ('<symbol id="i-access" viewBox="0 0 24 24"><circle cx="12" cy="12" r="8.7" fill="none" stroke="currentColor" stroke-width="1.6"/>'
          '<circle cx="12" cy="7.7" r="1.3" fill="currentColor"/><path d="M7.7 10.3l4.3.8 4.3-.8M12 11.1v2.7m0 0l-2 3.9m2-3.9l2 3.9" fill="none" '
          'stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></symbol>\n')


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("delivery:'paste',login:true,", "delivery:'copy',access:false,login:true,")
    edit("login:true, auto:true, access:true,", "login:true, auto:false, access:false,")

    # Setup: one switch with the words of Settings.
    edit("row('Use a saved item',select('How to use a saved item','wiz-delivery',[['paste','Paste into last app'],['copy','Copy to clipboard']],c.delivery),deliveryNote(c),'delivery-choice')",
         "setting('Paste into active app','delivery',c.delivery==='paste','wiz-toggle',deliveryNote(c))")
    # The choice stands first in the step, in its guide and before the limit on the Review page.
    group = "\n ${group('Using saved items',setting('Paste into active app','delivery',c.delivery==='paste','wiz-toggle',deliveryNote(c)))}"
    edit(group, "")
    edit("capture-grid\"><div>\n ${group('Clipboard',", "capture-grid\"><div>" + group + "\n ${group('Clipboard',")
    guide = "section('Using saved items',deliveryNote(c)+' You can change delivery later in General → Menu & paste.')"
    edit("+\n    " + guide, "")
    edit("body=section('What goes into History',", "body=" + guide + "+\n    section('What goes into History',")
    limit = "summaryLine('History limit',c.limit+' unpinned','wiz-step','4')+"
    edit(limit, "")
    edit("summaryLine('Lock with macOS',", limit + "summaryLine('Lock with macOS',")
    edit("case 'wiz-toggle':if(v==='pasteOnClick')",
         "case 'wiz-toggle':if(v==='delivery')draft.delivery=draft.delivery==='paste'?'copy':'paste';else if(v==='pasteOnClick')")
    edit("return 'Copy only. Switch to the destination app and press ⌘V.';",
         "return 'CopyFrost copies the item. You press ⌘V to paste it.';")
    # Finish and the note use one rule: a reopened setup asks only if it turned the switch on.
    edit("return 'Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V.';",
         "return asksForPaste(c)?'CopyFrost presses ⌘V for you. macOS asks for Accessibility when you finish setup.'"
         ":'Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V.';")
    edit("function deliveryNote(c){",
         "const asksForPaste=c=>c.delivery==='paste'&&!c.access&&(S.wiz?.initial||prefs().delivery!=='paste');\nfunction deliveryNote(c){")
    edit("return 'Return to the previous app and paste automatically. Requires Accessibility access.'",
         "return 'CopyFrost presses ⌘V for you in the app you used last.'")
    edit("automaticDelivery(c)?'Paste into last app':", "automaticDelivery(c)?'Paste into active app':")
    edit("Object.assign(S.prefs,clone(c));S.setup='done';",
         "const asksPaste=asksForPaste(c);\n"
         " Object.assign(S.prefs,clone(c));S.setup='done';")
    edit("notice(S.paused?'Setup complete. Monitoring is still paused.':'Setup complete. New copies are saved automatically.')",
         "notice(S.paused?'Setup complete. Monitoring is still paused.':'Setup complete. New copies are saved automatically.');\n"
         " if(asksPaste)modal('paste-access')")

    # Turning it on asks once. Nothing else in the app asks for Accessibility.
    edit("if(t.dataset.radio==='delivery'){cfg().auto=t.value==='auto';render();return;}",
         "if(t.dataset.radio==='delivery'){cfg().auto=t.value==='auto';if(cfg().auto&&!cfg().access)return present('permission',{key:'access',request:true},t);render();return;}")
    edit("    if(key==='usage'){\n      if(!studioEnabled('telemetry'))return;",
         "    if(key==='auto'&&!c.auto&&!c.access){c.auto=true;render();return present('permission',{key:'access',request:true});}\n"
         "    if(key==='usage'){\n      if(!studioEnabled('telemetry'))return;")
    edit("c.auto=p.delivery==='paste';", "c.auto=p.delivery==='paste';c.access=!!p.access;")
    edit("  case 'confirm-setup':return confirmSetupChanges();",
         "  case 'confirm-setup':return confirmSetupChanges();\n"
         "  case 'paste-access':return confirmation('CopyFrost would like to control this computer using accessibility features.',"
         "'It needs this to press ⌘V for you. Until you allow it in System Settings, press ⌘V yourself.','paste-access-ok','','Allow',false,\n"
         "   {extra:'<p class=\"note\">In the app macOS shows its own request. This example only simulates your answer.</p>'});")
    edit("  case 'pref-layout':setLayout(p,v);render(true);break;",
         "  case 'paste-access-ok':p.access=true;cancelModal();render(true);break;\n"
         "  case 'pref-layout':setLayout(p,v);render(true);break;")
    edit("chip(cfg().access?'Allowed':'Not granted',cfg().access?'cr-green':'cr-warning')",
         "chip(cfg().access?'Allowed':cfg().auto?'Not granted':'Not needed',cfg().access?'cr-green':cfg().auto?'cr-warning':'cr-quiet')")
    edit("'Enables automatic paste into the intended application.'",
         "cfg().auto?'Lets CopyFrost press ⌘V in the app you used last. Until you allow it, press ⌘V yourself.':'Only Paste into active app needs it. macOS asks when you turn that on.'")
    edit("'Send all Paste actions to the previous app with Accessibility. Choose which rows paste on click in View.'",
         "'Off by default. CopyFrost presses ⌘V for you and needs Accessibility. Choose which rows paste on click in View.'")

    edit("'Request '+label,cfg()[key]?' disabled':'')", "'Request '+label,cfg()[key]||(key==='access'&&!cfg().auto)?' disabled':'')")

    # Paste is on and macOS has not allowed it: the footer ends with what is missing, as text or as an icon.
    folder = '<symbol id="i-folder"'
    assert folder in source
    source = source.replace(folder, ACCESS + folder)
    edit("function historyStatus(c,rows){",
         "const pasteHint=c=>canPaste()&&c.delivery==='paste'&&!automaticDelivery(c)?"
         "`<span class=\"paste-hint\" role=\"img\" aria-label=\"${allowPaste}\" title=\"${allowPaste}\">${icon('access')}<span>${allowPaste}</span></span>`:'';\n"
         "const allowPaste='Allow Accessibility to paste';\n"
         "function historyStatus(c,rows){\n"
         " return historyKeys(c,rows).replace('</footer>',pasteHint(c)+'</footer>')\n"
         "}\n"
         "function historyKeys(c,rows){")

    # The return arrow belongs to Paste. Without automatic paste every menu shows the copy icon.
    source = source.replace("command('return',delivery,'paste',", "command(deliveryIcon(),delivery,'paste',")
    edit("mi('return',cfg().auto&&cfg().access?'Paste':'Copy',", "mi(cfg().auto&&cfg().access?'return':'copy',cfg().auto&&cfg().access?'Paste':'Copy',")
    edit("${row.bad?'':mi('return',paste,'paste',", "${row.bad?'':mi(copy?'copy':'return',paste,'paste',")

    # The choice to use an item with a click is named after what the click does, as in the app.
    edit("const deliveryLabel=c=>automaticDelivery(c)?'Paste':'Copy';",
         "const deliveryLabel=c=>automaticDelivery(c)?'Paste':'Copy';\nconst clickLabel=c=>deliveryLabel(c)+' on click';")
    edit("${icon('return')}<span>Paste on click</span>${grow}${toggle('Paste on click',strip?",
         "${icon(automaticDelivery(c)?'return':'copy')}<span>${clickLabel(c)}</span>${grow}${toggle(clickLabel(c),strip?")
    edit("command('return','Paste on click','strip-click'", "command(deliveryIcon(),clickLabel(c),'strip-click'")
    edit("[['button','Paste button'],['click','Paste on click']]", "[['button',deliveryLabel(c)+' button'],['click',clickLabel(c)]]")
    edit("const viewButtons=[", "const shownButtons=c=>viewButtons.map(row=>row[0]==='paste'&&!automaticDelivery(c)?['paste','Copy','copy']:row);\nconst viewButtons=[")
    edit("const matrix=viewButtons.map(", "const matrix=shownButtons(c).map(")
    edit("const buttons=viewButtons.map(", "const buttons=shownButtons(c).map(")
    edit("ib('return','paste',proxyUnavailable(row)", "ib(pasteLabel==='Paste'?'return':'copy','paste',proxyUnavailable(row)")
    edit("[['button','Select only'],['click','Paste on click'],", "[['button','Select only'],['click',clickLabel(c)],")
    edit("setting('Paste on click','stripPaste'", "setting(clickLabel(c),'stripPaste'")
    edit("This turns off Paste on click.')", "This turns off '+clickLabel(c)+'.')")
    edit("row('Paste on click',toggle('Paste on click','pasteOnClick'", "row(clickLabel(c),toggle(clickLabel(c),'pasteOnClick'")
    edit("'Choose Paste button or Paste on click separately for History and the menu.'",
         "`Choose ${cfg().auto?'Paste button or Paste':'Copy button or Copy'} on click separately for History and the menu.`")
    edit('"strip-paste","Paste on click","Quick strip","card select only"', '"strip-paste","Paste on click","Quick strip","copy on click card select only"')

    edit("btn(`<b>${esc(title)}</b><small>${esc(titleTab(id))} · ", "btn(`<b>${esc(key==='strip-paste'?clickLabel(prefs()):title)}</b><small>${esc(titleTab(id))} · ")

    # The names of shortcuts and settings follow delivery as well.
    edit("const deliveryIcon=", "const deliveryWords=text=>automaticDelivery(prefs())?text:text.replace(/^Paste/,'Copy').replace(/^Numbered paste/,'Numbered copy');\nconst deliveryIcon=")
    source = source.replace("'Numbered paste shortcuts')", "deliveryWords('Numbered paste shortcuts'))")
    edit("masked?'Paste unavailable while masked':", "masked?deliveryLabel(c)+' unavailable while masked':")
    edit("function keyRow([id,label]){", "function keyRow([id,name]){\n    const label=deliveryWords(name);")
    edit("keyDefinitions.find(([k])=>k===id)?.[1]||'Shortcut'", "deliveryWords(keyDefinitions.find(([k])=>k===id)?.[1]||'Shortcut')")
    edit("return 'Already used by “'+title+'”.';", "return 'Already used by “'+deliveryWords(title)+'”.';")
    edit("group('Numbered paste',", "group(deliveryWords('Numbered paste'),")
    edit("bare 1–9 also paste. Plain", "bare 1–9 also '+deliveryLabel(prefs()).toLowerCase()+'. Plain")
    edit("['Global shortcuts','Numbered paste']", "['Global shortcuts','Numbered paste','Numbered copy']")
    edit("approved.focusGroup('Numbered paste')", "approved.focusGroup(deliveryWords('Numbered paste'))")
    edit("desc='Paste numbered clips with '", "desc=deliveryWords('Paste numbered clips with ')")
    edit("'A rule previews the result on Paste. A manual", "'A rule previews the result on '+deliveryLabel(prefs())+'. A manual")
    edit("rowButtonNames.map(([key,label])=>'<tr>", "rowButtonNames.map(([key,name])=>[key,deliveryWords(name)]).map(([key,label])=>'<tr>")
    edit("Paste on click hides Paste. Control", "'+clickLabel(prefs())+' hides '+deliveryLabel(prefs())+'. Control")
    pick = "['Paste button','Paste on click'])"
    assert source.count(pick) == 3
    source = source.replace(pick, pick+".replace(/>Paste (button|on click)</g,(_,way)=>'>'+deliveryWords('Paste '+way)+'<')")
    edit("'Paste button lets you select a row first. Paste on click hides the button and pastes immediately. Pins",
         "deliveryWords('Paste button')+' lets you select a row first. '+clickLabel(prefs())+' hides the button and '+(automaticDelivery(prefs())?'pastes':'copies')+' immediately. Pins")
    edit("key==='strip-paste'?clickLabel(prefs()):title", "key==='strip-paste'?clickLabel(prefs()):deliveryWords(title)")
    edit("<small>${esc(titleTab(id))} · ${esc(group)}</small>", "<small>${esc(titleTab(id))} · ${esc(deliveryWords(group))}</small>")

    # A build without COPYFROST_AUTO_PASTE only copies. It has no switch, no Accessibility row and no Paste command.
    edit(group, "\n ${canPaste()?group('Using saved items',setting('Paste into active app','delivery',c.delivery==='paste','wiz-toggle',deliveryNote(c))):''}")
    edit("body=" + guide + "+", "body=(canPaste()?" + guide + ":'')+")
    edit("summaryLine('Using saved items',automatic", "(!canPaste()?'':summaryLine('Using saved items',automatic")
    edit("'Copy until allowed':'Copy for ⌘V','wiz-step','4')+", "'Copy until allowed':'Copy for ⌘V','wiz-step','4'))+")
    edit("const wizardNames=", "const stepName=i=>i===4&&!canPaste()?'Capture':wizardNames[i];\nconst wizardNames=")
    edit("${wizardNames[S.step]} · Step", "${stepName(S.step)} · Step")
    edit("'Current step, ':'Go to ')+wizardNames[i]", "'Current step, ':'Go to ')+stepName(i)")
    edit("'How it works · '+wizardNames[S.step]", "'How it works · '+stepName(S.step)")
    edit("  ['Clipboard capture and paste','Choose which media to keep and how to paste saved items.'],",
         "  canPaste()?['Clipboard capture and paste','Choose which media to keep and how to paste saved items.']:['Clipboard capture','Choose which media to keep.'],")

    edit("group('After pasting',setting(", "(!canPaste()?'':group('After pasting',setting(")
    edit("Pins keep their positions and deadlines.'))+", "Pins keep their positions and deadlines.')))+")
    edit("choose('delivery','auto',cfg().auto,", "(!canPaste()?'':choose('delivery','auto',cfg().auto,")
    edit("'Copy to the clipboard','I’ll press ⌘V myself.')+", "'Copy to the clipboard','I’ll press ⌘V myself.'))+")
    edit("      line('Accessibility '+chip(", "      (!canPaste()?'':line('Accessibility '+chip(")
    edit("macOS asks when you turn that on.')+", "macOS asks when you turn that on.'))+")
    edit("group('Managed by CopyFrost',setting('auto',", "group('Managed by CopyFrost',(!canPaste()?'':setting('auto',")
    edit("Choose which rows paste on click in View.')+", "Choose which rows paste on click in View.'))+")
    edit("settingTerms.filter(entry=>settingShown(entry[0])&&",
         "settingTerms.filter(entry=>settingShown(entry[0])&&(canPaste()||!['promote','delivery','accessibility','paste'].includes(entry[1]))&&")
    edit("'Only the item you choose is shown. Paste and delete", "'Only the item you choose is shown. '+(canPaste()?'Paste':'Copy')+' and delete")

    edit("const examples = cfActions.map(", "const examples = shownActions().map(")
    edit("const rows = cfActions.map(", "const rows = shownActions().map(")
    edit("  const cfActions = Object.keys(cfHints);", "  const cfActions = Object.keys(cfHints);\n  const shownActions = () => cfActions.filter(id => id !== 'paste' || canPaste());")
    source = source.replace("'Copy Without Pasting'", "canPaste()?'Copy Without Pasting':'Copy'")
    source = source.replace("'Paste or copy keeps the original.", "(canPaste()?'Paste or copy':'Copying')+' keeps the original.")
    edit("segments=settingsParts[key].map(([value,label])=>[value,label]);",
         "segments=settingsParts[key].map(([value,label])=>[value,value==='delivery'&&!canPaste()?'Menu':label]);")
    edit('"Row actions","paste button select row"]', '"Row actions","paste button select row copy on click"]')
    edit('"Numbered paste","paste items 1–9 as text', '"Numbered paste","paste copy items 1–9 as text')
    edit("list.filter(([,id])=>approved.entries.has(id))", "list.filter(([,id])=>approved.entries.has(id)&&sceneAvailable('match-'+id))")

    # Samples that show automatic paste turn it on themselves.
    edit("case 'click-history':c.historyAction=", "case 'click-history':c.auto=c.access=true;c.historyAction=")
    edit("case 'click-menu':c.menuAction=", "case 'click-menu':c.auto=c.access=true;c.menuAction=")
    edit("case 'paste-refresh':case 'pasted':{", "case 'paste-refresh':case 'pasted':{\n        c.auto=c.access=true;")
    edit("case 'manual-copy':c.access=false;break;", "case 'manual-copy':c.auto=true;break;")
    edit("S.step=4;S.wiz.config.delivery='copy'}", "S.step=4;S.wiz.config.delivery='paste'}")
    edit("['setup-delivery','Capture · Save and copy for ⌘V',", "['setup-delivery','Capture · Paste into active app',")

    # The App Store asks for a privacy policy that people can open from the app.
    edit('<a class="btn" href="https://github.com/VirtualVFix/CopyFrost" ', '<a class="btn" href="${projectPage}" ')
    edit("${dot}${link('Acknowledgements','licenses','copy')}</div>", "${dot}${link('Acknowledgements','licenses','copy')}${dot}${link('Privacy Policy','help-action','privacy')}</div>")
    return source
