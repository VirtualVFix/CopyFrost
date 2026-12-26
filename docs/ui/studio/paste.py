# SPDX-License-Identifier: GPL-3.0-or-later
"""Copy by default. The person turns on automatic paste, and only then macOS asks. Support and the privacy policy are on GitHub."""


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
    edit("return 'Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V.';",
         "return 'CopyFrost presses ⌘V for you. macOS asks for Accessibility when you finish setup.';")
    edit("return 'Return to the previous app and paste automatically. Requires Accessibility access.'",
         "return 'CopyFrost presses ⌘V for you in the app you used last.'")
    edit("automaticDelivery(c)?'Paste into last app':", "automaticDelivery(c)?'Paste into active app':")
    edit("notice(S.paused?'Setup complete. Monitoring is still paused.':'Setup complete. New copies are saved automatically.')",
         "notice(S.paused?'Setup complete. Monitoring is still paused.':'Setup complete. New copies are saved automatically.');\n"
         " if(c.delivery==='paste'&&!c.access)modal('paste-access')")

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
    edit("const matrix=viewButtons.map(([id,n,s])=>`", "const matrix=viewButtons.map(row=>row[0]==='paste'&&!automaticDelivery(c)?['paste','Copy','copy']:row).map(([id,n,s])=>`")
    edit("[['button','Select only'],['click','Paste on click'],", "[['button','Select only'],['click',clickLabel(c)],")
    edit("setting('Paste on click','stripPaste'", "setting(clickLabel(c),'stripPaste'")
    edit("This turns off Paste on click.')", "This turns off '+clickLabel(c)+'.')")
    edit("row('Paste on click',toggle('Paste on click','pasteOnClick'", "row(clickLabel(c),toggle(clickLabel(c),'pasteOnClick'")
    edit("'Choose Paste button or Paste on click separately for History and the menu.'",
         "`Choose ${cfg().auto?'Paste button or Paste':'Copy button or Copy'} on click separately for History and the menu.`")
    edit('"strip-paste","Paste on click","Quick strip","card select only"', '"strip-paste","Paste on click","Quick strip","copy on click card select only"')

    edit("btn(`<b>${esc(title)}</b><small>${esc(titleTab(id))} · ", "btn(`<b>${esc(key==='strip-paste'?clickLabel(prefs()):title)}</b><small>${esc(titleTab(id))} · ")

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
