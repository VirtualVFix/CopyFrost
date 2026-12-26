// SPDX-License-Identifier: GPL-3.0-or-later
// Runs inside the gallery closure. Reuse its filters, selection model and modal handling.
let studioRoute='history',studioSymbol='fox';
function setStudioSymbol(key){
 key=key==='paws'?'paw':key;
 if(studioSymbol===key)return;
 studioSymbol=key;
 document.dispatchEvent(new CustomEvent('studio-symbol',{detail:key}))
}
function reviewUnpinned(){
 if(S.page!=='cleanup'||S.modal||cleanRestricted())return;
 const unpinnedScope={...cleanupCriteria(),omit:[]};
 const selection=cleanupSnapshot(unpinnedScope);
 if(selection)modal('cleanup-review',{selection,unpinnedScope})
}
function cleanupSettings(){
 if(cleanRestricted())return `<div class="page-heading"><h1>Clean Up History</h1></div>
  ${alertBox('History is protected','Unlock and turn off masking to review records.','','lock')}`;
 const c=S.clean,items=ordered(),unpinned=items.filter(r=>!r.pinned).length;
 const remove=btn('Remove unpinned records…','clean-unpinned','','btn small red-text',
   'Remove unpinned records across all filters',disabled(!unpinned));
 return `<div class="page-heading"><div><h1>Clean Up History</h1>
  <p>${cleanCount(items.length)} in History${S.dbFull?dot+'Not enough storage. Saving is paused.':''}</p></div>
  ${primary('Review selection…','clean-review','',!cleanMatches(c).selected.length)}</div>
 <div class="cleanup-columns">
  <div class="cleanup-filters" data-scroll="cleanup-filters">${cleanupFields(c)}</div>
  <section class="field-group cleanup-matches"><h3>Matching records</h3>
   <div class="card cleanup-preview">${cleanPreview(c)}</div>
  </section>
 </div>
 ${group('Unpinned records',row(cleanCount(unpinned)+' across all filters',remove,
   'Review all unpinned records, regardless of the selection above. Pinned records stay in History.'))}`
}
function finishCleanup(count,full){
 S.dbFull=false;S.cleanPage=0;
 S.cleanReceipt={count,full,left:ordered().length};
 // Keep filters and clear the checked rows so a second review is intentional.
 S.clean.omit=ordered().map(r=>r.id);
 S.modal={name:'cleanup-done'};render(true);setHash('cleanup-done')
}
function cleanupReceipt(){
 const {count,left,full}=S.cleanReceipt;
 const status=S.paused?'Saving new copies stays paused.':'New copies are saved automatically.';
 return `<section class="sheet cleanup-review" role="dialog" aria-modal="true" aria-labelledby="receipt-title" aria-describedby="receipt-message">
 <header>${tile('check-circle','#279750','big')}<h2 id="receipt-title">${cleanCount(count)} removed</h2></header>
 <div class="sheet-body"><p id="receipt-message">${cleanCount(left)} left in History. No original files were deleted.</p>
 <p>${full?'Storage is available in this example. ':''}${status}</p></div>
 <footer class="sheet-foot">${grow}${primary('Done','clean-done')}</footer></section>`
}
function protectedReview(snap){
 return `<section class="sheet cleanup-review" role="alertdialog" aria-modal="true" aria-labelledby="protected-title">
 <header><h2 id="protected-title">Delete protected records?</h2></header>
 <div class="sheet-body"><p>Your selection includes ${snap.protectedCount} protected ${snap.protectedCount===1?'record':'records'}. Deleting the selection cannot be undone. Original files and the current clipboard stay unchanged.</p></div>
 <footer class="sheet-foot">${btn('Cancel','cancel-modal')}${grow}${btn('Delete '+cleanCount(snap.n),'clean-confirm','','btn destructive')}</footer></section>`
}
let studioBuild={profile:'debug',flags:{}};
function featuresForScene(id){
 if(/^(setup-delivery|(match|feature)-(click-history|click-menu|paste-refresh|pasted|manual-copy))$/.test(id))return ['paste'];
 if(/^(telemetry(?:-off)?|feature-(settings-telemetry|telemetry-.+))$/.test(id))return ['telemetry'];
 if(/^(logs|feature-settings-logs|context-logs-older)$/.test(id))return ['logs'];
 if(['help-feedback','help-bug','help-feature'].includes(id))return [id.slice(5)];
 if(id==='filter-builder')return ['filters'];
 if(/^filter-(code|limit)$/.test(id))return ['filters','code'];
 if(/^(transform-code|feature-(program|program-denied|program-budget|editor-code))$/.test(id))return ['transforms','code'];
 if(/^(transform-builder|feature-(new-transform|recipe-limits|recipe-error|recipe-limit|color-recipe|service-error))$/.test(id))return ['transforms'];
 return []
}
function studioEnabled(key,build=studioBuild){
 const entry=flagDefinitions[key];
 if(!entry)return false;
 if(build.profile==='debug')return build.flags?.[key]!==false;
 return entry.release&&(build.flags?.[key]??!!entry.releaseDefault)===true
}
function sceneAvailable(id,build=studioBuild){
 return featuresForScene(id).every(key=>studioEnabled(key,build))
}
// Debug marks what a Release build leaves out. Automatic paste is in both.
function debugScene(id){return featuresForScene(id).some(key=>!flagDefinitions[key].releaseDefault)}
function canPaste(){return studioEnabled('paste')}
const catalog=[];
function addScene(id,title,group,note=''){
 if(id&&!catalog.some(x=>x.id===id))catalog.push({id,title,group,note,requires:featuresForScene(id)})
}
for(const [id,title,note] of [
 ['match-history','History','Select a record to read its preview. Try Space to peek, drag the divider or open More.'],
 ['help-menu','Help menu','Find guides, feedback forms, the App Store listing and project links.'],
 ['match-menu','Status menu','Open a recent record or change capture settings without opening History.'],
 ['edit-from-peek','History · Edit in Peek','Edit the expanded record in place. Save or cancel to return to the same selection.'],
 ['strip-edit-peek','Quick strip · Edit in Peek','Keep the strip and selected card visible while editing the expanded content.'],
 ['strip-auto-peek','Quick strip · Automatic Peek','Click a card or move with the arrow keys to preview. Space closes Peek and Return uses the selected item.'],
 ['match-strip','Quick strip','Use the compact horizontal list and inspect a record with Space.'],
 ['settings','Settings','Choose a section or search for a setting by name or alias.'],
 ['preferences-capture-limits','History & limits','Adjust the unpinned capacity or open manual cleanup.'],
 ['history-limit-reduce','History limit · 500 to 100','Apply a lower limit to 500 unpinned items and 10 pins.'],
 ['history-limit-review','History limit · Review removal','Review 400 affected items, including four protected records.'],
 ['cleanup-2000','Cleanup · 2,000 items','Remove items older than one month. The 25 recent items stay in History.'],
 ['cleanup','Clean Up History','Filter 25 sample records. Pins start excluded. Protected items start unchecked.'],
 ['setup','Setup','Review the seven steps. Choices remain staged until you finish.'],
 ['about','About','Check the app identity, version and acknowledgements.']
])addScene(id,title,'Start here',note)
for(const key of ['feedback','bug','feature','start','faq','rate','website']){
 const topic=helpTopics[key];
 addScene('help-'+key,helpTitle(topic),'Help',topic.note)
}
addScene('cleanup-2000-review','Cleanup · Review 2,000 items','Cleanup & wildcards','Check the count, dates and selected items before deleting.');
addScene('cleanup-2000-done','Cleanup · 2,000 items removed','Cleanup & wildcards','Sample receipt with 25 items remaining. No real records have been deleted.');
for(const [key,title,group,id] of atlasEntries){
 if(id&&group!=='native'&&id!=='icon')addScene(id,title.replace('Full database','Not enough storage'),atlasTabs.find(t=>t[0]===group)?.[1]||group)
}
for(const [group,entries] of approved.groups){
 for(const [key,,,title,note] of entries){
  addScene((matchingViews.has(key)?'match-':'feature-')+key,title,group,note)
 }
}
addScene('telemetry','Telemetry · Sample data','Settings','Explore seven days of synthetic totals. Change the period or switch to Features. This example does not collect real activity.');
addScene('telemetry-off','Telemetry · Off','Settings','Collection starts off. Turn it on to try an empty chart. The populated example is available separately.');
for(const [key,title] of settingTabs)addScene(key,title,'Settings')
for(const [key,title] of sections)if(key!=='icon')addScene(key,title,'Overview')
for(const [id,title] of [
 ['setup-strip','Setup · Quick strip'],['review-strip','Review · Quick strip'],['updates-strip','What’s New · Quick strip']
])addScene(id,title,'Layouts','Compare the strip inside the available preview area. Only complete cards occupy a row.');
addScene('media-folders','Separate image and video folders','Settings','Pictures supplies images. Movies supplies videos. Try changing either list independently.');
addScene('history-color-bar','History · Color bar','Layouts','Compare the leading type indicator with the numbered rows.');
function appearance(theme,artwork,wall,symbol='fox'){
 studioSymbol=symbol;
 prefs().menuSymbol=symbol==='paw'?'paws':symbol;
 systemPreview=theme==='system'?'auto':theme;
 S.prefs.appearance=theme;
 appearancePrefs().appearance=theme;
 for(const t of ['dark','light']){
  A[t+'-app-icon']='copyfrost/'+artwork+'-'+t+'.png';
  A[t+'-paper-fox']='copyfrost/'+wall+'-'+t+'.png'
 }
 document.documentElement.style.setProperty('--studio-icon','url("'+A[macTone()+'-app-icon']+'")');
 document.documentElement.style.setProperty('--wall','url("copyfrost/'+wall+'-'+macTone()+'.png")')
}
window.studio={
 catalog,
 route:()=>S.modal?.name==='support'?'help-'+S.modal.key:S.popup==='bar-help'?'help-menu':S.page==='cleanup'?designPair(studioRoute).slice(6):studioRoute,
 state:()=>[S.page,S.modal?.name==='support'?S.modal.phase:null,S.modal?.busy?'removing':S.modal?.protectedOK?'protected review':S.modal?.name||S.popup,
  S.page==='features'?S.feature:S.page==='history'?S.mode:S.page==='setup'?'step '+(S.step+1):S.page==='cleanup'?S.cleanReceipt?'receipt':'selection':S.parts?.[S.page]].filter(Boolean).join(' · '),
 show(id,...theme){
  studioBuild=theme[4]||{profile:'debug',flags:{}};
  debugReview=studioBuild.profile==='debug';
  if(!sceneAvailable(id))id='settings';
  studioRoute=id;S=freshState();
  appearance(...theme);
  if(id==='telemetry'||id==='telemetry-off'||id==='feature-settings-telemetry'||id.startsWith('feature-telemetry-')){
   if(id==='telemetry'||id.startsWith('feature-telemetry-'))S.usageSample=id==='telemetry'?'types':id.slice('feature-telemetry-'.length);
   go('telemetry');setHash(id);return
  }
  if(id.startsWith('help-')){
   go('history',true);
   if(id==='help-menu')showHelpMenu();else openHelpTopic(id.slice(5));
   return
  }
  if(id==='history-limit-review'||id==='history-limit-reduce')return limitExample(id==='history-limit-review');
  if(id.startsWith('cleanup-2000'))return largeCleanupExample(id);
  if(id==='edit-from-peek'||id==='strip-edit-peek'){
   openPeekEditorExample(id==='strip-edit-peek');setHash(id);return
  }
  if(id==='strip-auto-peek'){
   setLayout(prefs(),'strip');setStripAction(prefs(),'peek');
   resetSelection('note');go('history',true);chooseRecord('note');setHash(id);return
  }
  if(id==='media-folders'){
   Object.assign(prefs(),{watch:true,watchVideo:true,folders:['Pictures'],videoFolders:['Movies']});
   showPart('capture','media');setHash(id);return
  }
  if(id==='history-color-bar'){
   prefs().indicator='bar';go('history',true);setHash(id);return
  }
  if(id==='setup-strip'||id==='review-strip'){
   startSetup(true);S.step=id==='setup-strip'?3:6;
   setLayout(S.wiz.config,'strip');S.wiz.config.rows=S.step===3?1:2;
   render();setHash(id);return
  }
  if(id==='updates-strip'){
   prefs().rows=2;go('updates');selectSlide(4);S.slideDraft='strip';
   render();setHash(id);return
  }
  navigate(id);
 },
 debug:()=>debugReview,
 available:sceneAvailable,
 toggleDebug(){
  const next=debugReview?'release':'debug';
  const page=S.page==='features'?'feature-'+S.feature:S.page;
  this.show(page,prefs().appearance,'ice-fold','folded-tail',studioSymbol,{profile:next,flags:{}})
 },
 theme(...options){appearance(...options);render(true)}
};
