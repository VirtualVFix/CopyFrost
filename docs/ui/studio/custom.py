# SPDX-License-Identifier: GPL-3.0-or-later
"""Enable independent first-use Custom lists in the studio's gallery runtime."""


def apply(source):
    def edit(old, new):
        nonlocal source
        if source.count(old) != 1:
            raise ValueError(f"Check Custom list hook {old[:80]}")
        source = source.replace(old, new)

    # Live menus and Settings share useSet. A What's New preview uses a clone,
    # so it must never populate the real list before the user chooses Apply.
    edit(" if(target.some(t=>id===customKey(t)&&personalList(t)===null))return false;\n", "")
    edit(" for(const t of target){cfg[packKey(t)]=id;cfg[t]=picks(id,t)}", """
 for(const t of target){
  if(id===customKey(t)&&personalList(t)===null){
   if(cfg===prefs())rememberCustom(cfg,t);
   else cfg[packKey(t)]=id
  }else{cfg[packKey(t)]=id;cfg[t]=picks(id,t)}
 }""")
    edit("description:'Your last ordered selection.'",
         "description:personalList(type)===null?'Start with the current pins.':'Your last ordered selection.'")
    edit(" const empty=p.id===customKey(type)&&!personalList(type);\n", "")
    edit("empty?'No selection yet':''", "''")
    edit("setChoicesFor('transforms').filter(p=>p.id!==customKey('transforms')||personalList('transforms')!==null)",
         "setChoicesFor('transforms')")
    edit("if(personalFilters()!==null)useSet(prefs(),customID,'filters')",
         "useSet(prefs(),customID,'filters')")

    # The wizard keeps its own snapshots until Finish. Preserve the baseline
    # for Restore Custom and the current edits for switching between lists.
    start = source.index("function customSelection(w,type){")
    end = source.index("// Setup examples are fixed", start)
    source = source[:start] + """
function customSelection(w,type){
 const used=w.config[packKey(type)]===customKey(type);
 return `<div class="line custom-choice">
 ${switcher(type==='filters'?'History filter selection':'Transform selection',used?'custom':'activity',[['activity','Suggested'],['custom','Custom']],'list-choice')}</div>`
}
// Keep the unchecked row available for reselection. Manual edits always use
// the current choices, even if an older Custom list exists.
function editWizardPins(w,type,next){
 const c=w.config,k=packKey(type),key=personalKey(type);
 const {base,extra}=wizardList(w,type);
 w.visiblePins??={};
 w.visiblePins[type]=unique([...base,...extra,...next]);
 if(c[k]!==customKey(type)){
  w.source[type]=c[k]==='combined'?'basic':c[k];
  if(w[key]===null)w[key]=next.slice();
  c[k]=customKey(type)
 }
 c[type]=next;
 keepCustomDraft(w,type)
}
function keepCustomDraft(w,type){
 if(w.config[packKey(type)]!==customKey(type))return;
 w.customEdits??={};
 w.customEdits[type]=w.config[type].slice()
}
function activateSaved(w,type,mode){
 const c=w.config,k=packKey(type),key=personalKey(type);
 if(mode==='activity'){
  if(c[k]!==customKey(type))return;
  keepCustomDraft(w,type);
  c[k]=w.selected.length>1?'combined':w.selected[0]||w.source[type];
  c[type]=suggestedPins(w,type)
 }else{
  if(c[k]===customKey(type))return;
  if(w[key]===null){
   w.source[type]=c[k]==='combined'?'basic':c[k];
   w[key]=c[type].slice()
  }
  c[k]=customKey(type);c[type]=(w.customEdits?.[type]??w[key]).slice()
 }
 if(w.extras)w.extras[type]=[];
 if(type==='filters')w.previewChip=null;else w.previewAction=null;
 render(true);
 $('#stage [data-do=list-choice][aria-pressed=true]')?.focus({preventScroll:true})
}

""" + source[end:]
    edit("  case 'remember-custom':activateSaved(w,v,'save');break;\n", "")
    edit("function rememberChoices(w){", """function rememberChoices(w){
 for(const type of libraries)keepCustomDraft(w,type);""")
    edit("  w.config[t]=(old?.[t]||suggestedPins(w,t)).filter(id=>item(t,id));",
         """  const saved=w.config[k]===customKey(t)?w.customEdits?.[t]:null;
  w.config[t]=(saved??old?.[t]??suggestedPins(w,t)).filter(id=>item(t,id));""")
    edit("w.config[t]=prior[t].slice()",
         "w.config[t]=(prior[packKey(t)]===customKey(t)&&w.customEdits?.[t]||prior[t]).slice()")
    edit("  if(w[key]!==null)S[key]=w[key].slice();", """  if(w[key]!==null){
   if(S[key]===null)S.origins[type]=w.source[type];
   S[key]=(w.customEdits?.[type]??w[key]).slice()
  }""")
    edit("const source=id===customKey(type)?w.source[type]:id;",
         "const source=id===customKey(type)?S.origins[type]:id;")
    edit("    w[personalKey(t)]=personalList(t)?.slice()??null;\n    const id=current",
         """    w[personalKey(t)]=personalList(t)?.slice()??null;
    if(w.customEdits)delete w.customEdits[t];
    if(w.visiblePins)delete w.visiblePins[t];
    const id=current""")
    edit("  if(w.extras?.[type])clear(w.extras);", """  if(w.extras?.[type])clear(w.extras);
  if(w.customEdits?.[type])clear(w.customEdits);
  if(w.visiblePins?.[type])clear(w.visiblePins);""")
    edit("'Custom · Your saved '+type", "'Custom · Your '+type")
    edit("Suggested uses your activities. Use as Custom keeps one personal list when you finish. Your transform pins stay separate.');",
         "Checking or unchecking a filter switches this list to Custom. Suggested restores the activity defaults. Finish setup to save changes.');")
    edit("Disabling it makes it unavailable even when pinned.');", """Disabling it makes it unavailable even when pinned.')+
    section('Suggested or Custom','Checking or unchecking a transform switches this list to Custom. Filter choices stay separate. Finish setup to save changes.');""")
    edit("const base=(custom?w[personalKey(type)]||[]:suggestedPins(w,type))",
         "const base=(custom?w.visiblePins?.[type]||w[personalKey(type)]||[]:suggestedPins(w,type))")
    edit(" c[type]=c[type].includes(id)?c[type].filter(x=>x!==id):[...c[type],id];",
         """ const next=c[type].includes(id)?c[type].filter(x=>x!==id):[...c[type],id];
 if(c===S.wiz?.config)return editWizardPins(S.wiz,type,next);
 c[type]=next;""")
    edit("case 'draft-all':draft[v]=everything(v).map(it=>it.id);", "case 'draft-all':editWizardPins(w,v,everything(v).map(it=>it.id));")
    edit("case 'wiz-clear':draft[v]=[];", "case 'wiz-clear':editWizardPins(w,v,[]);")
    edit("if(w.extras)w.extras[v]=[];\n    render(true);break;", "if(w.extras)w.extras[v]=[];keepCustomDraft(w,v);\n    render(true);break;")
    # Settings pin order uses direct manipulation. All is a fixed History filter
    # outside the array, and the unpin action remains a separate button.
    edit(source[source.index('function movePin(type,id,delta){'):source.index('const categoryName=type=>')], '')
    edit('class="pin-entry" data-pin-row="${key}">',
         """class="pin-entry" data-pin-row="${key}" role="listitem" draggable="true" tabindex="0"
   aria-label="${esc(name)}, ${i+1} of ${ids.length}" aria-describedby="pin-order-help" aria-keyshortcuts="ArrowUp ArrowDown">
   <span class="pin-grip" aria-hidden="true"></span>""")
    edit("""   ${ib('up','move-up',key,'Move '+name+' up','tiny',disabled(i===0))}
   ${ib('down','move-down',key,'Move '+name+' down','tiny',disabled(i===ids.length-1))}
""", "")
    edit("  case 'move-up':case 'move-down':movePin(type,id,a==='move-up'?-1:1);break;", "")
    edit("""<p class="note">${picked===customKey(type)?'Changes update your Custom '+type+' automatically.':filter?'All stays first. Use the arrows to reorder filters.':'Choose an action on the left to try a sample.'}</p>""",
         """<p class="note" id="pin-order-help">Drag a row or select it and press ↑ or ↓ to reorder. ${filter?'All stays first. ':''}Changes save to Custom.</p>""")
    edit('data-scroll="pin-order">', 'data-scroll="pin-order" role="list" aria-label="Pinned ${type}">')
    return source
