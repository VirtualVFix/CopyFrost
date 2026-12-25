// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const alert=()=>get('#overlay .mac-alert[role=alertdialog]');
 const icon=()=>alert().querySelector('img').dataset.img;
 const labels=()=>[...alert().querySelectorAll('.alert-actions button')].map(b=>b.textContent);
 const esc=()=>d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));
 const ask=(scene,action,tone='dark')=>{
  f.studio.show(scene,tone,'ice-fold','folded-tail');
  get('#stage [data-do='+action+']').click();
  assert.ok(alert(),scene+' '+action)
 };
 // Every list asks with the same alert. Its icon follows the theme, and Cancel is the default.
 for(const scene of ['match-menu','match-history'])for(const tone of ['light','dark']){
  ask(scene,'ask-delete',tone);
  assert.equal(icon(),tone+'-app-icon');
  assert.equal(alert().querySelector('h2').textContent,'Remove this item?');
  assert.match(alert().querySelector('.alert-item').textContent,/^Hey team\. Pushed the fix .{40,}…$/);
  assert.match(alert().textContent,/This removes the item from History\. The original source stays unchanged\./);
  assert.deepEqual(labels(),['Cancel','Remove']);
  assert.ok(d.activeElement.matches('.btn.primary[data-do=cancel-modal]'));
  assert.equal(alert().querySelector('.sheet-title'),null);
  const total=d.querySelectorAll('#stage [data-row]').length;
  esc();assert.equal(alert(),null);
  assert.equal(d.querySelectorAll('#stage [data-row]').length,total)
 }
 ask('match-history','ask-protect');
 assert.deepEqual(labels(),['Cancel','Move to Secrets']);
 assert.equal(alert().querySelector('.alert-danger'),null);
 click('cancel-modal');

 // A protected item is never named.
 show('match-secret');
 get('.record.selected [data-do=ask-delete]').click();
 assert.equal(alert().querySelector('.alert-item').textContent,'Protected item');
 click('cancel-modal');

 // The category picker stays inside the alert.
 show('match-secret');click('move-secret');
 assert.ok(alert().querySelector('select[aria-label=Category]'));
 assert.deepEqual(labels(),['Cancel','Move']);
 click('cancel-modal');

 // Settings pages ask the same way.
 const root=()=>get('.approved-surface').shadowRoot;
 for(const [scene,action,confirm] of [['preferences-keyboard-panel','reset-keys','Restore defaults'],['logs','clear-logs','Clear log'],['telemetry','usage-clear','Clear data']]){
  show(scene);
  root().querySelector('[data-do='+action+']').click();
  const box=root().querySelector('.cr-ask[role=alertdialog]');
  assert.ok(box,scene);assert.ok(box.querySelector('.cr-app-icon'));
  assert.deepEqual([...box.querySelectorAll('.cr-ask-actions button')].map(b=>b.textContent),['Cancel',confirm]);
  box.querySelector('[data-do=cancel]').click();
  assert.equal(root().querySelector('.cr-ask'),null)
 }

 // The icon has the app's round corners wherever it is drawn.
 const rule=(from,text)=>assert.ok([...from.querySelectorAll('style')].some(s=>s.textContent.includes(text)),text);
 rule(d,'.brand-art,#brand-art,#zoom img[data-img$=-app-icon]{border-radius:22.3%}');
 rule(root(),'center/contain no-repeat;border-radius:22.3%;}');
 show('match-empty');assert.ok(get('.cf-empty img.brand-art'));
 show('match-history')
};
