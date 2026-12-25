# SPDX-License-Identifier: GPL-3.0-or-later
"""History limits and paginated review for large synthetic histories."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    for before, after in [
        ("secretTTL:'10 minutes',limit:15", "secretTTL:'10 minutes',limit:25"),
        ("[15,30,50,100,256,c.limit]", "[15,25,30,50,100,256,512,c.limit]"),
        ("max:15, maxDraft:15", "max:25, maxDraft:25"),
        ("rangeValue(n,10,256)", "rangeValue(n,10,512)"),
        ("state.legacy>256", "state.legacy>512"),
        ('min="10" max="256"', 'min="10" max="512"'),
        ("<span>256</span></div>", "<span>512</span></div>"),
        ("const keep=capTotal()>15;", "const keep=capTotal()>originalSettings().max;"),
        ("Review the 15-item limit", "Review the 25-item limit"),
        ("live.extra>15)preserved.max", "live.extra>preserved.max)preserved.max"),
        ("toast(capTotal()>15?", "toast(capTotal()>originalSettings().max?"),
        ("The default is 15. Pins", "The default is 25. Pins"),
        ("New histories start at 15.", "New histories start at 25."),
        ("Slide from 10 to 256", "Slide from 10 to 512"),
        ("slider for 10–256", "slider for 10–512")
    ]:
        edit(before, after)

    edit("picker('maxImage','Maximum image size',['5 MB','10 MB','25 MB','50 MB'])",
         "sizeField('maxImage','Maximum image size',50)")
    edit("picker('maxText','Maximum text size',['2 MB','4 MB','8 MB','16 MB'])",
         "sizeField('maxText','Maximum text size',16)")
    edit("  function capSection() {", """  function sizeField(key,label,max){
    const value=Number.parseInt(cfg()[key],10);
    return line(`<label for="cr-${key}">${label}</label>`,
      `<div class="cr-inline"><input class="cr-number" id="cr-${key}" type="number" inputmode="numeric"
      min="1" max="${max}" step="1" required value="${value}" data-size-limit="${key}"
      aria-describedby="cr-${key}-help"><span>MB</span></div>`,
      `<span id="cr-${key}-help" aria-live="polite">1–${max} MB</span>`);
  }
  function editSizeLimit(field,action){
    const key=field.dataset.sizeLimit;
    if(key!=='maxImage'&&key!=='maxText')return;
    if(action==='cancel')field.value=String(Number.parseInt(cfg()[key],10));
    const valid=/^[0-9]+$/.test(field.value)&&field.validity.valid;
    const hint=root.querySelector('#'+field.id+'-help');
    field.setAttribute('aria-invalid',String(!valid));
    hint.textContent=valid?'1–'+field.max+' MB':'Enter a whole number from 1 to '+field.max+' MB.';
    if(valid&&action==='commit'){
      field.value=String(field.valueAsNumber);
      cfg()[key]=field.value+' MB';
    }
  }
  root.addEventListener('focusout',e=>{
    if(e.target.dataset.sizeLimit)editSizeLimit(e.target,'commit')
  });
  function capSection() {""")
    edit("    if(t.id==='cr-range'||t.id==='cr-max')updateCapacity(t.value);",
         """    if(t.dataset.sizeLimit)return editSizeLimit(t,'validate');
    if(t.id==='cr-range'||t.id==='cr-max')updateCapacity(t.value);""")
    edit("    const t=e.target,k=t.dataset.set;", """    const t=e.target,k=t.dataset.set;
    if(t.dataset.sizeLimit)return editSizeLimit(t,'commit');""")
    edit("    if(recordedKey(e))return;", """    if(e.target.dataset.sizeLimit&&(key==='Enter'||key==='Escape')){
      return use(()=>editSizeLimit(e.target,key==='Enter'?'commit':'cancel'));
    }
    if(recordedKey(e))return;""")
    edit("#swift-review .cr-number {width:75px;", """#swift-review .cr-number[aria-invalid=true]{outline:2px solid var(--danger)}
#swift-review .cr-number {width:75px;""")

    edit("const cleanCount=n=>n+' '", "const cleanCount=n=>cleanNumber(n)+' '")
    edit("cleanLabel(key)+' '+n", "cleanLabel(key)+'\\u00a0'+cleanNumber(n)")
    edit("cleanNumber(n)).join(' · ')", "cleanNumber(n)).join('\\u00a0· ')")
    edit("${n} selected</small>${grow}", "${cleanNumber(n)} selected</small>${grow}")
    edit("cleanCount(n)+' of '+ordered().length", "cleanCount(n)+' of '+cleanNumber(ordered().length)")
    edit("return {dates,matches,selected:matches.filter(r=>!c.omit.includes(r.id))}",
         "const omitted=new Set(c.omit);return {dates,matches,selected:matches.filter(r=>!omitted.has(r.id))}")
    edit("return [...S.rows.filter(r=>r.pinned),...S.rows.filter(r=>!r.pinned)].filter(r=>!S.removed.includes(r.id))",
         "const removed=new Set(S.removed);return [...S.rows.filter(r=>r.pinned),...S.rows.filter(r=>!r.pinned)].filter(r=>!removed.has(r.id))")
    edit("const {matches,selected,dates}=cleanMatches(c),n=selected.length;",
         "const {matches,selected,dates}=cleanMatches(c),n=selected.length, page=cleanupPage(matches,S,'clean-page');")
    edit("matches.map(r=>cleanList(r,c))", "page.rows.map(r=>cleanList(r,c))")
    edit('<div class="cleanup-summary" aria-live="polite">', '${page.nav}<div class="cleanup-summary" aria-live="polite">')
    edit("const detail=snap.details.map", "const page=cleanupPage(snap.records,S.modal,'clean-review-page');\n const detail=snap.details.map")
    edit("Selected records (${snap.n})", "Selected records (${cleanNumber(snap.n)})")
    edit("snap.records.map(r=>", "page.rows.map(r=>")
    edit('  </details>\n  <p class="clean-warning">', '   ${page.nav}\n  </details>\n  <p class="clean-warning">')
    edit('  <dl>${detail}</dl>', '''  ${snap.n>=100?cleanupImpact(snap.n):''}
  <dl>${detail}</dl>''')
    edit("function cleanupOpen(){", "function cleanupOpen(){\n S.cleanPage=0;")
    edit("if(id){\n  c.omit=el.checked?", "if(!id)S.cleanPage=0;\n if(id){\n  c.omit=el.checked?")
    edit("if(a==='clean-reset')S.clean=cleanupCriteria();", """if(a==='clean-reset'||a==='clean-type'||a==='clean-toggle')S.cleanPage=0;
 if(a==='clean-reset')S.clean=cleanupCriteria();""")
    edit("if(a==='clean-confirm'){\n  if(S.modal?.selection", """if(a==='clean-page'||a==='clean-review-page')return changeCleanupPage(a,Number(v));
 if(a==='clean-confirm'){
  if(S.modal?.selection""")
    edit("  cleanupCommit();return\n }", "  if(S.modal?.selection?.n>=100)return startLargeRemoval();\n  cleanupCommit();return\n }")
    edit("case 'cleanup-review':return cleanupReview();", "case 'cleanup-review':return S.modal.busy?removalProgress():cleanupReview();")
    edit("if(S.modal){stop();if(S.modal.name==='cleanup-done')", "if(S.modal){stop();if(S.modal.busy)return;if(S.modal.name==='cleanup-done')")
    edit("const cleanCount=n=>", "const cleanNumber=n=>n.toLocaleString('en-US');\nconst cleanCount=n=>")
    edit("function cleanDate(d,clock=false){", """const cleanupDateFormat=new Intl.DateTimeFormat('en-US',{month:'short',day:'numeric',year:'numeric'});
function cleanDate(d,clock=false){
 if(!clock)return cleanupDateFormat.format(d);""")
    # Connect Settings to the main sample list, leaving isolated historical fixtures alone.
    edit("function capTotal(){return state.items", "function capTotal(){if(port)return ordered().filter(r=>!r.pinned).length;return state.items")
    edit("function applySetup(){", """function applySetup(){
 const limit=S.wiz.config.limit;
 if(limit!==prefs().limit&&ordered().filter(r=>!r.pinned).length>limit){
  return reviewLimit(limit)
 }
 commitSetup()
}
function commitSetup(){""")
    edit("function cancelModal(){", """function cancelModal(){
 if(S.modal?.name==='capacity-review'&&S.page==='capture')setHash(partKey('capture','limits'));""")
    edit("r.ago='just now';r.fresh=true;render(true)", "r.ago='just now';r.lastSeenAt=Date.now();r.fresh=true;render(true)")
    edit("if(limit.count)return present('limit',limit,element);", """if(limit.count&&port==='capture')return reviewLimit(limit.value);
      if(limit.count)return present('limit',limit,element);""")
    edit("case 'cleanup-done':return cleanupReceipt();", "case 'capacity-review':return limitReviewPanel();\n  case 'cleanup-done':return cleanupReceipt();")
    edit("if(a==='open-cleanup'||a.startsWith('clean-'))", """if(a==='capacity-page'||a==='capacity-confirm')return capacityAction(a,v);
 if(a==='open-cleanup'||a.startsWith('clean-'))""")
    edit("['cleanup-review','info'", "['capacity-review','cleanup-review','info'")
    edit("['life','cleanup-review','info'", "['life','capacity-review','cleanup-review','info'")
    edit('<div class="cr-flex"><label for="cr-max">Unpinned records</label>',
         """${port==='capture'?`<div class="cr-note" id="cr-saved-limit">Saved limit · ${human(cfg().max)} · ${human(capTotal())} unpinned · ${human(ordered().length-capTotal())} pinned</div>`:''}
        <div class="cr-flex"><label for="cr-max">Unpinned records</label>""")
    # Every delete path asks first, the embedded sample included.
    source = replace(source, "if(row.protected&&cfg().authSecrets&&!authorized)return auth('Delete a protected record?'",
                     """if(!authorized&&!confirmed)return present('remove-item',{id:row.id});
    if(row.protected&&cfg().authSecrets&&!authorized)return auth('Delete a protected record?'""")
    source = replace(source, "function removeRow(row,authorized=false) {", "function removeRow(row,authorized=false,confirmed=false) {")
    source = replace(source, "    if(name==='remove')return removeRow(row);", """    if(name==='remove')return removeRow(row);
    if(name==='remove-ok'&&p?.type==='remove-item')return removeRow(state.items.find(r=>r.id===p.id),false,true);""")
    source = replace(source, "      case 'delete-custom':return prompt(", """      case 'remove-item':return prompt('trash','secret','Remove this item?','This example will disappear from History. The original source stays unchanged.',danger('Remove','remove-ok')+cancel);
      case 'delete-custom':return prompt(""")
    return source
