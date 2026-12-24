// SPDX-License-Identifier: GPL-3.0-or-later
// Pagination is presentation state. The signed-off selection still covers every page.
const cleanupPageSize=50;
function cleanupPage(rows,owner,action){
 const last=Math.max(0,Math.ceil(rows.length/cleanupPageSize)-1);
 const index=owner.cleanPage=Math.min(last,Math.max(0,owner.cleanPage||0));
 const start=index*cleanupPageSize,end=Math.min(start+cleanupPageSize,rows.length);
 const pageButton=(label,page,title)=>btn(label,action,page,'btn small',title,disabled(page<0||page>last||index===page));
 const nav=last?`<nav class="cleanup-pages" aria-label="Record pages">
 <span aria-live="polite">${cleanNumber(start+1)}–${cleanNumber(end)} of ${cleanNumber(rows.length)}</span>${grow}
 ${pageButton('«',0,'First page')}${pageButton('‹',index-1,'Previous page')}
 ${pageButton('›',index+1,'Next page')}${pageButton('»',last,'Last page')}</nav>`:'';
 return {rows:rows.slice(start,end),nav}
}
function changeCleanupPage(action,page){
 const review=action==='clean-review-page';
 if(!Number.isInteger(page)||review!==!!S.modal||review&&(S.modal.name!=='cleanup-review'||S.modal.busy))return;
 const root=review?$('#overlay'):$('#stage .cleanup-preview');
 const label=document.activeElement.getAttribute('aria-label');
 if(review){
  S.modal.cleanPage=page;
  paintOverlay();
  root.querySelector('.clean-confirmed').open=true;
 }else{
  S.cleanPage=page;
  cleanupRefresh()
 }
 const buttons=[...root.querySelectorAll('.cleanup-pages button:enabled')];
 (buttons.find(b=>b.getAttribute('aria-label')===label)||buttons[0])?.focus()
}
function cleanupImpact(count){
 const total=ordered().length,left=total-count;
 return `<div class="cleanup-impact">
 <div><strong>${cleanNumber(count)}</strong> to delete</div>
 <div><strong>${cleanNumber(left)}</strong> to keep</div>
 <div aria-hidden="true"><span style="width:${100*count/total}%"></span></div></div>`
}
function removalProgress(){
 return `<section class="sheet cleanup-review" role="dialog" aria-modal="true" aria-labelledby="removing-title" tabindex="-1">
 <header><h2 id="removing-title">Removing ${cleanCount(S.modal.selection.n)}…</h2></header>
 <div class="sheet-body" role="status"><progress aria-label="Removing History records"></progress>
 <p>Original files and your current clipboard stay unchanged.</p></div></section>`
}
function startLargeRemoval(){
 const pending=S.modal;
 if(pending.name!=='cleanup-review'||pending.busy)return;
 pending.busy=true;paintOverlay();
 $('#overlay [role=dialog]').focus();
 // Hold the preview long enough to inspect it. Never apply a callback to a reset example.
 setTimeout(()=>{
  if(S.modal!==pending)return;
  if(cleanRestricted()){cancelModal();render();return}
  cleanupCommit()
 },1500)
}
function largeCleanupExample(id){
 archiveDemo();
 prefs().limit=5000;
 const now=Date.now();
 // Recent, pinned and protected rows are kept by the initial time filter.
 S.rows.forEach((r,i)=>{r.capturedAt=now-(i+1)*3600000;r.ago=(i+1)+' hr'});
 const samples=['text','link','code','data'].map(kind=>sampleRows.find(r=>r.k===kind&&!cleanSensitive(r)));
 for(let i=0;i<2000;i++){
  const n=String(i+1).padStart(4,'0'),sample=samples[i%4],days=35+Math.floor(i/20);
  const title=['Meeting notes','Reading list','Code example','Project data'][i%4]+' · '+n;
  const text=['Planning notes '+n,'https://example.org/reading/'+n,'let sample = '+i,JSON.stringify({sample:i})][i%4];
  S.rows.push({...sample,id:'bulk-'+n,name:title,text,source:['Notes','Safari','Xcode','Numbers'][i%4],
   number:0,pinned:false,protected:false,proxy:false,ago:days+' days',capturedAt:now-days*86400000-i*60000})
 }
 cleanupOpen();
 Object.assign(S.clean,{period:'older',age:'month'});
 if(id==='cleanup-2000-done'){
  S.rows=S.rows.filter(row=>!row.id.startsWith('bulk-'));
  finishCleanup(2000,false)
 }else{
  render();
  if(id==='cleanup-2000-review')cleanAction('clean-review')
 }
 setHash(id)
}
