# SPDX-License-Identifier: GPL-3.0-or-later
"""Model an unfinished first setup and the names that stay hidden while content is masked."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # Close is neither Finish nor Skip. The draft stays and nothing is saved.
    edit("'wizard','skip',`${setupLanguagePicker()}", "'wizard','close-setup',`${setupLanguagePicker()}")
    edit("  case 'skip':skipSetup();break;", "  case 'skip':skipSetup();break;\n  case 'close-setup':closeSetup();break;")
    edit("function skipSetup(){", """function closeSetup(){
 if(!S.wiz?.initial)return skipSetup();
 S.dismissed=false;S.savedDraft=clone(S.wiz);S.savedDraft.symbolBaseline=cfPreset(prefs());S.wiz=null;
 S.setup='pending';S.reminder=true;
 // The sample records stand for copies made after saving starts.
 S.heldRows??=S.rows;S.rows=[];
 resetSelection();S.mode=prefs().layout;go('history',true)
}
function startSaving(){
 if(S.heldRows)S.rows=S.heldRows;
 S.heldRows=null
}
function skipSetup(){""")
    edit("S.savedDraft.initial=false;S.wiz=null;S.setup='skipped';", "S.savedDraft.initial=false;S.wiz=null;S.setup='skipped';startSaving();")
    edit("S.setup='done';S.reminder=false;", "S.setup='done';startSaving();S.reminder=false;")
    edit("if(S.setup==='skipped'&&S.savedDraft){", "if(['skipped','pending'].includes(S.setup)&&S.savedDraft){")
    edit("if(S.setup==='skipped'&&!S.dismissed)S.reminder=true;", "if(['skipped','pending'].includes(S.setup)&&!S.dismissed)S.reminder=true;")
    edit("if(S.setup==='skipped')links.unshift(", "if(['skipped','pending'].includes(S.setup))links.unshift(")
    edit(" if(id==='reminder-menu'){", """ if(id==='pending'||id==='pending-menu'){startSetup(true);closeSetup();if(id==='pending-menu')go('menu');setHash(id);return}
 if(id==='reminder-menu'){""")
    edit("['reminder-menu','Finish setup · Menu','setup','reminder-menu'],",
         "['reminder-menu','Finish setup · Menu','setup','reminder-menu'],['pending','Setup not finished · History','setup','pending'],['pending-menu','Setup not finished · Menu','setup','pending-menu'],")
    edit("btn('Resume','replay','','btn small primary')", "btn('Continue setup','replay','','btn small primary')")
    edit("S.reminder?'Resume setup…'", "S.reminder||S.setup==='pending'?'Continue setup…'")
    edit("limited?'Locked':S.dbFull", "limited?'Locked':S.setup==='pending'?'Setup not finished':S.dbFull")
    edit("  :S.paused?'Choose Resume in the menu bar to save new copies.'",
         "  :S.setup==='pending'?'Finish or skip setup to start saving new copies.':S.paused?'Choose Resume in the menu bar to save new copies.'")
    edit("alertBox('History is locked','Capture is paused.'", "alertBox('History is locked','Nothing is saved while locked.'")
    edit("file export are unavailable. Capture is paused.", "file export are unavailable. Nothing is saved while locked.")

    # A pause lasts until Resume, so the menu says why new copies are missing.
    edit("function restoredMenu(){", """function pauseAlert(){
 return S.paused&&!S.locked&&!S.menuRestricted?alertBox('Capture paused','New copies aren’t saved.',btn('Resume','pause-capture','','btn small'),'pause','pause-alert caution'):''
}
function restoredMenu(){""")
    edit("${reminder(true)}${cleanupAlert(true)}${S.detected?recordingBanner():''}", "${reminder(true)}${cleanupAlert(true)}${S.detected?recordingBanner():''}${pauseAlert()}")

    # People name their own rules, so a name can carry private text.
    edit("const fName=(id,config=prefs())=>id==='all'?'All':id==='audio'&&config.filterId!=='basic'?'Audio':item('filters',id)?.name||'Filter';", """const namesHidden=()=>S.hideNames||S.masked||S.detected;
const hiddenName=(type,it)=>it?.custom&&namesHidden()?(type==='filters'?'Custom filter':'Custom transform'):'';
const setupHiddenName=(type,id)=>S.page==='setup'?hiddenName(type,item(type,id)):'';
const fName=(id,config=prefs())=>setupHiddenName('filters',id)||(id==='all'?'All':item('filters',id)?.name||'Filter');""")
    # Sample previews run unmasked, so they carry the decision of the page around them.
    edit("S={...prior,rows,", "S={...prior,hideNames:namesHidden(),rows,")
    edit("S={...prior,example:true,", "S={...prior,hideNames:namesHidden(),example:true,")
    edit("const tName=id=>", "const tName=id=>setupHiddenName('transforms',id)||")
    edit("command(t.symbol,t.name,'apply-transform'", "command(t.symbol,tName(t.id),'apply-transform'")
    edit("const shortcutName=(type,it)=>type==='filters'&&it.id==='audio'?'Audio / Music':it.name;",
         "const shortcutName=(type,it)=>hiddenName(type,it)||it.name;")
    edit(" if(it.custom)return it.description;", " if(it.custom)return namesHidden()?'':it.description;")
    edit("&&[t.name,t.description,t.group,describe(t),", "&&[...(mode==='draft'&&hiddenName(type,t)?[]:[t.name,t.description,t.group]),describe(t),")
    edit("name=type==='filters'&&it.id==='audio'?'Audio / Music':it.name;\n  const permitted",
         "name=mode==='draft'?shortcutName(type,it):it.name;\n  const permitted")
    edit("everything(id).some(it=>lower(it.name).includes(q))", "everything(id).some(it=>!hiddenName(id,it)&&lower(it.name).includes(q))")

    # Paste on click names a row or card click. Delivery to another app has its own name.
    edit("setting('auto','Paste on click','Send all", "setting('auto','Paste into active app','Send all")
    edit('["permissions","paste","Paste on click",', '["permissions","paste","Paste into active app",')
    edit('"Paste on click or copy to the clipboard"', '"Paste into active app or copy to the clipboard"')
    edit('    ["view","rows","Row limit and item icons","Quick strip","rows scroll"],', '''    ["view","rows","Row limit and item icons","Quick strip","rows scroll"],
    ["view","strip-paste","Paste on click","Quick strip","card select only"],
    ["view","strip-peek","Automatic Peek","Quick strip","preview card arrow keys"],''')
    edit("S.viewTab=/row buttons", "S.viewTab=group==='Quick strip'?'strip':/row buttons")
    edit("'Capture checks the system decision before reading a new copy.'", """cfg().clipboard==='Ask'
        ?'macOS is set to ask, so CopyFrost reads nothing. Choose Allow in System Settings to save new copies.'
        :'Capture checks the system decision before reading a new copy.'""")
    return source
