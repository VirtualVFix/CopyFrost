# SPDX-License-Identifier: GPL-3.0-or-later
"""Adapt the gallery's synthetic cleanup model to the studio Settings section."""


def apply(source):
    def edit(old, new):
        nonlocal source
        if source.count(old) != 1:
            raise ValueError(f"Check changed cleanup hook: {old[:80]}")
        source = source.replace(old, new)

    def before(start, end, new):
        first = source.index(start)
        edit(source[first:source.index(end, first)], new)

    # Align the standalone Cleanup pane with Filters and the grouped General rows.
    for selector, rule in [
        (".tab-filters,.tab-transforms", "padding-top:15px;padding-bottom:12px"),
        (".tab-filters .page-heading,.tab-transforms .page-heading", "margin-bottom:11px"),
        (".tab-settings .form-row", "min-height:36px;padding:6px 0"),
        (".tab-settings .form-row>div small", "font-size:11px"),
        (".tab-settings .field-group h3", "margin-bottom:6px"),
    ]:
        shared = selector.split(",")[-1].replace(".tab-transforms", ".tab-cleanup").replace(".tab-settings", ".tab-cleanup")
        edit(selector + "{" + rule + "}", selector + "," + shared + "{" + rule + "}")
    edit(".tab-settings .field-group{margin-bottom:11px}",
         ".tab-settings .field-group,.cleanup-filters .field-group{margin-bottom:11px}")

    # Count limits, storage errors, and manual deletion have independent triggers.
    edit("Pins don’t count.</div>", "Pins don’t count. When a new copy exceeds the limit, the least recently seen unpinned records are removed automatically.</div>")
    before(" const detail=S.locked||S.masked?'Unlock and show History before cleanup.", "btn(compact?'Clean Up…'",
           """ const detail=cleanRestricted()?'Unlock and show History before cleanup.':'Free up space to resume saving clipboard history.';
 return alertBox('Not enough storage',detail,""")
    edit("History is full. Clean up records before saving new copies.", "Not enough storage. Free up space to resume saving clipboard history.")
    edit(" ['security','Security','shield','#f15047'", """ ['cleanup','Clean Up History','trash','#868990','delete records storage database pins filters wildcard'],
 ['security','Security','shield','#f15047'""")
    edit("['capture','clean','Clean Up History','History size'", "['cleanup','clean','Clean Up History','Filters and selection'")
    edit("if(id==='transforms')S.recipeOptions=key!=='pins';",
         "if(id==='cleanup')return cleanupOpen();\n if(id==='transforms')S.recipeOptions=key!=='pins';")
    edit("if(S.page==='cleanup')return cleanupWindow();", "")
    edit("function settingsContent(key){", "function settingsContent(key){\n if(key==='cleanup')return cleanupSettings();")
    before("function cleanupWindow(){", "function cleanupRefresh(", "")
    edit("const dest=S.cleanReceipt?'history':S.cleanOrigin||'history';", "const dest=S.cleanOrigin||'settings';")

    # All unpinned records is a separate review scope, never a change to the user's filters.
    before("      group('History',line('Remove unpinned records'", "      expirationPreferences();", "")
    edit("['history','Masks & history',['Protected items','History']]", "['history','Protected items',['Protected items']]")
    edit('    ["security","clear","Clear unpinned history…","History","remove records delete"],', '')
    edit("  ['capture','media-gate','Capture media'", """  ['cleanup','clear','Remove unpinned records','Clean Up History','clear all unpinned history delete'],
  ['capture','media-gate','Capture media'""")
    edit("if(id==='cleanup')return cleanupOpen();", """if(id==='cleanup'){
  cleanupOpen();
  if(key==='clear')$('#stage [data-do=clean-unpinned]')?.focus();
  return
 }""")
    edit("function goFeature(id){", """function goFeature(id){
 if(id==='clear'){cleanupOpen();reviewUnpinned();return}""")
    edit("['clear','trash','secret','Clear unpinned history','See the exact count. Cancel is the safe default.']", "['clear','trash','secret','Remove unpinned records','Review all unpinned records in Clean Up History. Pins stay in place.']")
    edit(" if(a==='clean-reset')S.clean=cleanupCriteria();", " if(a==='clean-unpinned')return reviewUnpinned();\n if(a==='clean-reset')S.clean=cleanupCriteria();")
    edit("const current=cleanupSnapshot(S.clean);", "const current=cleanupSnapshot(S.modal.unpinnedScope||S.clean);")
    edit("const caption=snap.all?", "if(S.modal.protectedOK)return protectedReview(snap);\n const caption=S.modal.unpinnedScope?'Remove '+cleanNumber(snap.n)+' unpinned '+(snap.n===1?'item?':'items?'):snap.all?")
    edit('Only these History records will be removed. Original files and the current clipboard stay unchanged.',
         "${S.modal.unpinnedScope?'This includes all unpinned records across all filters. Pinned records stay in History.':'Only these History records will be removed.'} Original files and the current clipboard stay unchanged.")

    # Show protected items generically and leave them unchecked until explicitly selected.
    edit("app:'',text:'',file:'',wild:false,pins:false,sensitive:false,omit:[]",
         "query:'',wild:false,pins:false,omit:ordered().filter(cleanSensitive).map(r=>r.id)")
    edit("!c.pins&&r.pinned||!c.sensitive&&cleanSensitive(r)", "!c.pins&&r.pinned")
    edit("Cleanup · App and text patterns", "Cleanup · Search all fields")
    edit("const dates=cleanBounds(c),matches=[];", "const dates=cleanBounds(c),matches=[],query=c.query.trim();")
    before("  if((c.app||c.text||c.file)&&cleanSensitive(r))", "  matches.push(r)", """  if(query){
   if(cleanSensitive(r))continue;
   if(![r.source,r.text,ruleSampleName(r)].some(value=>value&&searchField(value,query,true)))continue;
  }
""")
    before(" const search=[['App name',c.app]", " const details=[['Selected',cleanCount(n)",
           " const search=c.query.trim()?[['Search',c.query.trim()]]:[];\n")
    edit("c.wild?'Wildcards · all fields':'Contains · all fields'",
         "c.wild?'Wildcard in any field':'Contains in any field'")
    # Use the same section, label, separator and switch components as the other panes.
    before(" const textBox=(k,label,hint)=>", "function cleanList(r,c){", """
 const query=field('Search app names, text or file names',c.query,'clean-query','App name, text or file name',' class="full" maxlength="150"');
 const types='<div class="clean-type-grid" role="group" aria-label="Record types">'+
    chip('all','All types')+cleanKinds.map(([k,n])=>chip(k,n)).join('')+'</div>';
 return group('<span class="line">Filter records'+grow+link('Reset','clean-reset')+'</span>',
   '<div class="clean-dates">'+period+time+'</div>'+
   setting('Include pinned items','pins',c.pins,'clean-toggle'))+
   group('Record types',types)+
   group('Search records',query,esc(wildcardHelp))
}
""")
    edit("Only the checked History records will be removed.",
         "Protected items start unchecked. Their content and sources stay hidden.")
    edit("Protected records are included. Their contents stay hidden.", "Protected records are selected. Removing them requires another confirmation.")
    edit("if(a==='clean-toggle'&&['pins','sensitive'].includes(v))c[v]=!c[v];",
         "if(a==='clean-toggle'&&v==='pins')c.pins=!c.pins;")
    before(' return `<div class="clean-bar"><label class="line"><input type="checkbox" data-change="clean-bulk"', ' <div class="clean-results"',
           """ return `<div class="clean-bar">
 <strong>${cleanCount(matches.length)} matched</strong><small aria-live="polite">${n} selected</small>${grow}
 ${btn('Select all','clean-all','','link','Select all matching records',disabled(n===matches.length))}
 ${btn('Deselect all','clean-none','','link','Deselect all matching records',disabled(!n))}</div>
""")
    before(" const {selected,matches}=cleanMatches(S.clean);", " section.querySelector('.clean-results').scrollTop",
           " const {selected}=cleanMatches(S.clean);\n")
    edit("focusKey==='bulk'?section.querySelector('[data-change=clean-bulk]'):", "")
    before(" if(id||key==='bulk'){", " if(!['period','age','unit','from','to'].includes(key))", """ if(id){
  c.omit=el.checked?c.omit.filter(k=>k!==id):unique([...c.omit,id]);
  cleanupRefresh(id);return
 }
 if(key==='query'||key==='amount'){
  c[key]=el.value;c.wild=hasGlob(c.query);cleanupRefresh();return
 }
""")
    edit("if(a==='clean-all')S.clean={...cleanupCriteria(),pins:true,sensitive:true};",
         """if(a==='clean-all'||a==='clean-none'){
  const ids=new Set(cleanMatches(c).matches.map(r=>r.id));
  c.omit=a==='clean-all'?c.omit.filter(id=>!ids.has(id)):unique([...c.omit,...ids]);
  cleanupRefresh();
  const next=a==='clean-all'?'clean-none':'clean-all';
  $('#stage [data-do="'+next+'"]')?.focus({preventScroll:true});return
 }""")

    # Reuse the gallery's snapshot validation, adding a separate protected decision and receipt.
    edit("return {n,details,records,all:", "return {n,details,records,protectedCount,all:")
    edit("btn('Delete '+cleanCount(snap.n),'clean-confirm','','btn destructive')",
         "snap.protectedCount?primary('Review protected items…','clean-confirm'):btn('Delete '+cleanCount(snap.n),'clean-confirm','','btn destructive')")
    edit("if(a==='clean-confirm'){cleanupCommit();return}", """if(a==='clean-confirm'){
  if(S.modal?.selection?.protectedCount&&!S.modal.protectedOK){
   S.modal.protectedOK=true;paintOverlay();$('#overlay [data-do=cancel-modal]').focus();return
  }
  cleanupCommit();return
 }""")
    edit("if(!current||current.check!==original.check){",
         "if(!current||current.check!==original.check||original.protectedCount&&!S.modal.protectedOK){")
    before(" S.cleanReceipt={count:removed.size,full:!!S.dbFull};", " S.save=null;S.saveId=ordered()", " const wasFull=S.dbFull;\n")
    edit(" S.dbFull=false;S.clean=null;S.revealed=false;S.peek=null;", " S.revealed=false;S.peek=null;")
    edit("cancelModal();render();setHash('cleanup-done')", "finishCleanup(removed.size,wasFull)")
    edit("case 'cleanup-review':return cleanupReview();", """case 'cleanup-review':return cleanupReview();
  case 'cleanup-done':return cleanupReceipt();""")
    edit("if(a==='clean-close'){cleanupClose();return}", """if(a==='clean-done'&&S.modal?.name==='cleanup-done'){
  S.cleanReceipt=null;cancelModal();setHash('cleanup');
  $('#stage [data-do=clean-reset]')?.focus({preventScroll:true});return
 }""")
    edit("if(S.modal){stop();if(['life','cleanup-review','info','cf-preview'].includes(S.modal.name))",
         "if(S.modal){stop();if(S.modal.name==='cleanup-done')cleanAction('clean-done');else if(['life','cleanup-review','info','cf-preview'].includes(S.modal.name))")
    edit("n==='life'?'#life-amount':", "n==='cleanup-done'?'[data-do=clean-done]':n==='life'?'#life-amount':")

    # A direct gallery link shows the result using a preconstructed synthetic state.
    edit("if(id==='cleanup'&&!desktopSample){c.period='older';c.age='week'}", "")
    edit("c.app='Missing sample app'", "c.query='Missing sample app'")
    edit("c.app='Note*';c.text='*review*';c.wild=true", "c.query='*review*';c.wild=true")
    edit("if(desktopSample&&c.wild)c.omit=['archive-draft'];",
         """if((desktopSample||['cleanup-confirm','cleanup-done'].includes(id))&&c.wild){
  const chosen=['archive-review','archive-caption'];
  c.omit.push(...cleanMatches(c).matches.filter(r=>!chosen.includes(r.id)).map(r=>r.id))
 }""")
    edit("if(id==='cleanup-all'){c.pins=true;c.sensitive=true}", "if(id==='cleanup-all'){c.pins=true;c.omit=[]}")
    before("  const count=cleanMatches(c).selected.length;", " }\n setHash(id)\n}", """  const sampleIDs=new Set(cleanMatches(c).selected.map(r=>r.id));
  S.rows=S.rows.filter(r=>!sampleIDs.has(r.id));
  finishCleanup(sampleIDs.size,true)
""")
    return source
