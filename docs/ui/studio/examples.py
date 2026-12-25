# SPDX-License-Identifier: GPL-3.0-or-later
"""Bring sample records, hints and settings notes in line with decided rules and the native wording."""
import json

FILTER_NOTES = {
    'proxies': 'References to originals on disk',
    'text': 'Text records',
    'link': 'Web links',
    'image': 'Image records',
    'code': 'Source code',
    'data': 'Structured data',
    'secret': 'Protected records with concealed content',
    'personal': 'Records classified as personal information',
    'file': 'File records',
    'color': 'Color values',
    'video': 'Video clips',
    'audio': 'Audio clips, including music and recordings',
    'pinned': 'Records you pinned',
    'recent': 'Captured in the last 60 minutes',
    'missing': 'Originals marked unavailable, deleted or in the Bin',
    'media': 'Video and audio clips',
    'recordings': 'Videos with screen recording names or capture sources',
    'lossless': 'WAV, AIFF, FLAC or ALAC files',
    'subtitles': 'SubRip or WebVTT files and cues',
    'transcript': 'Speaker labels or timed transcript blocks',
    'timestamps': 'Time values in text or subtitle cues',
    'screenshot': 'Images with screenshot names or capture sources',
    'documents': 'PDFs, office files and text documents',
    'pdf': 'PDF data or files ending in .pdf',
    'word': 'Word, OpenDocument text, RTF or Pages files',
    'slides': 'Keynote, PowerPoint or OpenDocument slides',
    'sheets': 'Excel, Numbers, ODS or delimited tables',
    'notes': 'Writing from note or chat apps',
    'quotes': 'Quoted text or block quotes',
    'todo': 'TODO markers or unchecked boxes',
    'markdown': 'Markdown files, headings, lists, emphasis or fences',
    'prompt': 'Prompt or Instructions headings',
    'response': 'Text from assistant apps or marked as a reply',
    'fences': 'Fenced code snippets',
    'terminal': 'Text copied from a terminal app',
    'trace': 'Error messages or stack traces',
    'patch': 'Patch hunks or unified diffs',
    'json': 'Valid JSON objects or arrays',
    'tables': 'CSV or tab-separated rows',
    'yaml': 'YAML files or configuration blocks',
    'xml': 'XML files, declarations or structured tags',
    'svg': 'SVG files or markup',
    'hex': 'Three, six or eight hexadecimal color digits',
}


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    masked(edit)
    protected(edit)
    history(edit)
    strip(edit)
    settings(edit)
    # The set samples open History at the size the app gives a new window.
    edit("useSet(prefs(),p.id,'both');resetSelection(p.focus);S.mode='side';",
         "useSet(prefs(),p.id,'both');resetSelection(p.focus);S.mode='side';\n"
         "  S.geometry.frames.side={width:720,height:560,left:Math.max(0,(windowArea().width-720)/2),top:25};")
    # New installs start with CopyFrost at login. Reset keeps the choice the user made.
    edit("login:false, auto:true", "login:true, auto:true")
    edit("for(const key of ['access','clipboard','detection','nextCustom'])reset[key]=old[key];",
         "for(const key of ['access','clipboard','detection','nextCustom','login'])reset[key]=old[key];")
    edit("for(const key of ['access','clipboard','detection','nextCustom'])preserved[key]=oldLive[key];",
         "for(const key of ['access','clipboard','detection','nextCustom','login'])preserved[key]=oldLive[key];")
    return source


def masked(edit):
    # Closing the notice would finish setup and start saving.
    edit("+ib('x','dismiss-reminder','','Dismiss setup reminder'),'sparkle','reminder')",
         "+(S.setup==='pending'?'':ib('x','dismiss-reminder','','Dismiss setup reminder')),'sparkle','reminder')")
    # Times and counts can give the history away. So can the font of a code or data row.
    edit("""class="row-main" data-kind="${r.k}" aria-pressed""", """class="row-main" data-kind="${hidden?'hidden':r.k}" aria-pressed""")
    edit("""<span class="row-title ${r.k==='code'||r.k==='data'?'mono':''}">""", """<span class="row-title ${!hidden&&(r.k==='code'||r.k==='data')?'mono':''}">""")
    edit(" const detail=concealed?esc(itemTime(r)):r.protected?", " const detail=concealed?'':r.protected?")
    edit("<span class=\"menu-caption\"><b>${caption}</b><small>${detail}</small></span></button>\n  ${controlsForRow(r,'menu')}",
         "<span class=\"menu-caption\"><b>${caption}</b>${detail?`<small>${detail}</small>`:''}</span></button>\n  ${controlsForRow(r,'menu')}")
    edit("`<small>${esc(r.ago||'')}</small>`;", "S.masked?'':`<small>${esc(r.ago||'')}</small>`;")
    edit("<small>${hidden?'Reveal to view this item':r.protected?'Revealed for this selection':",
         "<small>${S.masked?(hidden?'Reveal to view this item':'Revealed for this selection'):r.protected?secretOrigin(r)+dot+esc(age(r)):")
    edit("<span class=\"cr-row-meta\">${esc(row.ago)}</span></span>`,'select'", "<span class=\"cr-row-meta\">Masked record</span></span>`,'select'")
    edit("const detail=showTimer?deadlineLabel(row):esc(hidden?row.ago:", "const detail=showTimer?deadlineLabel(row):esc(hidden?'':")
    # A shortcut hint appears only while the shortcut does something.
    edit(":kbd('⌘F')}</label>", ":S.masked?'':kbd('⌘F')}</label>")
    edit("${hint(kbd(keys.paste||'↩'),deliveryLabel(c))}${hint(kbd(keys.plain||'⌥↩'),'As text')}${peek}",
         "${usable?hint(kbd(keys.paste||'↩'),deliveryLabel(c)):''}${usable&&r.text?hint(kbd(keys.plain||'⌥↩'),'As text'):''}${peek}")
    edit(" ${btn(kbd((keys.quick||'⌘')+'1–9'),'route','keyboard','key-hint numbered-help','Numbered paste shortcuts')}${pin}",
         " ${S.masked?'':btn(kbd((keys.quick||'⌘')+'1–9'),'route','keyboard','key-hint numbered-help','Numbered paste shortcuts')}${pin}")
    edit(" const pin=r&&!S.masked?btn(", " const usable=r&&!S.masked&&!isHidden(r)&&!unavailable(r);\n const pin=r&&!S.masked?btn(")
    edit("<span>${rows.length} ${rows.length===1?'item':'items'}</span>${actions}",
         "${S.masked?'':`<span>${rows.length} ${rows.length===1?'item':'items'}</span>`}${actions}")
    edit("<span>0 items</span>${grow}${btn('Capture settings'", "${S.masked?'':'<span>0 items</span>'}${grow}${btn('Capture settings'")
    edit("${btn((c.bindings?.quick||'⌘')+'1–9','route','keyboard','strip-numbers','Numbered paste shortcuts')}",
         "${S.masked?'':btn((c.bindings?.quick||'⌘')+'1–9','route','keyboard','strip-numbers','Numbered paste shortcuts')}")
    edit("if(!r.bad&&!proxyUnavailable(r))bits+=keyHelp(binding('paste')", "if(!r.bad&&!proxyUnavailable(r)&&!masking())bits+=keyHelp(binding('paste')")
    edit("+bits+btn(kbd(slotName('quick')),'settings','keyboard','cr-slots-hint','Numbered paste shortcuts');",
         "+bits+(masking()?'':btn(kbd(slotName('quick')),'settings','keyboard','cr-slots-hint','Numbered paste shortcuts'));")
    edit("btn(icon('return')+paste,'paste',r.id,'btn primary paste'):'';",
         "btn(icon('return')+paste,'paste',r.id,'btn primary paste','',disabled(isHidden(r))):'';")


def protected(edit):
    edit("function sidePreview(r,tools=false){", """const secretOrigin=r=>r.userProtected?'Marked by you':'Detected automatically';
const moveOutButton=r=>btn(icon('move')+'Move out of Secrets…','move-secret',r.id);
function sidePreview(r,tools=false){""")
    edit("<div class=\"centered protected\">${icon('lock')}<b>${S.masked?", "<div class=\"centered protected\">${icon(S.masked?'hidden':'lock')}<b>${S.masked?")
    edit(":btn(icon('eye')+'Reveal…','reveal',r.id,'btn fixed-reveal')}</div>`;",
         ":`<div class=\"line protected-controls\">${btn(icon('eye')+'Reveal…','reveal',r.id,'btn fixed-reveal')}${moveOutButton(r)}</div>`}</div>`;")
    edit("${!S.masked?btn(icon('move')+'Move out of Secrets…','move-secret',r.id):''}</div></div>`;", "${!S.masked?moveOutButton(r):''}</div></div>`;")
    # The header already names the origin and the time left.
    edit("${previewBody(r)}${!S.masked?`<div class=\"preview-meta\">", "${previewBody(r)}${!S.masked&&!r.protected?`<div class=\"preview-meta\">")
    edit("  !restricted&&r.protected&&command('move'", "  !S.masked&&r.protected&&command('move'")
    edit("const r=getRow(id);if(S.locked||S.masked||isHidden(r))return;", "const r=getRow(id);if(S.locked||S.masked)return;")
    edit("Its contents will be visible there.</p>", "Its contents will be visible there. Authentication is required.</p>")


def history(edit):
    edit("""macWindow('History',`<div class="centered locked">${icon('lock')}<h1>CopyFrost is locked</h1><p>History, transforms and file export are unavailable. Nothing is saved while locked.</p>${primary('Unlock preview','unlock')}</div>`,'locked-win');""",
         """`<section class="window history locked-win" aria-label="History"><div class="centered locked">${icon('lock')}<h1>CopyFrost is locked</h1><p>Use Touch ID or your Mac password to unlock history.<br>Nothing is saved while locked.</p>${primary(icon('touchid')+'Unlock…','unlock')}</div></section>`;""")
    edit(".locked-win{width:440px}.locked{min-height:255px}", ".locked-win>.locked{flex:1}.locked-win>.locked p{max-width:none;line-height:1.5}")
    edit("if(page==='history'&&id!=='resize'&&mode!=='strip'&&!S.locked){", "if(page==='history'&&id!=='resize'&&mode!=='strip'){")
    edit("to unlock history. Capture is suspended.'", "to unlock history. Nothing is saved while locked.'")
    edit("'History is locked','Capture is suspended until you authenticate.'", "'History is locked','Nothing is saved while locked.'")
    edit("desc='Capture is suspended. A cancelled", "desc='Nothing is saved while locked. A cancelled")
    # Search narrows the shortcuts as well as the list.
    edit("function filterStrip(c){\n const ids=", "function filterStrip(c){\n const hits=ordered().filter(r=>searchHistory(r,S.query)),count=id=>hits.filter(r=>filterHit(r,id)).length;\n const ids=")
    edit("id==='all'||id===S.chip||filterCount(id)>0);\n return", "id==='all'||id===S.chip||count(id)>0);\n return")
    edit("esc(fName(id,c))+`<span>${filterCount(id)}</span>`", "esc(fName(id,c))+`<span>${count(id)}</span>`")


def strip(edit):
    edit("${!S.masked?ib(r.pinned?'pinned':'pin','pin-row',r.id,r.pinned?'Unpin':'Pin','tiny'+(r.pinned?' is-pin':'')):''}</div>",
         "${ib(r.pinned?'pinned':'pin','pin-row',r.id,r.pinned?'Unpin':'Pin','tiny'+(r.pinned?' is-pin':''))}</div>")
    # Reveal owns the leading corner of a protected card.
    edit("`${c.icons?sampleIcon(r,'tiny'):''}<span class=\"strip-text\">", "`${c.icons&&!r.protected&&!S.masked?sampleIcon(r,'tiny'):''}<span class=\"strip-text\">")
    edit("return `<section class=\"window strip\"><header", "return `<section class=\"window strip${c.icons?'':' no-icons'}\"><header")
    edit(".strip .strip-bank:not(:has(.tile)) .strip-entry:not(.has-image) .strip-text{margin-top:18px}",
         "#stage .strip.no-icons .strip-entry:not(.has-image){gap:3px}\n"
         "#stage .strip.no-icons .strip-entry:not(.has-image) .strip-text{-webkit-line-clamp:4;line-height:14px;max-height:56px;margin-top:18px}")
    edit(".window .peek .poster+.note { text-align:center; margin-top:6px }", ".window .peek .poster~p { text-align:center; margin-top:6px }")


def settings(edit):
    edit("row(cleanCount(ordered().length),btn('Clean Up History…'", "row('Clean Up History',btn('Clean Up History…'")
    edit("'Review by date, type or source before deleting.'", "'Review records by age, type, app, text or file name.'")

    edit("""${select('Default folder','default-folder',exportDestinations(c.exportFolder),c.exportFolder)}
 ${ib('reset','reset-folder','','Reset default folder to Downloads','tiny',disabled(c.exportFolder==='Downloads'))}</div>`""",
         """<span class="folder-name">${esc(c.exportFolder)}</span>${btn('Choose…','default-folder','','btn small','Choose default folder')}
 ${btn('Reset','reset-folder','','link','Reset default folder to Downloads',disabled(c.exportFolder==='Downloads'))}</div>`""")
    edit("""  case 'default-folder':
   if(val==='Other…')chooseSaveFolder('default');
   else {setFolder(val,true);render(true)}break;
""", "")
    edit("  case 'reset-folder':", "  case 'default-folder':chooseSaveFolder('default');break;\n  case 'reset-folder':")
    edit(".folder-choices select{max-width:180px;min-width:133px}", ".folder-name{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0}")
    edit(" .folder-choices select{flex:1;min-width:111px;max-width:100%}\n", "")

    edit("line(icon('ban')+' '+esc(app),ib('minus-circle','remove-app'", "line(`<span class=\"cr-inline\">${icon('ban')}${esc(app)}</span>`,ib('minus-circle','remove-app'")

    for old, new in (
        ("'Always dark with the original colors and translucent panels.'", "'CopyFrost stays Dark when macOS changes.'"),
        ("'Expand the selection on click or ↑ ↓. Without a side preview, Space opens or closes it in either list layout.'",
         "'Click or use ↑ and ↓ to expand a row. Without a side preview, Space opens or closes it.'"),
        ("<p class=\"note lib-hint\">${filter?matchExample(c):", "<p class=\"note lib-hint\">${filter?'All shows each record once. Only filters with matches appear in History.':"),
        ("All your records, app exclusions, capture choices and existing transform rules stay in place.",
         "Your records, app exclusions, capture choices and transform rules stay in place."),
        ("['plain','Strip rich text','doc']", "['plain','Strip rich text (plain text)','doc']"),
        ("'Images, video and audio can use proxies even below the size limit.'",
         "'Use proxies for images, videos and audio with a verified original file, even below the size limit.'"),
        ("Preview and paste need the original file. A missing path never triggers a full copy.')}",
         "Preview and paste need the original file. A missing path never triggers a full copy. Click Proxy in the preview to show the file in Finder.')}"),
        ("Keep all windows open on your Mac. Exclude CopyFrost in a compatible recorder.",
         "Keep all windows open on your Mac. Ask compatible recorders to exclude CopyFrost."),
        ("Recording protection always hides the entire value.", "Recording masking hides the entire value."),
        ("'Reveal, then confirm each unprotected copy.'", "'Authenticate, then confirm each unprotected copy.'"),
        ("['reveal','Reveal a secret','⌘R'],['peek','Quick preview','Space']", "['reveal','Reveal item','⌘R'],['peek','Peek in list view','Space']"),
        ("'Add Shift to redo. Applies to clip, file and transform editors.'", "'Add Shift to redo.'"),
        ("'Available when a record is selected.'", "'Select an eligible record in History.'"),
    ):
        edit(old, new)

    # Names and order come from the gallery. These are the descriptions in ActivityFilterCatalog.
    edit("const filterCatalog = [", "const filterNotes="+json.dumps(FILTER_NOTES)+";\nconst filterCatalog = [")
    edit("].map(([id,name,symbol,group,description])=>({id,name,symbol,group,description}));",
         "].map(([id,name,symbol,group])=>({id,name,symbol,group,description:filterNotes[id]}));")
