// SPDX-License-Identifier: GPL-3.0-or-later
// A proposed limit always applies to the whole simulated History, regardless of filter.
function limitExample(review){
 const kinds=['text','link','code','data'];
 const templates=kinds.map(k=>sampleRows.find(r=>r.k===k&&!cleanSensitive(r)));
 const now=Date.now();
 S.rows=Array.from({length:510},(_,i)=>{
  const pinned=i<10, n=pinned?i+1:i-9, index=n%4;
  const protectedItem=!pinned&&n%100===0&&n>100;
  const title=(pinned?'Pinned note':protectedItem?'Protected item':['Note','Link','Code sample','Data sample'][index])+' '+String(n).padStart(3,'0');
  const seen=now-i*3600000;
  return {...templates[pinned?0:index],id:'capacity-'+i,pinned,number:i<9?i+1:0,
   k:protectedItem?'secret':pinned?'text':kinds[index],protected:protectedItem,
   name:title,source:protectedItem?'':pinned?'Notes':['Notes','Safari','Xcode','Numbers'][index],
   text:protectedItem?'':pinned?title:[title,'https://example.org/'+n,'let index = '+n,JSON.stringify({n})][index],
   ago:i+' hr',capturedAt:seen,lastSeenAt:seen,proxy:false}
 });
 S.selected=S.rows[0].id;
 prefs().limit=500;
 showPart('capture','limits');
 const root=$('#stage .approved-surface').shadowRoot;
 const field=root.getElementById('cr-max');
 field.value='100';
 field.dispatchEvent(new Event('input',{bubbles:true}));
 if(review)root.querySelector('[data-do=apply-limit]').click();
 setHash(review?'history-limit-review':'history-limit-reduce')
}
function limitPlan(limit,now){
 const all=ordered();
 // The reference date anchors relative sample times until confirmation. A drag
 // changes display order only. SQLite chooses the earliest last_seen_at, then id.
 const rows=all.filter(r=>!r.pinned).map(row=>({
  row,seen:Number.isFinite(row.lastSeenAt)?row.lastSeenAt:captureTime(row,now)
 })).sort((a,b)=>a.seen-b.seen||(a.row.id<b.row.id?-1:a.row.id>b.row.id?1:0));
 const victims=rows.slice(0,Math.max(0,rows.length-limit)).map(item=>item.row);
 const check=JSON.stringify([prefs().limit,limit,prefs().authOpen,prefs().authSecrets,
  rows.map(({row:r,seen})=>[r.id,r.revision,seen,r.capturedAt,cleanKind(r)])]);
 return {check,limit,count:rows.length,pins:all.length-rows.length,victims}
}
function reviewLimit(limit){
 if(S.modal||!['capture','setup'].includes(S.page))return;
 if(cleanRestricted())return notice('Unlock History and turn off masking to review the affected items.');
 const now=Date.now(),plan=limitPlan(limit,now);
 if(!plan.victims.length)return;
 const dates=plan.victims.map(r=>captureTime(r,now));
 plan.dateRange=cleanDate(Math.min(...dates))+' – '+cleanDate(Math.max(...dates));
 plan.protectedCount=plan.victims.filter(cleanSensitive).length;
 plan.verify=!!(prefs().authOpen||(plan.protectedCount&&prefs().authSecrets));
 modal('capacity-review',{plan,referenceTime:now,origin:S.page,draft:S.wiz})
}
function limitReviewPanel(){
 const {plan,verify}=S.modal;
 if(cleanRestricted())return confirmation('Review unavailable','Unlock History and turn off masking to review the limit.','cancel-modal','','Cancel');
 const n=plan.victims.length;
 if(verify)return `<section class="sheet cleanup-review" role="alertdialog" aria-modal="true" aria-labelledby="verify-limit">
  <header>${tile('lock','#1780e2','big')}<h2 id="verify-limit">Verify to apply the limit</h2></header>
  <div class="sheet-body"><p>Simulated authentication for removing ${cleanCount(n)}, including ${plan.protectedCount} protected. No device credentials are used.</p></div>
  <footer class="sheet-foot">${btn('Cancel','cancel-modal')}${grow}${btn('Verify and apply','capacity-confirm','','btn destructive')}</footer></section>`;
 const page=cleanupPage(plan.victims,S.modal,'capacity-page');
 return `<section class="sheet cleanup-review" role="alertdialog" aria-modal="true" aria-labelledby="limit-title" aria-describedby="limit-warning">
  <header>${tile('history','#d88122','big')}<h2 id="limit-title">Reduce History to ${cleanNumber(plan.limit)} unpinned items?</h2></header>
  <div class="sheet-body">
  <p>Remove the ${cleanNumber(n)} least recently seen unpinned ${n===1?'item':'items'}. Keep ${cleanNumber(plan.limit)} unpinned and ${cleanNumber(plan.pins)} pinned.</p>
  ${cleanupImpact(n)}
  <dl><dt>History limit</dt><dd>${cleanNumber(prefs().limit)} → ${cleanNumber(plan.limit)}</dd>
  <dt>Captured</dt><dd>${plan.dateRange}</dd><dt>Types</dt><dd>${esc(cleanBreakdown(plan.victims))}</dd>
  <dt>Protected</dt><dd>${cleanNumber(plan.protectedCount)}${plan.verify?' · Verification required':''}</dd></dl>
  <details class="clean-confirmed"${n<=3?' open':''}><summary>Records to remove (${cleanNumber(n)})</summary>
   <div tabindex="0" role="group" aria-label="Records to remove">${page.rows.map(r=>`<div><b>${cleanSensitive(r)?'Protected item':esc(r.name||displayKind(r))}</b><small>${cleanSensitive(r)?'Protected':esc(r.source)} · ${cleanDate(captureTime(r,S.modal.referenceTime))}</small></div>`).join('')}</div>
   ${page.nav}</details>
  <p class="clean-warning" id="limit-warning">Original files and your clipboard stay unchanged. Removal cannot be undone.</p></div>
  <footer class="sheet-foot">${btn('Cancel','cancel-modal')}${grow}${btn('Apply and remove '+cleanNumber(n),'capacity-confirm','','btn destructive')}</footer></section>`
}
function capacityAction(action,value){
 const m=S.modal;
 if(m?.name!=='capacity-review')return;
 if(action==='capacity-page'){
  if(m.verify)return;
  m.cleanPage=Number(value);paintOverlay();
  $('#overlay .clean-confirmed').open=true;
  $('#overlay .clean-confirmed [role=group]').focus();
  return
 }
 const plan=m.plan;
 const setup=m.origin==='setup';
 const proposed=setup?S.wiz?.config.limit:Number($('#stage .approved-surface')?.shadowRoot?.getElementById('cr-max')?.value);
 if(cleanRestricted()||S.page!==m.origin||(setup&&m.draft!==S.wiz)||proposed!==plan.limit||
    plan.check!==limitPlan(plan.limit,m.referenceTime).check){
  cancelModal();render(true);notice('History changed. Review the limit again.');return
 }
 if(plan.verify&&!m.verify){
  m.verify=true;paintOverlay();$('#overlay [data-do=cancel-modal]').focus();return
 }
 const ids=new Set(plan.victims.map(r=>r.id));
 S.removed=unique([...S.removed,...ids]);
 if(ids.has(S.selected))resetSelection(ordered()[0]?.id||'');
 S.revealed=false;S.peek=null;
 cancelModal();
 if(setup)commitSetup();
 else {prefs().limit=plan.limit;render(true)}
 notice('History limit set to '+cleanNumber(plan.limit)+'. '+cleanCount(ids.size)+' removed. '+cleanCount(ordered().length)+' remaining.')
}
