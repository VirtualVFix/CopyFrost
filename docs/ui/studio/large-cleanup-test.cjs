// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const selected=()=>get('.cleanup-preview [aria-live]').textContent;
 const page=(scope,title)=>get(scope+' .cleanup-pages [aria-label="'+title+'"]').click();
 const count=()=>get('.tab-cleanup .page-heading').textContent;
 show('cleanup-2000');
 assert.match(count(),/2,025 items/);
 assert.equal(selected(),'2,000 selected');
 assert.equal(d.querySelectorAll('[data-clean-id]').length,50);
 get('[data-clean-id]').click();
 page('.cleanup-preview','Last page');
 assert.equal(get('[data-clean-id]').dataset.cleanId,'bulk-1951');
 assert.equal(selected(),'1,999 selected');
 page('.cleanup-preview','First page');
 assert.ok(!get('[data-clean-id]').checked);
 click('clean-none');assert.equal(selected(),'0 selected');
 click('clean-all');assert.equal(selected(),'2,000 selected');
 click('clean-review');
 assert.match(get('#delete-title').textContent,/Delete 2,000 items/);
 assert.match(get('.cleanup-impact').textContent,/25 to keep/);
 assert.match(get('#overlay dl').textContent,/[A-Z][a-z]+\u00a0\d+\u00a0· [A-Z]/,'the list of types breaks only after a dot');
 get('.clean-confirmed summary').click();
 page('.clean-confirmed','Last page');
 assert.ok(get('.clean-confirmed').open);
 assert.match(get('.clean-confirmed').textContent,/2000/);
 click('cancel-modal');assert.equal(selected(),'2,000 selected');
 assert.match(count(),/2,025 items/);
 // Control just the simulated wait. Re-opening a fixture must invalidate the old callback.
 const timer=f.setTimeout;
 let pending;
 f.setTimeout=(fn,ms,...args)=>ms===1500?(pending=fn,1):timer.call(f,fn,ms,...args);
 try{
  click('clean-review');click('clean-confirm');
  assert.ok(get('#overlay progress'));
  assert.equal(get('[data-do=clean-confirm]'),null);
  pending();
  assert.match(get('#receipt-title').textContent,/2,000 items removed/);
  assert.match(get('#receipt-message').textContent,/25 items left/);
  click('clean-done');click('clean-reset');
  assert.match(count(),/25 items/);
  show('cleanup-2000-review');click('clean-confirm');
  assert.ok(get('#overlay progress'));
  show('cleanup-2000');pending();
  assert.match(count(),/2,025 items/);
  show('cleanup-2000-done');assert.match(get('#receipt-message').textContent,/25 items left/);
 }finally{f.setTimeout=timer}
}
