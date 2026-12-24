#!/usr/bin/env python3
# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compose the current offline prototype from the frozen, full Paper Nest design and reviewed additions."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re

UI = Path(__file__).resolve().parent
MODULES = UI / "frost"
SOURCE = UI / "activities-2026-12-23.html"
SOURCE_HASH = "4d38cb5328128a4216da3ec40c805f07e07b1c94741cf5af3c163f60f2c5eef0"
ASSETS = '<script id="assets" type="application/json">'
JS_START = '\n<script>\n(() => {\n"use strict";\n'


def source(name):
    path = MODULES / name
    assert path.is_file() and path.resolve() == path
    return path.read_text(encoding="utf-8").strip()


def png(folder, name):
    path = folder / name
    assert path.resolve() == path
    data = path.read_bytes()
    assert data.startswith(b"\x89PNG\r\n\x1a\n")
    return "data:image/png;base64," + base64.b64encode(data).decode("ascii")


def once(body, before, after):
    if body.count(before) != 1:
        raise ValueError(f"Expected one occurrence of {before[:76]!r}, found {body.count(before)}")
    return body.replace(before, after)


def branded(text):
    # Only the two display regions of this pinned document are processed. Keep the eight
    # actual repository destinations, the license payloads, and all state and route keys.
    def name(match):
        if text.endswith("github.com/VirtualVFix/", 0, match.start()):
            return match.group()
        return "CopyFrost"
    return re.sub("CopyNest", name, text)


def interface(shell, body):
    # The body begins with the original GPL and two MIT license texts.
    head, rest = body.split("const notices=", 1)
    _, end = json.JSONDecoder().raw_decode(rest)
    notices, controls = rest[:end], rest[end:]
    assert controls.count("github.com/VirtualVFix/CopyNest") == 8
    controls = branded(controls)
    assert controls.count("CopyNest") == 8
    shell = branded(shell)
    shell = shell.replace("Paper Nest dark colors", "the System dark colors")
    shell = shell.replace("dark mode keeps Paper Nest", "dark mode keeps the System colors")
    shell = shell.replace("Paper Nest keeps", "CopyFrost keeps")
    shell = once(shell, "\n</style>\n</head>", "\n" + source("symbols.css") + "\n" +
                 source("product.css") + "\n</style>\n</head>")
    body = head + "const notices=" + notices + controls
    body = once(body, JS_START, JS_START + source("symbols.js") + "\n" + source("product.js") + "\n")
    # The transform fixtures display both the encoded bytes and the decoded sample.
    body = body.replace("Q29weU5lc3Q=", "Q29weUZyb3N0")
    # Selected artwork, About and licenses. No brand art is added to the History toolbar.
    body = body.replace("Paper Nest in Light and Dark", "CopyFrost in Light and Dark")
    body = body.replace("Currently using Paper Nest dark colors.", "Currently using the System dark colors.")
    body = body.replace("Paper Nest", "Ice Fold").replace("paper-nest-${t}.png", "ice-fold-${t}.png")
    body = body.replace("Preview only · AppIcon unchanged", "Finder uses Ice Fold Light")
    body = body.replace("System icon selection and signing remain future native checks.",
                        "The app follows the icon preference. Finder uses the packaged light artwork.")
    body = body.replace("The installed icon stays unchanged.", "The local preview leaves Finder and the Dock alone.")
    body = body.replace("Native reference from the previous Swift review.", "Synthetic native reference. See the date in the gallery.")
    body = body.replace("Interactive design for approval. Data is fictional.", "Interactive design with sample data.")
    body = body.replace("A private clipboard history for your Mac.", "Private clipboard history for your Mac.")
    body = body.replace("After a successful paste, restart the saved lifetime", "After CopyFrost sends the Paste command, restart the saved lifetime")
    body = body.replace("History payloads are encrypted on this Mac. Keys are managed by Keychain.",
                        "Saved content is encrypted on this Mac. Keychain protects the encryption key.")
    body, count = re.subn(r'^ +<(?:small|p) class="(?:promise|cr-info-text)"><b>C</b>opy .+?rust</(?:small|p)>\n',
                          "", body, flags=re.MULTILINE)
    assert count == 2
    body = once(body, "<h1>CopyFrost</h1><small>Version 0.1.0 (build 1)</small>",
                '<div class="cf-version"><h1>CopyFrost</h1><small>Version 0.1.0 (build 1)</small></div>')
    body = once(body, "<h3>${selected[1]} · ${selected[2]}</h3>",
                "<h3>${selected[1]} · ${selected[2]}</h3>${selected[0]==='copy'?'<p>Copyright 2026 CopyNest contributors</p>':''}")
    body = once(body, "${artSamples()}\n <div class=\"dock-card card\">",
                "${artSamples()}${cfReviewLinks()}\n <div class=\"dock-card card\">")
    body = once(body, "${side&&rows.length?'<div class=\"divider\"",
                "${side?'<div class=\"divider\"")
    body = once(body, "+sidePreview(r,tools):''}</div>", "+(rows.length?sidePreview(r,tools):cfEmptyPreview()):''}</div>")
    body = once(body, "tone=appTone(appearance);", "tone=appTone(appearance);cfPaper(tone);")
    body = once(body, "btn(icon('clipboard'),'route','menu','mac-item menu-icon','CopyFrost menu')",
                "btn(cfMenuGlyph(),'route','menu','mac-item menu-icon','CopyFrost menu')")
    body = once(body, " menuPaste:false,inline:true,wrapFilters:false,",
                " menuSymbol:'fox',animateMenu:true,menuPaste:false,inline:true,wrapFilters:false,")
    body = once(body, "c.ttl.secret=p.secretTTL;c.updates=p.showNews;",
                "c.ttl.secret=p.secretTTL;c.updates=p.showNews;c.pulse=cfAnimations(p);")
    body = once(body, "p.delivery=c.auto?'paste':'copy';p.showNews=c.updates;",
                """p.delivery=c.auto?'paste':'copy';p.showNews=c.updates;p.animateMenu=c.pulse;
 const sample=$('#stage .cf-picker');if(sample)sample.dataset.cfEnabled=String(cfAnimations(p));""")
    # The original General page owns the category switches. Both picker instances use one renderer.
    body = once(body, "      line('Menu bar icon',btn(animationBadge(menuAnimations[0],false)+'Preview animations','open-animation','','cr-button cr-animation-sample'),'A green dot confirms a capture.'))+",
                "      '')+")
    body = once(body, " let bottom='';\n if(key==='security'", """ let bottom=key==='settings'&&part==='startup'?cfMenuGroup(prefs(),'general'):'';
 if(key==='security'""")
    body = once(body, "['startup','Startup & icons',['General']]", "['startup','Startup & icons',['General','Menu bar symbol']]")
    body = once(body, "  ['settings','guide','Set Up CopyFrost',", """  ['settings','symbol','Menu bar symbol','Menu bar symbol','fox paws clipboard icon preset preview animations'],
  ['settings','guide','Set Up CopyFrost',""")
    body = once(body, "  case 'capture-media':toggleMediaCapture();break;",
                """  case 'cf-close':case 'cf-open':case 'cf-choose':case 'cf-play':cfAct(b,a,v);break;
  case 'capture-media':toggleMediaCapture();break;""")
    body = once(body, " switch(m.name){\n  case 'step-help':",
                " switch(m.name){\n  case 'cf-preview':return cfPreviewMarkup(m);\n  case 'step-help':")
    body = once(body, " if(S.page==='setup')localizeSetup(target.firstElementChild);",
                " if(n==='cf-preview')cfPreviewReady(target,changed);\n else if(S.page==='setup')localizeSetup(target.firstElementChild);")
    body = once(body, "if(['life','cleanup-review','info'].includes(S.modal.name))cancelModal()",
                "if(['life','cleanup-review','info','cf-preview'].includes(S.modal.name))cancelModal()")
    body = once(body, "stage.innerHTML=activityPage();styleApp();bindSurfaces();",
                "stage.innerHTML=activityPage();styleApp();bindSurfaces();cfSymbols.bind(stage);")
    body = once(body, "${layoutChoices(c)}${layoutControls(c,'wiz')}${appearanceControl(c,'wiz-appearance')}",
                "${layoutChoices(c)}${cfMenuGroup(c,'setup')}${layoutControls(c,'wiz')}${appearanceControl(c,'wiz-appearance')}")
    body = once(body, "+summaryLine('Save new copies',c.capture?",
                """+'<span translate="no" lang="en">'+summaryLine('Menu bar symbol',cfSymbols.title(cfPreset(c)),'wiz-step','3')+'</span>'+summaryLine('Save new copies',c.capture?""")
    # Prefer changes made in live Settings after a skip. The other six steps keep their existing draft.
    body = once(body, "S.savedDraft=clone(S.wiz);S.savedDraft.initial=false;",
                "S.savedDraft=clone(S.wiz);S.savedDraft.symbolBaseline=cfPreset(prefs());S.savedDraft.initial=false;")
    body = once(body, "const previousAppearance=prefs().appearance;",
                "const previousAppearance=prefs().appearance,previousSymbol=cfPreset(prefs());")
    body = once(body, "S.prefs=freshPrefs();S.prefs.appearance=previousAppearance;",
                "S.prefs=freshPrefs();S.prefs.appearance=previousAppearance;S.prefs.menuSymbol=previousSymbol;")
    body = once(body, "const w=clone(S.savedDraft),initial=freshPrefs(),current=prefs();",
                """const w=clone(S.savedDraft),initial=freshPrefs(),current=prefs();initial.menuSymbol=w.symbolBaseline||'fox';
  w.config.icon=current.icon;w.config.animateMenu=cfAnimations(current);""")
    body = once(body, "Object.assign(p,freshPrefs(),{capture:consent});",
                "Object.assign(p,freshPrefs(),{capture:consent});cfSyncSavedSymbol(p.menuSymbol);")
    # The per-open authentication policy blocks previews without pausing the capture session.
    start = body.index("function restoredMenu(){")
    end = body.index("function openRowMenu(", start)
    menu = body[start:end].replace("S.locked", "limited")
    menu = once(menu, "const c=prefs(),recent=recentRows();",
                "const limited=S.locked||S.menuRestricted,c=prefs(),recent=limited?[]:recentRows();")
    menu = once(menu, "const state=limited?'Locked'", "const state=S.menuRestricted?'Menu previews locked':limited?'Locked'")
    menu = once(menu, "${limited?alertBox('History is locked'",
                """${S.menuRestricted?alertBox('Menu previews locked','Open History to authenticate and view saved items.',
  btn('Open History…','cf-history-gate'),'lock'):limited?alertBox('History is locked'""")
    menu = once(menu, "${menuSections()}", "${limited?'':menuSections()}")
    body = body[:start] + menu + body[end:]
    body = once(body, "case 'cf-close':case 'cf-open':", "case 'cf-history-gate':case 'cf-close':case 'cf-open':")
    # Preserve the original tilted outline, fill, trailing slot and stateful action label.
    body = once(body, "if(choices[id])actions.push(ib(s,action,r.id,title,'tiny '+cls,disabled(off)))",
                """if(choices[id])actions.push(ib(s,action,r.id,title,'tiny '+cls,disabled(off)+
     (action==='pin-row'?attrs('aria-pressed',!!r.pinned):'')))""")
    # Match the configured media types. Older profiles can still choose only images or only video.
    body = once(body, """function mediaSummary(c){
 const labels=[c.images?'Images and videos':'',c.audio?'Audio':'',c.watch?'Watched folders':''].filter(Boolean);""",
                """function clipboardKinds(c){
 const kinds=[c.images?'Images':'',(c.videos??c.images)?'video':'',c.audio?'audio':''].filter(Boolean);
 const result=kinds.length>1?kinds.slice(0,-1).join(', ')+' and '+kinds.at(-1):kinds[0]||'';
 return result?result[0].toUpperCase()+result.slice(1):''
}
function mediaSummary(c){
 const labels=[clipboardKinds(c),c.watch?'Watched folders':''].filter(Boolean);""")
    body = once(body, "included=[c.images||c.videos?'Images and videos':'',c.audio?'Audio':'',c.watch?'Watched folders':'']",
                "included=[clipboardKinds(c),c.watch?'Watched folders':'']")
    body = once(body, "const labels=[clipboardKinds(c),c.watch?'Watched folders':''].filter(Boolean);", """const labels=[clipboardKinds(c),watchedSources(c)].filter(Boolean);
 if(c.watch&&!canCaptureMedia(c))return watchedSources(c);""")
    body = once(body, "function mediaPreferencePanel(){", """
function watchedSources(c){
 if(!c.watch)return '';
 if(!c.folders?.length)return 'Watched folders (no folders selected)';
 return c.watchVideo===false?'Watched folders (images only)':'Watched folders'
}
function canCaptureMedia(c){return !!(clipboardKinds(c)||c.watch&&c.folders?.length)}
function mediaPreferencePanel(){""")
    body = once(body, "setting('Capture media','media',c.media&&!!(c.images||c.audio||c.watch),'capture-media','The menu switch turns your chosen sources on or off together. Your choices below are kept.')",
                """row('Capture media',toggle('Capture media','media',c.media&&canCaptureMedia(c),'capture-media',!canCaptureMedia(c)),
  canCaptureMedia(c)?'The menu switch turns your chosen sources on or off together. Your choices below are kept.':
   c.watch?'The menu switch opens Capture settings until you add a folder or choose a clipboard source.':'Choose a media source below to use this switch.')""")
    body = once(body, "c.media&&!!(c.images||c.audio||c.watch)", "c.media&&canCaptureMedia(c)")
    body = once(body, "if(!c.images&&!c.audio&&!c.watch){showPart('capture','media');", "if(!canCaptureMedia(c)){showPart('capture','media');")
    body = once(body, "included=[clipboardKinds(c),c.watch?'Watched folders':'']", "included=[clipboardKinds(c),watchedSources(c)]")
    body = once(body, "c.mediaEnabled!==false&&!!included", "c.mediaEnabled!==false&&canCaptureMedia(c)")
    body = once(body, "c.images=c.videos=p.images;c.audio=p.audio;c.auto=p.delivery==='paste';",
                "c.images=c.videos=p.images;c.audio=p.audio;c.auto=p.delivery==='paste';c.watch=!!p.watch;c.watchVideo=p.watchVideo??c.watch;c.folders=clone(p.folders||[]);")
    body = once(body, "p.watch=!!c.watch;p.ocr=!!c.ocr;", "p.watch=!!c.watch;p.watchVideo=!!c.watchVideo;p.folders=clone(c.folders||[]);p.ocr=!!c.ocr;")
    # Keep Return on the selected row. The displayed key is a hint, with no click or focus behavior.
    body = once(body, "btn(kbd(c.bindings?.paste||'↩')+deliveryLabel(c),'paste',selected.id,'strip-use','Use selected item')",
                """'<span class="strip-use">'+kbd(c.bindings?.paste||'↩')+deliveryLabel(c)+'</span>'""")
    body = once(body, "command('return','Paste on click','strip-click'",
                "command('return',deliveryLabel(c)+' on click','strip-click'")
    # Use the shipping test host's photo and file names on the current comparison routes.
    # The archived PNG and illustration examples stay available on the earlier pages.
    body = once(body, "const rows=source.items.map(matchedItem);", """const examples=source.items;
 if(['proxy-tracking','proxy-deleted','proxy-missing','proxy-filter'].includes(id)){
  for(const entry of examples.filter(item=>item.ref)){
   const missing=entry.id==='ref-file'?(id==='proxy-tracking'?'bin':id==='proxy-missing'?'unavailable':''):
    entry.id==='ref-image'&&id==='proxy-deleted'?'deleted':'';
   if(missing)entry.missing=missing;else delete entry.missing
  }
 }
 const rows=examples.map(matchedItem);""")
    body = once(body, "    if(row.image)return [['Dimensions'",
                "    if(row.image===1&&row.formats==='JPEG')return [['Dimensions','960 × 540 px'],['Color space','RGB']];\n    if(row.image)return [['Dimensions'")
    body = once(body, " if(raw.lifetime)r.lifeSetting={label:raw.lifetime};", """ if(raw.id==='photo' || raw.id==='ref-image'){
  Object.assign(r,{art:0,name:'Evening sail.jpg',ext:'jpg',dimensions:'960 × 540 px',
   formats:raw.ref?'File reference':'JPEG',size:raw.missing?'':'89 KB',
   details:raw.missing?[]:[['Dimensions','960 × 540 px'],['Color space','RGB']]});
  if(raw.ref)r.ref='~/Pictures/Evening sail.jpg'
 }
 if(raw.id==='ref-file'){
  Object.assign(r,{name:'Studio brief.pdf',ext:'pdf',ref:'~/Documents/Studio brief.pdf',size:''})
 }
 if(raw.id==='link')r.size='29 B';
 if(raw.id==='code')r.size='75 B';
 if(raw.id==='quote')r.size='65 B';
 if(raw.lifetime)r.lifeSetting={label:raw.lifetime};""")
    body = once(body, "[isRef(r)?'Original size':'Size',r.size],['Captured',",
                "[isRef(r)?'Original size':'Size',r.name==='Evening sail.jpg'&&r.size==='89 KB'?'89 KB (89,489 B)':r.size],['Captured',")
    body = once(body, "function imageArt(variant) {",
                """function imageArt(variant) {
    if(variant===1&&state?.pairedNotices)return `<img class="cr-art" width="960" height="540" src="${sourceFor('sample-photo')}" alt="Evening sail">`;""")
    body = once(body, "seedAlerts(s);s.scene=id==='alerts-menu'?'menu':'history';",
                """seedAlerts(s);s.scene=id==='alerts-menu'?'menu':'history';
        if(id==='alerts-history'||id==='alerts-menu'){
          s.alerts=s.alerts.filter(event=>['folder-access','image-limit'].includes(event.key));
          s.pairedNotices=true;
          const photo=s.items.find(row=>row.id==='photo');
          if(photo)Object.assign(photo,{file:'Evening sail.jpg',formats:'JPEG',bytes:'89 KB'});
          s.alerts[0].level='Error';
          s.alerts[1].times=1;
          s.alerts[1].body='An image exceeded the 10 MB limit.'
        }""")
    body = once(body, """const label=[errors?errors+(errors===1?' error':' errors'):'',warnings?warnings+(warnings===1?' warning':' warnings'):''].filter(Boolean).join(' · ');""",
                """const label=state.pairedNotices?
      [errors?errors+(errors===1?' needs attention':' need attention'):'',warnings?warnings+(warnings===1?' advisory':' advisories'):''].filter(Boolean).join(' · '):
      [errors?errors+(errors===1?' error':' errors'):'',warnings?warnings+(warnings===1?' warning':' warnings'):''].filter(Boolean).join(' · ');""")
    body = once(body, """<span class="cr-alert-icon">${icon('warn')}</span>""",
                """<span class="cr-alert-icon">${icon(state.pairedNotices?items[0].glyph:'warn')}</span>""")
    body = once(body, "root.dataset.embed=port?'prefs':'screen';",
                """root.dataset.embed=port?'prefs':'screen';
  root.toggleAttribute('data-notice-list',name==='alerts-history'&&!!S.alertCount);""")
    body = once(body, "if(name==='alerts-history'&&S.alertCount)example.alerts=",
                "if(name==='alerts-history'&&S.alertCount)example.settings.pane=false;\n    if(name==='alerts-history'&&S.alertCount)example.alerts=")
    shell = once(shell, "#swift-review .cr-list .cr-filters {flex-wrap:wrap;row-gap:5px}",
                 """#swift-review .cr-list .cr-filters {flex-wrap:wrap;row-gap:5px}
#swift-review[data-notice-list] .cr-list .cr-filters{flex-wrap:nowrap;overflow-x:auto;scrollbar-width:none}""")
    # Pair Quick strip with the same fourth item, position and caption as the native sample.
    body = once(body, "  const c=prefs(),strip=id==='strip-peek',automatic=id==='peek-click-copy';",
                """  if(id==='strip-peek'){
   matchedScene('strip');
   const caption='Evening sail over the bay.';
   Object.assign(getRow('photo'),{name:'Evening sail.jpg',ext:'jpg',source:'Screenshot',size:'89 KB',
     formats:'JPEG + Text',dimensions:'960 × 540 px',caption,text:caption,mixed:true})
  }
  const c=prefs(),strip=id==='strip-peek',automatic=id==='peek-click-copy';""")
    # Use the actual delivery verb for visible and spoken actions. Saved choices keep their keys.
    body = once(body, "<span>Paste on click</span>${grow}${toggle('Paste on click','pasteOnClick'",
                "<span>${deliveryLabel(c)} on click</span>${grow}${toggle(deliveryLabel(c)+' on click','pasteOnClick'")
    body = once(body, "[['button','Paste button'],['click','Paste on click']]",
                "[['button',key==='pasteOnClick'||!c.rowButtons.menu.paste?'Select on click':deliveryLabel(c)+' button'],['click',deliveryLabel(c)+' on click']]")
    body = once(body, "'Choose Paste button or Paste on click separately for History and the menu.'",
                "cfg().auto&&cfg().access?'Choose whether a click selects or pastes in History and Quick strip. Set the menu action separately.':'Choose whether a click selects or copies in History and Quick strip. Set the menu action separately.'")
    # Keep one explicit, unmodified copy route when normal delivery uses a source rule.
    body = once(body, "!restricted&&delivery==='Paste'&&command('copy','Copy without pasting','copy-item',r.id,'',missing)",
                "!restricted&&command('copy',delivery==='Paste'?'Copy without pasting':'Copy original','copy-item',r.id,'',missing)")
    body = once(body, "(!copy?mi('copy','Copy without pasting','copy',row.id):'')+rule",
                "mi('copy',copy?'Copy original':'Copy without pasting','copy',row.id)+rule")
    body = once(body, "const matrix=viewButtons.map(([id,n,s])=>",
                "const matrix=displayButtons(c).map(([id,n,s])=>")
    body = once(body, "const buttons=viewButtons.map(([id,title,s])=>",
                "const buttons=displayButtons(c).map(([id,title,s])=>")
    body = once(body, "function rowSettings(c){", """function displayButtons(c){
 return viewButtons.map(row=>row[0]==='paste'?[row[0],deliveryLabel(c),row[2]]:row)
}
function rowSettings(c){""")
    body = once(body, "'Paste on click follows your delivery choice. Arrow keys select without pasting. Masked items allow safe actions only.'",
                "deliveryLabel(c)+' on click follows your delivery choice. Arrow keys only select items. Masked items allow safe actions only.'")
    body = once(body, "setting('Paste on click','pasteOnClick',c.pasteOnClick",
                "setting(deliveryLabel(c)+' on click','pasteOnClick',c.pasteOnClick")
    body = once(body, "row('Paste on click',toggle('Paste on click','pasteOnClick'",
                "row(deliveryLabel(c)+' on click',toggle(deliveryLabel(c)+' on click','pasteOnClick'")
    body = once(body, "masked?'Paste unavailable while masked':deliveryLabel(c)",
                "masked?deliveryLabel(c)+' unavailable while masked':deliveryLabel(c)")
    body = once(body, "action,v,'command','',disabled(off))", "action,v,'command','',disabled(off)+(action==='copy-item'?attrs('title','Copy the original without applying source app rules or pasting.'):''))")
    body = once(body, "'key-hint numbered-help','Numbered paste shortcuts'", "'key-hint numbered-help',automaticDelivery(c)?'Numbered paste shortcuts':'Numbered copy shortcuts'")
    body = once(body, "const keyTitle=id=>keyDefinitions.find(([k])=>k===id)?.[1]||'Shortcut';",
                """const keyTitle=id=>{
    const label=keyDefinitions.find(([k])=>k===id)?.[1]||'Shortcut';
    return cfg().auto?label:label.replace(/^Paste /,'Copy ')
  };""")
    body = once(body, "function keyRow([id,label]){", "function keyRow([id]){const label=keyTitle(id);")
    body = once(body, "group('Numbered paste',keyDefinitions.slice", "group(cfg().auto?'Numbered paste':'Numbered copy',keyDefinitions.slice")
    body = once(body, "In Quick strip, bare 1–9 also paste. Plain digits", "In Quick strip, bare 1–9 also '+(cfg().auto?'paste':'copy')+'. Plain digits")
    body = once(body, "if(title)node.hidden=!sections.includes(title.textContent.trim());",
                "if(title)node.hidden=!sections.includes(title.textContent.trim().replace(/^Numbered copy$/,'Numbered paste'));")
    # Keep known metadata below recovery. A missing original has no location to reveal.
    body = once(body, "r.proxy&&!hidden?btn(icon('folder')+'Proxy'", "r.proxy&&!hidden&&!unavailable(r)?btn(icon('folder')+'Proxy'")
    # These are demo events in a local page. No commands are sent outside it.
    body = once(body, "notice((copy?'Copy':'Paste')+(plain?", "cfSignal(copy?'copy':'paste');notice((copy?'Copy':'Paste')+(plain?")
    body = once(body, "case 'copy-item':notice(", "case 'copy-item':cfSignal('copy');notice(")
    body = once(body, "case 'lock':lockExample();break;", "case 'lock':lockExample();cfSignal('lock');break;")
    body = once(body, "case 'unlock':S.locked=false;S.authenticated=false;S.revealed=false;render(true);break;",
                "case 'unlock':S.locked=false;S.authenticated=false;S.revealed=false;render(true);cfSignal('unlock');break;")
    body = once(body, "S.paused=!S.paused;\n   render(true);if(S.dbFull)",
                "S.paused=!S.paused;\n   render(true);cfSignal(S.paused?'pause':'resume');if(S.dbFull)")
    body = once(body, "getRow(v).pinned=!getRow(v).pinned;render(true);revealSelection();break;",
                "getRow(v).pinned=!getRow(v).pinned;render(true);cfSignal(getRow(v).pinned?'pin':'unpin');revealSelection();break;")
    body = once(body, "r.pinned=!r.pinned;render(true);revealSelection()",
                "r.pinned=!r.pinned;render(true);cfSignal(r.pinned?'pin':'unpin');revealSelection()")
    body = once(body, "cancelModal();render(true);notice('Removed from the sample list.",
                "cancelModal();render(true);cfSignal('delete');notice('Removed from the sample list.")
    # Retained workspaces have a separate shadow root. Share the real artwork and menu glyphs
    # without changing their form state, keyboard handling, or stable page keys.
    css = source("symbols.css").split(".cf-picker, .cf-preview, .cf-matrix")[0]
    css = css.replace("html[data-cf-tone=dark]", "#swift-review[data-appearance=dark]")
    css += "\n#swift-review .cr-app-icon{background:var(--cf-selected-mark) center/contain no-repeat;}\n"
    pos = shell.index("</style>", shell.index('<template id="interactive-surfaces">'))
    shell = shell[:pos] + css + shell[pos:]
    body = once(body, "  target.append(host);", """  target.append(host);
  root.style.setProperty('--cf-selected-mark','url("'+sourceFor(displayTone()+'-app-icon')+'")');""")
    start = body.index("  function iconImage(id){")
    end = body.index("  function motionLab(){", start)
    body = body[:start]+"""  function iconImage(id){
    const preset=cfPreset(prefs()),key=id==='again'?'capture':id;
    const mark=['mask','record','update','idle','permission','warning','lock','pause'].includes(key)
      ? cfSymbols.status(preset,key) : cfSymbols.glyph(preset,key,22,1);
    return '<span class="cr-sign" data-sign="'+esc(id)+'" aria-hidden="true">'+mark+'</span>';
  }
""" + body[end:]
    body = body.replace("The clipboard fills and a green dot pops for 350 ms. Every content type looks the same.",
                        "The copy mark lasts 350 ms. It does not disclose the type of content.")
    body = body.replace("A return arrow confirms a paste, then fades.", "A return arrow marks a Paste command.")
    body = body.replace("An amber pin appears briefly.", "A blue pin appears briefly.")
    body = body.replace("The other transitions are design previews.", "The other actions use the same local preview clock.")
    # Stable deep links and the earlier animation shortcut lead to the same current controls.
    body = once(body, "function setHash(id){", """function setHash(id){
 $('#desktop').dataset.cfView=id.startsWith('cf-')?id:'';""")
    body = once(body, "const mode=source.scene==='strip'?'strip':p.pane?'side':", """const mode=source.scene==='strip'?'strip':p.pane||id==='empty'?'side':""")
    body = once(body, "function navigate(id){", """function navigate(id){
 if(id?.startsWith('cf-')&&cfScene(id))return;
 S.motion=null;""")
    body = once(body, "function go(page,keep=false){", "function go(page,keep=false){\n S.motion=null;if(page!=='menu')S.menuRestricted=false;")
    body = once(body, "if(S.page==='icon')return paperReview();", "if(S.page==='icon')return S.motion?cfMotionCard():paperReview();")
    body = once(body, "function goFeature(id){", """function goFeature(id){
 if(id==='animation-hints')return cfScene('cf-general-'+cfPreset(prefs())+'-pin');
 if(id==='about')return go('about');""")
    body = once(body, "function designPair(id){", """function designPair(id){
 if(/^cf-(?:setup|general|motion|about|history|symbol-search|menu-auth)/.test(id))return 'frost/'+id;""")
    body = once(body, "const app=freshState();app.prefs.appearance=appearance;",
                "const app=freshState();app.prefs.appearance=appearance;app.prefs.menuSymbol=cfPreset(prefs());"
                "app.prefs.icon=prefs().icon;app.prefs.animateMenu=cfAnimations(prefs());")
    cards = json.loads(source("examples.json"))
    assert len(cards) == len({row[0] for row in cards}) == 28
    body = once(body, "const atlasEntries=[", "const atlasEntries=[..." +
                json.dumps(cards, ensure_ascii=False, separators=(",", ":")) + ",")
    body = once(body, "const atlasTabs=[['all','All proposals'],",
                "const atlasTabs=[['all','All examples'],['frost','CopyFrost'],")
    body = once(body, "paint=isNative?macTone():tone;", """paint=tone;
 const simulation=mode==='system'&&systemPreview!=='auto'?systemPreview:'';""")
    body = once(body, "const stamp=group+'|'+mode+'|'+paint;", "const stamp=group+'|'+mode+'|'+paint+'|'+simulation;")
    body = once(body, '/colors/layout-side">Compare app colors',
                """/colors/layout-side'+(simulation?'?system='+simulation:'')+'">Compare app colors""")
    body = once(body, '${key.slice(5)}" title="Open native comparison"',
                '''${key.slice(5)}${simulation?'/1/pair/'+simulation:''}" title="Open native comparison"''')
    body = once(body, "!isNative&&mode!=='system'&&A[", "mode!=='system'&&A[")
    body = body.replace("Earlier native samples", "Native app samples")
    body = body.replace("Earlier Swift captures.", "Swift captures from the CopyFrost guest.")
    body = body.replace("Native reference from the previous Swift review.", "Synthetic CopyFrost desktop sample.")
    body = body.replace("Synthetic native reference. See the date in the gallery.", "Synthetic CopyFrost desktop sample.")
    body = once(body, "const notes=[\n ['Full History',", """const notes=[
 ['CopyFrost','The app uses Ice Fold in Light and Dark. Paper Fox stays behind the content and yields to accessibility preferences.','cf-about'],
 ['Menu bar symbol','Choose Fox, Paws or Clipboard. Previewing a sample leaves capture, History and the live menu unchanged.','cf-general-fox'],
 ['Setup and Settings','Change the symbol in Layout. Finish applies the draft. Any later choice in Settings wins when you resume.','cf-setup-paws'],
 ['Motion','Compare all eleven activities at menu size and enlarged. The small example returns to rest. Lock and Pause stay visible while active.','cf-motion-clipboard'],
 ['Full History',""")
    # Keep the original Pinned heading, explanation and action above the tabs.
    # The Recipes pane already offers creation inside its own form.
    body = once(body, """const extra=key==='settings'?btn('About CopyFrost','route','about','btn small'):key==='transforms'?primary('New transform…','new-custom','transforms'):'';""",
                """const extra=key==='settings'?btn('About CopyFrost','route','about','btn small'):'';
 const create=key==='transforms'&&part!=='recipes'
   ?`<div class="line cf-transform-command">${grow}${btn(icon('plus')+' New transform…','new-custom','transforms','btn primary small')}</div>`:'';""")
    body = once(body, "return pageShell(key,titleTab(key),extra)+extraRows+inheritedControls(tab)+bottom",
                "return pageShell(key,titleTab(key),extra)+create+extraRows+inheritedControls(tab)+bottom")
    assert "<b>C</b>opy" not in body and "Paper Nest" not in body
    return shell, body


def index(name):
    page = (UI / name).read_text(encoding="utf-8")
    return json.JSONDecoder().raw_decode(page.split('<script id="index" type="application/json">')[1])[0]


def screens(media, original):
    """Reuse the verified gallery WebPs. Never substitute a different sample or appearance."""
    design = index("design-compare.html")
    app = index("compare.html")
    if (design.get("after") != "CopyFrost" or app.get("product") != "CopyFrost" or
            design.get("renderInput") != app.get("renderInput")):
        raise ValueError("Build the matched comparisons first or use --capture-source for a thumbnail-free pass.")
    rendered = {}
    manifest = {**design["packs"], **app["packs"]}

    def picture(asset):
        name, digest = asset
        if name not in rendered:
            metadata = manifest[name]
            path = UI / metadata["src"]
            assert path.resolve() == path and path.is_relative_to(UI) and not path.is_symlink()
            data = path.read_bytes()
            assert hashlib.sha256(data).hexdigest() == metadata["sha256"]
            prefix = 'window.copyNestFrames(' + json.dumps(name) + ','
            rendered[name] = json.JSONDecoder().raw_decode(data.decode("ascii").split(prefix, 1)[1])[0]
        return "data:image/webp;base64," + rendered[name][digest]

    def assign(key, record):
        for tone in ("light", "dark"):
            desktop = record["system" + tone.title()]
            media[tone + "-" + key] = picture(desktop)
            if desktop[1] != record[tone][1]:
                media["fixed-" + tone + "-" + key] = picture(record[tone])

    for key, frame in design["frames"].items():
        if key.startswith("now-"):
            assign(key[4:], frame)
        if frame["kind"] == "frost":
            assign(key, frame)
    direct = {v["id"]: v for v in app["entries"] if v["right"]}
    for key in original:
        if key.startswith("dark-base-"):
            subject = direct[key[len("dark-base-"):]]
            assign(key[5:], app["frames"][subject["right"][0]])


def compose(capture=False):
    original = SOURCE.read_bytes()
    if hashlib.sha256(original).hexdigest() != SOURCE_HASH:
        raise ValueError("Check updates to the archived prototype before rebuilding.")
    head, rest = original.decode().split(ASSETS)
    data, body = rest.split("</script>", 1)
    head, body = interface(head, body)
    original_media = json.loads(data)
    media = {"sample-photo": original_media["sample-photo"]}
    photo = UI.parents[1] / "UITestHost/Samples/EveningSail.jpg"
    expected_photo = "data:image/jpeg;base64," + base64.b64encode(photo.read_bytes()).decode("ascii")
    if media["sample-photo"] != expected_photo or len(photo.read_bytes()) != 89_489:
        raise ValueError("Check the verified evening photo and its details in both galleries.")
    for mode in ("light", "dark"):
        name = "IceFold" + mode.title()
        catalog = UI.parents[1] / "Sources/CopyNestApp/Resources/Assets.xcassets"
        media[mode + "-app-icon"] = png(catalog / (name + ".imageset"), name + ".png")
        media[mode + "-paper-fox"] = png(UI / "copyfrost", "folded-tail-" + mode + ".png")
    media["original-icon"] = png(UI / "copyfrost", "ice-fold-light.png")
    if not capture:
        screens(media, original_media)
    payload = ",\n".join(json.dumps(k) + ":" + json.dumps(v) for k, v in media.items())
    return (head + ASSETS + "{\n" + payload + "\n}</script>" + body).encode()


def board(name, folder=None):
    if name not in ("compare", "design-compare"):
        raise ValueError("Unknown board")
    if folder is None:
        payload = index(name + ".html")
    else:
        path = folder / (name + ".json")
        if not path.is_file() or path.is_symlink():
            raise ValueError("Expected the verified comparison index at " + str(path))
        payload = json.loads(path.read_bytes())
    if payload.get("schema") != 3 or (payload.get("after") or payload.get("product")) != "CopyFrost":
        raise ValueError("This index belongs to a different design generation.")
    directory = "design-frames" if name == "design-compare" else "native-frames"
    for pack, record in payload["packs"].items():
        if not re.fullmatch(r"[a-z0-9-]+", pack) or record["src"] not in (
                "design-frames/" + pack + ".js", "design-frames/frost/" + pack + ".js",
                directory + "/frost/" + pack + ".js"):
            raise ValueError("Unexpected screenshot path")
        path = UI / record["src"]
        if path.resolve() != path or hashlib.sha256(path.read_bytes()).hexdigest() != record["sha256"]:
            raise ValueError("Missing or altered screenshot collection " + pack)
    template = (MODULES / (name + ".template")).read_text(encoding="utf-8")
    fields = {
        "style": (MODULES / (name + ".css")).read_text(encoding="utf-8"),
        "script": (MODULES / (name + ".js")).read_text(encoding="utf-8"),
        "index": json.dumps(payload, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/"),
    }
    for key, value in fields.items():
        template = once(template, "{{" + key + "}}", value)
    return template.encode()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--boards", action="store_true", help="Refresh both comparison pages from their verified indexes")
    parser.add_argument("--indexes", type=Path, help="Local folder with compare.json and design-compare.json")
    parser.add_argument("--capture-source", action="store_true", help="Build just the interactive model for new captures")
    parser.add_argument("--gallery", action="store_true", help="Refresh the gallery from the two comparison indexes")
    parser.add_argument("--check", action="store_true", help="Compare the built page with the current source")
    args = parser.parse_args()
    if sum((args.capture_source, args.gallery, args.boards)) > 1 or (args.indexes and not args.boards):
        parser.error("Choose one output. --indexes requires --boards.")
    if args.boards:
        pages = {name + ".html": board(name, args.indexes) for name in ("design-compare", "compare")}
        for name, content in pages.items():
            path = UI / name
            if args.check:
                if content != path.read_bytes():
                    raise SystemExit("Regenerate " + name)
            else:
                path.write_bytes(content)
            print(name, len(content), hashlib.sha256(content).hexdigest())
        raise SystemExit(0)
    target = UI / "activities.html"
    if args.gallery:
        import runpy
        target = UI / "gallery.html"
        page = runpy.run_path(str(MODULES / "gallery.py"))["build"](UI)
    else:
        page = compose(args.capture_source)
    if args.check:
        if page != target.read_bytes():
            raise SystemExit("The current interactive design must be regenerated.")
    else:
        target.write_bytes(page)
    print(target.name, len(page), hashlib.sha256(page).hexdigest())
