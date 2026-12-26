// Copyright (C) 2026 CopyFrost. SPDX-License-Identifier: GPL-3.0-or-later
// User interactions and sample states share the same in-memory settings and setup draft.
const cfPresets=['fox','paws','clipboard'];
const cfEvents=['capture','paste','copy','pin','unpin','delete','lock','unlock','pause','resume','warning'];
const cfPreset=c=>cfPresets.includes(c?.menuSymbol)?c.menuSymbol:'fox';
const cfAnimations=c=>c?.animateMenu!==false;
const cfConfig=()=>S.page==='setup'&&S.wiz?S.wiz.config:prefs();
const cfMenuGroup=(c,scope)=>'<div class="cf-'+scope+'-symbol" translate="no" lang="en">'+
  cfSymbols.picker(cfPreset(c),scope,cfAnimations(c))+'</div>';
function cfPreviewMarkup(m){
 const c=cfConfig(),preset=cfPreset(c),action=cfEvents.includes(m.action)?m.action:'capture';
 return '<div class="cf-preview-dialog" translate="no" lang="en">'+
   cfSymbols.preview(preset,action,cfAnimations(c))+'</div>'
}
function cfPreviewReady(target,changed){
 const box=target.querySelector('.cf-preview-dialog');
 if(!box)return;
 box.querySelector('.cf-preview')?.setAttribute('aria-modal','true');
 cfSymbols.bind(box);
 if(changed)box.querySelector('[data-do="cf-close"]')?.focus({preventScroll:true});
 cfSymbols.replay(box)
}
function cfSyncSavedSymbol(v){
 if(!S.savedDraft)return;
 S.savedDraft.config.menuSymbol=v;
 S.savedDraft.symbolBaseline=v
}
function cfAct(button,a,v){
 const c=cfConfig();
 if(a==='cf-choose'&&cfPresets.includes(v)){
  if(S.page!=='setup'&&cfPreset(c)!==v)cfSyncSavedSymbol(v);
  c.menuSymbol=v;
  const zone=button.closest('.cf-setup-symbol')?'setup':'general';
  render(true);
  const selected=document.querySelector('.cf-'+zone+'-symbol [data-do="cf-choose"][data-v="'+v+'"]');
  selected?.focus({preventScroll:true});
  if(zone==='general')cfSettingsPicker();
  return
 }
 if(a==='cf-open'){modal('cf-preview',{action:'capture'});return}
 if(a==='cf-close'){cancelModal();return}
 if(a==='cf-history-gate'){
  S.menuRestricted=false;go('history');notice('Authentication is simulated in this example.');return
 }
 if(a==='cf-play'&&S.modal?.name==='cf-preview'&&cfEvents.includes(v)){
  const box=button.closest('.cf-preview-dialog');
  if(S.modal.action===v){cfSymbols.replay(box);return}
  const index=[...box.querySelectorAll('[data-do="cf-play"]')].indexOf(button);
  S.modal.action=v;
  paintOverlay();
  const actions=$$('#overlay [data-do="cf-play"]');
  actions[index]?.focus({preventScroll:true})
 }
}
function cfPaper(tone){
 const set=(element,mode)=>element?.style.setProperty('--cf-illustration','url("'+sourceFor(mode+'-paper-fox')+'")');
 document.documentElement.dataset.cfTone=tone;
 $('#desktop').toggleAttribute('data-cf-desktop',new URLSearchParams(location.search).get('example')==='desktop');
 set($('#desktop .sky'),macTone());
 for(const area of $$('.app-surface'))set(area,tone)
}
function cfEmptyPreview(){
 const searched=Boolean(S.query)||S.chip!=='all';
 return '<aside class="preview cf-empty">'+art(displayTone())+'<strong>Preview</strong><p>'+
  (searched?'Select an item to see it here.':'Your first saved item will appear here.')+'</p></aside>'
}
function cfMenuGlyph(){
 const state=S.locked||S.menuRestricted?'lock':S.dbFull?'warning':S.paused?'pause':
  S.detected?'record':S.masked?'mask':'';
 return cfSymbols.status(cfPreset(prefs()),state)
}
let cfPlayback;
function cfSignal(action){
 cfPlayback?.finish();
 const anchor=qMenu(),settings=prefs();
 if(!anchor||!cfEvents.includes(action)||!cfAnimations(settings))return;
 if((S.locked&&action!=='lock')||S.menuRestricted||(action==='resume'&&S.dbFull))return;
 const mark=cfPreset(settings),duration=action==='copy'||action==='capture'?350:520;
 const run={finish(){
  if(cfPlayback!==run)return;
  cfPlayback=null;
  clearTimeout(run.end);
  if(run.frame!=null)cancelAnimationFrame(run.frame);
  if(anchor.isConnected&&anchor===qMenu())anchor.innerHTML=cfMenuGlyph()
 }};
 cfPlayback=run;
 const start=performance.now(),motion=matchMedia('(prefers-reduced-motion: reduce)');
 const draw=now=>{
  if(cfPlayback!==run)return;
  if(!anchor.isConnected||cfPreset(prefs())!==mark||!cfAnimations(prefs()))return run.finish();
  const phase=Math.min(1,Math.max(0,(now-start)/duration));
  if(phase===1)return run.finish();
  anchor.innerHTML=cfSymbols.glyph(mark,action,22,motion.matches?1:phase);
  if(!motion.matches)run.frame=requestAnimationFrame(draw)
 };
 // A background window may receive no animation frames. Always end on the current state.
 run.end=setTimeout(run.finish,duration);
 draw(start)
}
function qMenu(){return document.querySelector('#menubar .menu-icon')}
function cfSettingsPicker(){
 if(S.page!=='settings'||settingsPart('settings')!=='startup')return;
 const area=$('.settings-body'),picker=area?.querySelector('.cf-general-symbol');
 if(!picker)return;
 const frame=picker.getBoundingClientRect();
 const bounds=area.getBoundingClientRect();
 if(frame.bottom>bounds.bottom-16)area.scrollTop+=frame.bottom-bounds.bottom+18;
 if(frame.top<bounds.top)area.scrollTop+=frame.top-bounds.top-14
}
function cfMotionCard(){
 const name=cfSymbols.title(S.motion);
 return macWindow('CopyFrost · '+name,cfSymbols.matrix(S.motion),'cf-sheet')
}
function cfScene(id){
 if(id==='cf-menu-auth'){
  S.menuRestricted=true;S.modal=null;S.locked=false;S.paused=false;
  S.reminder=false;S.detected=false;S.dbFull=false;
  go('menu');setHash(id);return true
 }
 const match=/^cf-(general|setup|motion)-(fox|paws|clipboard)(?:-(capture|pin))?$/.exec(id);
 if(match){
  const [,where,preset,action]=match;
  S.modal=null;S.popup=null;S.motion=null;
  if(where==='motion'){
   S.page='icon';S.motion=preset;render()
  } else if(where==='setup'){
   startSetup(false);S.step=S.wiz.step=3;
   S.wiz.config.menuSymbol=preset;render()
  } else{
   prefs().menuSymbol=preset;showPart('settings','startup');cfSettingsPicker()
  }
  setHash(id);
  if(where==='general')cfSettingsPicker();
  if(action&&where!=='motion')modal('cf-preview',{action});
  return true
 }
 if(id==='cf-symbol-search'||id==='cf-symbol-search-result'){
  S.modal=null;S.motion=null;
  if(id.endsWith('-result')){prefs().menuSymbol='paws';showPart('settings','startup');cfSettingsPicker()}
  else{go('view');S.settingsQuery='menu bar symbol';S.searchIndex=0;render()}
  setHash(id);if(id.endsWith('-result'))cfSettingsPicker();return true
 }
 if(id==='cf-history-empty'||id==='cf-history'||id==='cf-history-search'||id==='cf-about'){
  if(id==='cf-about')go('about');
  else{
   matchedScene('history');
   if(id.endsWith('-empty')){S.rows=[];S.removed=[];S.selected=null;S.query=''}
   if(id.endsWith('-search')){
    S.query='review';
    const panel=S.geometry.frames.side;
    if(panel)panel.width=670
   }
   S.mode='side';S.chip='all';render()
  }
  setHash(id);return true
 }
 return false
}
function cfReviewLinks(){
 const links=['<a href="#cf-general-fox">Menu bar symbol</a>','<a href="#cf-setup-fox">Setup</a>'];
 for(const preset of cfPresets)links.push('<a href="#cf-motion-'+preset+'">'+cfSymbols.title(preset)+' motion</a>');
 return '<nav class="cf-review-links" aria-label="Menu bar examples">'+links.join(' · ')+'</nav>'
}
