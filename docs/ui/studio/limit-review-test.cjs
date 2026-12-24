// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const root=()=>get('.approved-surface').shadowRoot;
 const saved=()=>root().getElementById('cr-saved-limit').textContent;
 const apply=()=>root().querySelector('[data-do=apply-limit]').click();
 const choose=(action,value)=>get('[data-do="'+action+'"][data-v="'+value+'"]').click();
 const settings=()=>{get('.menu-icon').click();choose('route','settings')};
 const capture=()=>choose('settings-route','capture');
 const draft=limit=>{
  const field=root().getElementById('cr-max');
  field.value=String(limit);
  field.dispatchEvent(new f.Event('input',{bubbles:true}))
 };
 show('history-limit-reduce');
 assert.match(saved(),/500 · 500 unpinned · 10 pinned/);
 assert.equal(root().getElementById('cr-max').value,'100');
 assert.match(root().getElementById('cr-limit-msg').textContent,/400 oldest/);
 apply();
 assert.equal(d.activeElement.dataset.do,'cancel-modal');
 assert.match(get('#limit-title').textContent,/100 unpinned/);
 assert.match(get('.cleanup-impact').textContent,/400 to delete/);
 assert.match(get('.cleanup-impact').textContent,/110 to keep/);
 assert.match(get('#overlay dl').textContent,/4 · Verification required/);
 assert.match(get('#overlay dl').textContent,/Captured.*Types/);
 assert.match(get('.clean-confirmed').textContent,/Protected item/);
 assert.equal(d.querySelectorAll('.clean-confirmed b').length,50);
 get('.clean-confirmed summary').click();
 get('[data-do=capacity-page][aria-label="Last page"]').click();
 assert.ok(get('.clean-confirmed').open);
 assert.match(get('.cleanup-pages').textContent,/351–400 of 400/);
 d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Escape',bubbles:true}));
 assert.ok(get('#overlay').hidden);
 assert.match(saved(),/500 · 500 unpinned · 10 pinned/);
 apply();click('capacity-confirm');
 assert.ok(get('#verify-limit'));click('cancel-modal');
 assert.match(saved(),/500 · 500 unpinned · 10 pinned/);
 show('history-limit-review');
 click('capacity-confirm');click('capacity-confirm');
 assert.match(saved(),/100 · 100 unpinned · 10 pinned/);
 assert.equal(root().getElementById('cr-max').value,'100');
 assert.ok(root().querySelector('[data-do=apply-limit]').disabled);
 get('[data-do=settings-route][data-v=cleanup]').click();
 assert.match(get('.tab-cleanup .page-heading').textContent,/110 items in History/);
 assert.match(get('.clean-bar strong').textContent,/100 items matched/);

 // A changed target invalidates the pending verification even when History is untouched.
 show('history-limit-review');click('capacity-confirm');
 draft(120);click('capacity-confirm');
 assert.ok(get('#overlay').hidden);
 assert.match(saved(),/500 · 500 unpinned · 10 pinned/);
 assert.match(get('#toast').textContent,/Review the limit again/);

 // Setup stays in draft through the removal review and any required verification.
 show('history-limit-reduce');get('.menu-icon').click();click('replay');
 choose('wiz-step','4');
 const limit=get('[data-change=wiz-limit]');
 limit.value='100';limit.dispatchEvent(new f.Event('change',{bubbles:true}));
 choose('wiz-step','6');click('finish');
 assert.match(get('#limit-title').textContent,/100 unpinned/);
 assert.match(get('.cleanup-impact').textContent,/400 to delete/);
 click('cancel-modal');assert.ok(get('.wizard'));
 click('finish');click('capacity-confirm');assert.ok(get('#verify-limit'));
 click('cancel-modal');assert.ok(get('.wizard'));
 click('finish');assert.match(get('.cleanup-impact').textContent,/400 to delete/);
 click('capacity-confirm');click('capacity-confirm');
 settings();capture();assert.match(saved(),/100 · 100 unpinned · 10 pinned/);

 // Reset uses the shared history count even though the current settings tab is General.
 show('history-limit-reduce');choose('settings-route','settings');choose('setting-part','reset');
 root().querySelector('[data-do=reset-settings]').click();
 assert.match(root().querySelector('#cr-overlay').textContent,/Review the 25-item limit separately/);
 root().querySelector('[data-do=apply-reset]').click();
 capture();assert.match(saved(),/500 · 500 unpinned · 10 pinned/);

 // Drag the oldest sample to the top. Display rank must not override recency.
 show('cleanup');get('.menu-icon').click();click('full');
 const archive=get('.record[data-row=archive-article]'),target=get('.record[data-row=archive-review]');
 const drag=(event,row)=>{
  const e=new f.MouseEvent(event,{clientY:-1,bubbles:true,cancelable:true});
  Object.defineProperty(e,'dataTransfer',{value:{setData(){}}});
  row.dispatchEvent(e)
 };
 drag('dragstart',archive);drag('dragover',target);drag('drop',target);
 assert.ok(get('.record[data-row=archive-article]+.record[data-row=archive-review]'));
 settings();capture();draft(19);apply();
 assert.deepEqual(Array.from(d.querySelectorAll('.clean-confirmed b'),b=>b.textContent),
  ['Field journal','Inventory.csv','Ocean blue','Release notes.pdf']);
 click('capacity-confirm');assert.match(saved(),/19 · 19 unpinned · 2 pinned/);
 get('.menu-icon').click();click('full');
 assert.ok(get('.record[data-row=archive-film]'));
 assert.equal(get('.record[data-row=archive-pdf]'),null);
 assert.equal(get('.record[data-row=archive-article]'),null);
};
