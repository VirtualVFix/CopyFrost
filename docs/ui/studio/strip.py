# SPDX-License-Identifier: GPL-3.0-or-later
"""Adapt the original History and Quick strip to the reviewed studio design."""


def apply(source):
    def change(before, after, count=1):
        nonlocal source
        if source.count(before) != count:
            raise ValueError(f"Check changed strip hook: {before[:75]}")
        source = source.replace(before, after)

    # Click delivery belongs to the surface. Switching layouts never rewrites another preference.
    change("pasteOnClick:false,verifyAlways:", "pasteOnClick:false,stripPaste:true,stripPeek:false,verifyAlways:")
    # In Setup both click choices share one line, so the step fits its window.
    change("function layoutControls(c,prefix){", """function setStripAction(c,action){
 c.stripPaste=action==='click';
 c.stripPeek=action==='peek'
}
function toggleStripAction(c,key){
 setStripAction(c,c[key]?'button':key==='stripPaste'?'click':'peek')
}
function layoutControls(c,prefix){""")
    change("toggle('Paste on click','pasteOnClick',c.pasteOnClick,prefix+'-toggle')}</div>", """toggle('Paste on click',strip?'stripPaste':'pasteOnClick',strip?c.stripPaste:c.pasteOnClick,prefix+'-toggle')}</div>
 ${strip?`<div class="inline options-row">${icon('eye')}<span>Automatic Peek</span>${grow}${toggle('Automatic Peek','stripPeek',c.stripPeek,prefix+'-toggle')}</div>`:''}""")
    change("${layoutControls(c,'wiz')}", "${c.layout==='strip'?`<div class=\"strip-choices\">${layoutControls(c,'wiz')}</div>`:layoutControls(c,'wiz')}")
    change("function clickHint(c){\n if(!c.pasteOnClick)", """function clickHint(c,strip=c.layout==='strip'){
 if(strip&&c.stripPeek)return 'Click or use arrow keys to preview. Return '+(automaticDelivery(c)?'pastes into the last app.':'copies for ⌘V.');
 if(!(strip?c.stripPaste:c.pasteOnClick))""")
    change("row('History and Quick strip',one('pasteOnClick','History row action'))",
           """row('History',one('pasteOnClick','History row action'))+
 row('Quick strip',select('Quick strip click action','row-stripPaste',[['button','Select only'],['click','Paste on click'],['peek','Automatic Peek']],c.stripPeek?'peek':c.stripPaste?'click':'button'))""")
    change("if(key==='row-menuPaste')", "if(key==='row-stripPaste')setStripAction(prefs(),val);\n  if(key==='row-menuPaste')")
    change("setting('Paste on click','pasteOnClick',c.pasteOnClick,'pref-toggle',clickHint(c))",
           """setting('Paste on click','stripPaste',c.stripPaste,'pref-toggle',clickHint(c,true))+
 setting('Automatic Peek','stripPeek',c.stripPeek,'pref-toggle','Preview a card when you click it or move to it with the arrow keys. This turns off Paste on click.')""")
    change("'strip-click','','',false,c.pasteOnClick)", """'strip-click','','',false,c.stripPaste)+command('eye','Automatic Peek','strip-auto-peek','','',false,c.stripPeek)""")
    change("case 'strip-icons':case 'strip-click':", "case 'strip-icons':case 'strip-click':case 'strip-auto-peek':")
    change("if(a==='strip-click')p.pasteOnClick=!p.pasteOnClick;", """if(a==='strip-click'||a==='strip-auto-peek'){
    toggleStripAction(p,a==='strip-click'?'stripPaste':'stripPeek');
    if(!p.stripPeek){S.peek=null;S.revealed=false}
   }""")
    for obj in ('p', 'draft'):
        handler = f"setHistoryDelivery({obj},!{obj}.pasteOnClick);"
        change(handler, handler + f"else if(v==='stripPaste'||v==='stripPeek')toggleStripAction({obj},v);")
    change("if(!menu&&S.mode==='peek')S.peek=id;", """if(!menu&&S.mode==='peek')S.peek=id;
 if(!menu&&S.mode==='strip'&&prefs().stripPeek){
  const row=getRow(id);
  S.peek=!S.masked&&!S.locked&&!row.protected&&!unavailable(row)?id:null
 }""")
    # The status menu keeps its selection in place. It does not open History.
    change("selectRecord(v);S.mode=paneMode(p);S.query='';S.chip='all';S.peek=S.mode==='peek'?v:null;go('history',true);revealSelection();break;",
           "selectRecord(v);render(true);break;")
    change("if(click&&(menu?prefs().menuPaste:prefs().pasteOnClick))", "if(click&&(menu?prefs().menuPaste:S.mode==='strip'?prefs().stripPaste:prefs().pasteOnClick))")
    change("const clickPastes=(inMenu=false)=>(inMenu?cfg().menuAction:cfg().historyAction)==='Paste on click';",
           "const clickPastes=(inMenu=false)=>!inMenu&&state.scene==='strip'?prefs().stripPaste:(inMenu?cfg().menuAction:cfg().historyAction)==='Paste on click';")
    change("const expand=state.scene==='history'&&cfg().peekOnClick&&canPeek()",
           "const expand=(state.scene==='strip'?prefs().stripPeek&&!r.protected:state.scene==='history'&&cfg().peekOnClick)&&canPeek()")
    # Expanded state belongs to the record, not the keyboard hint.
    change(".window .peek-shortcut[aria-expanded=true],.window .peek-shortcut:not(:disabled):hover{color:var(--link)}",
           ".window .peek-shortcut:not(:disabled):hover{color:var(--link)}")
    change(".window .peek-shortcut[aria-expanded=true] kbd{box-shadow:inset 0 0 0 1px var(--link);background:var(--tint2)}",
           ".history-foot .peek-shortcut kbd{color:var(--dim)}")
    # Type color leads the number. Retain image/PDF thumbnails and the mask gate.
    change("${labelDigit(r)}${rowType(r)}", "${rowMarker(r)}${labelDigit(r)}${rowType(r)}", 2)
    change("function rowType(r){", """function rowMarker(r){
 if(prefs().indicator!=='bar'||isHidden(r))return '';
 return `<span class="color-bar" aria-hidden="true" style="--marker:${kinds[r.k][2]}"></span>`
}
function rowType(r){""")
    change("""if(c.indicator==='bar')return `<span class="color-bar" style="--marker:${kinds[r.k][2]}"></span>`;""",
           "if(c.indicator==='bar')return '';")
    change("const button=!prefs().pasteOnClick&&!S.masked?", "const button=(!prefs().pasteOnClick||S.mode==='strip')&&!S.masked?")
    change("const use=selected&&!c.pasteOnClick&&!isHidden(selected)", "const use=selected&&!isHidden(selected)")
    change("'strip-use','Use selected item'", "'strip-use',deliveryLabel(c)+' selected item'")
    change("""<strong>Recent clips</strong>${kbd((c.bindings?.quick||'⌘')+'1–9')}${use}""",
           """<strong>Recent clips</strong>${btn((c.bindings?.quick||'⌘')+'1–9','route','keyboard','strip-numbers','Numbered paste shortcuts')}${use}""")
    # Keep actions in title order in the DOM, before the lower metadata/pin controls.
    change("""  ${labelDigit(r)}${reveal}""",
           """  <div class="strip-title">${reveal}${ib('dots','more',r.id,'More actions','strip-more tiny')}${unavailable(r)?'<span class="digit"></span>':labelDigit(r)}</div>""")
    change("""  ${ib('dots','more',r.id,'More actions','strip-more tiny')}</div>`""",""" </div>`""")
    change("if(a==='strip-rows')p.rows=Number(v);", """if(a==='strip-rows'){delete S.geometry.frames.strip;p.rows=Number(v)}""")
    change("case 'rows':c.rows=+val;break;", "case 'rows':if(c===prefs())delete S.geometry.frames.strip;c.rows=+val;break;")
    change("S.prefs=clone(c);S.setup='done';", "if(c.rows!==prefs().rows)delete S.geometry.frames.strip;\n S.prefs=clone(c);S.setup='done';")
    # The wizard, its summary, What’s New and Settings all use the same inert frame.
    # A full nine-slot window scaled to the width of a thumbnail made every card tiny.
    change("const vertical=bank.classList.contains('wrapped');\n  const slots=", """const vertical=bank.classList.contains('wrapped');
  const limit=Number(bank.style.getPropertyValue('--lines'));
  const win=bank.closest('.strip');
  const mini=win.closest('.mini-window');
  if(mini){
   const columns=limit===1||limit===4?4:5;
   win.style.width=(columns*(cardWidth+cardGap)-cardGap+26)+'px';
   win.dataset.columns=columns
  }
  const slots=""")
    change("const limit=Number(bank.style.getPropertyValue('--lines')),rows=Math.ceil(bank.children.length/slots);", """const rows=Math.ceil(bank.children.length/slots);""")
    change("bank.classList.toggle('has-overflow',vertical&&rows>limit);", """bank.classList.toggle('has-overflow',vertical&&rows>limit);
  if(vertical&&win.querySelector('.peek')&&!mini){
   // Let the preview take priority over extra rows on narrow or very tall strips.
   const extra=win.offsetHeight-(window.innerHeight-67);
   if(extra>0){
    const visible=Math.max(1,Math.min(limit,rows)-Math.ceil((extra+26)/(cardHeight+cardGap)));
    bank.style.setProperty('--occupied',visible);
    bank.classList.toggle('has-overflow',rows>visible)
   }
  }
  if(mini){
   const selected=bank.querySelector('.selected');
   if(selected){
    const index=[...bank.children].indexOf(selected);
    if(vertical)bank.scrollTop=Math.max(0,Math.floor(index/slots)-limit+1)*(cardHeight+cardGap);
    else bank.scrollLeft=Math.max(0,index-slots+1)*(cardWidth+cardGap);
   }
  }""")
    change("keepInList($('#stage .strip-entry.selected'),$('#stage .strip-bank'));stripEdges()", """const cell=$('#stage .strip-entry.selected'),bank=$('#stage .strip-bank');
  if(cell&&bank){
   const vertical=bank.classList.contains('wrapped');
   const start=vertical?'top':'left',end=vertical?'bottom':'right',scroll=vertical?'scrollTop':'scrollLeft';
   const a=cell.getBoundingClientRect(),b=bank.getBoundingClientRect();
   // Keep the selected card clear of the arrow buttons and of the fade: 38px at the sides, 23px over rows.
   const margin=!vertical?38:bank.clientHeight<cardHeight+50?0:23;
   if(a[start]<b[start]+margin)bank[scroll]+=a[start]-b[start]-margin;
   else if(a[end]>b[end]-margin)bank[scroll]+=a[end]-b[end]+margin;
  }
  stripEdges()""")
    change("const body=b.closest('.scaled').querySelector('.mini-window').innerHTML;", """const sample=b.closest('.scaled').querySelector('.mini-window').cloneNode(true);
   const preview=sample.querySelector('.strip');
   if(preview){preview.style.removeProperty('width');delete preview.dataset.columns}
   const body=sample.innerHTML;""")
    change("Preview of the current selection. Changes are applied only after review.');revealSelection", "Preview of the current selection. Changes are applied only after review.');stripEdges();revealSelection")
    change("if(mode==='strip')return 'Drag either side to adjust the width. Empty rows take no space.';", """if(mode==='strip')return 'Use the arrow keys to select. '+esc(key)+' opens or closes the preview.';""")
    change("return automaticDelivery(c)?'Click to paste into the last app. Arrows only select.':'Click to copy for ⌘V. Arrows only select.'", """return automaticDelivery(c)?'Click or press Return to paste into the last app. Arrows only select.':'Click or press Return to copy for ⌘V. Arrows only select.'""")
    change("scroll-padding-inline:27px;", "scroll-padding-inline:38px;")
    change("scroll-padding:22px 0;", "scroll-padding:23px 0;")
    # Rows stay at the top until the selection is out of view, as in the app.
    change("if(c.rows===1)b.scrollLeft=el.offsetLeft;else b.scrollTop=el.offsetTop;",
           "if(c.rows===1)b.scrollLeft=el.offsetLeft;else b.scrollTop=0;")
    # The row limits are stacked rows, not columns.
    change("command('strip',stripLabel(n),'strip-rows'", "command('rows',stripLabel(n),'strip-rows'")
    change("""strip:'<rect x="2" y="5" width="20" height="14" rx="3"/><path d="M9 5v14M15 5v14"/>',""",
           """strip:'<rect x="2" y="5" width="20" height="14" rx="3"/><path d="M9 5v14M15 5v14"/>',
    rows:'<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/>',""", 2)
    # Code takes the app's colors: blue keys, green strings, orange numbers and dim braces.
    change(r"""return esc(code).replace(/(&quot;[^&]*?&quot;|\b(?:struct|let|var|true|false|True|False|return|def|if|else|for|in|import|Bool|String)\b|\b\d+(?:\.\d+)?\b)/g,(m)=>`<span class="syn-${m[0]==='&'?'str':/^\d/.test(m)?'num':'key'}">${m}</span>`)""",
           r"""const text=esc(code);
 return text.replace(/(&quot;[^&]*?&quot;)|\b(?:true|false|null|nil|True|False|None)\b|\b(?:struct|let|var|return|def|if|else|for|in|import|Bool|String)\b|\b\d+(?:\.\d+)?\b|[{}\[\],:]/g,(m,quoted,at)=>`<span class="syn-${
  quoted?/^\s*:/.test(text.slice(at+m.length))?'key':'str':/^\d/.test(m)?'num':/^(true|false|null|nil|True|False|None)$/.test(m)?'lit':/^\w/.test(m)?'kw':'punct'}">${m}</span>`)""")
    # The embedded Swift reference examples use a shadow tree and their own bindings.
    change("if(k==='stripLayout'||k==='stripRows'){cfg()[k]=t.value;", """if(k==='stripLayout'||k==='stripRows'){delete cfg().geometry.stripWidth;delete cfg().geometry.stripShift;cfg()[k]=t.value;""")
    change("shape.stripWidth||1010", "shape.stripWidth||986")
    change("base.shape.stripWidth=reset?1010:", "base.shape.stripWidth=reset?986:")
    change("if(!r.bad&&!clickPastes())actions.push", "if(!r.bad&&(!clickPastes()||state.scene==='strip'&&!covered(r)))actions.push")
    change("""        ${numberKey(r)}
        ${image&&(r.pdf""", """        ${numberKey(r)}${!dataShielded()?ib('dots','actions','Item actions',r.id,'cr-strip-more cr-square'):''}
        ${image&&(r.pdf""")
    change("""<span class="cr-strip-keys">${kbd(slotName('quick'))} Paste</span>${gap}""", """${mini(esc(slotName('quick')),'settings','keyboard')}
        ${active()&&!covered(active())&&!proxyUnavailable(active())&&!dataShielded()?mini(kbd(binding('paste'))+(cfg().access&&cfg().auto?' Paste':' Copy'),'paste',active().id):''}
        ${active()&&!dataShielded()?mini(kbd(binding('peek'))+' Peek','peek',active().id):''}${gap}""")
    change("#swift-review .cr-strip{position:relative}", """#swift-review .cr-strip{position:relative}
#swift-review .cr-strip-heading .cr-action-link{color:var(--ink)}
#swift-review .cr-strip-heading .cr-action-link:hover{color:var(--tint);text-decoration:none}
#swift-review .cr-strip-heading .cr-action-link .cr-k{color:var(--dim)}
#swift-review .cr-strip-cell>.cr-strip-more{position:absolute;top:6px;right:30px;opacity:0;background:var(--chrome);width:20px;height:20px}
#swift-review .cr-strip-cell:is(:hover,:focus-within)>.cr-strip-more{opacity:1}
#swift-review .cr-strip-cell.chosen{box-shadow:inset 0 0 0 1px var(--tint)}
#swift-review .cr-row:has(.cr-type-bar) .cr-row-select{padding-left:6px}
#swift-review .cr-row:has(.cr-type-bar) .cr-number-key{left:16px}
#swift-review .cr-row .cr-type-bar{order:-1}
#swift-review .cr-row.chosen:has(>.cr-peek){background:transparent}
#swift-review .cr-row.chosen:has(>.cr-peek)>.cr-row-select{background:var(--selected)}
#swift-review .cr-row>.cr-peek{border-left:3px solid var(--accent)}
#swift-review .cr-strip>.cr-peek{max-height:none;overflow:visible}
#swift-review .cr-peek>.cr-preview-body:not(:has(.cr-pdf)){max-height:max(160px,calc(100vh - 320px));overflow:auto}
""")
    change("#swift-review .cr-strip>.cr-peek{max-height:270px;overflow:auto;text-align:left}", "#swift-review .cr-strip>.cr-peek{text-align:left}")
    change("#swift-review .cr-strip-play svg {width:13px;height:13px}", """#swift-review .cr-strip-play svg {width:13px;height:13px}
#swift-review .cr-strip-cell:has(>:is([data-do=preview-video],[data-do=preview-track])) {
 display:grid;grid-template-columns:minmax(0,1fr);grid-template-rows:auto minmax(0,1fr)
}
#swift-review .cr-strip-cell:has(>:is([data-do=preview-video],[data-do=preview-track]))>.cr-strip-pick {grid-area:1/1;align-self:start}
#swift-review .cr-strip-cell>:is([data-do=preview-video],[data-do=preview-track]).cr-strip-play {
 grid-area:1/1;place-self:center;position:relative;inset:auto;transform:none;z-index:1
}
#swift-review .cr-strip-cell:has(>:is([data-do=preview-video],[data-do=preview-track]))>.cr-note {grid-area:2/1;align-self:end}""")
    return source
