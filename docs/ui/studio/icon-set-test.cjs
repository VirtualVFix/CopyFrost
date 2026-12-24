// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const symbol=()=>get('#menubar .menu-icon').dataset.symbol;
 const choose=key=>get('[data-do=cf-choose][data-v='+key+']').click();
 const selected=()=>get('[data-do=cf-choose][aria-pressed=true]').dataset.v;
 show('preferences-settings-startup');
 assert.deepEqual(Array.from(d.querySelectorAll('.cf-choice'),el=>el.dataset.v),['fox','paws','clipboard']);
 assert.equal(selected(),'fox');
 for(const key of ['paws','clipboard','fox']){
  choose(key);
  assert.equal(selected(),key);
  assert.equal(symbol(),key);
  click('cf-open');
  const panel=get('.cf-preview');
  assert.equal(panel.dataset.cfPreset,key);
  assert.equal(panel.querySelectorAll('.cf-example').length,11);
  assert.equal(panel.dataset.cfAction,'capture');
  assert.ok(panel.querySelector('.cf-large .cf-motion'));
  panel.querySelector('[data-do=cf-play][data-v=paste]').click();
  assert.equal(get('.cf-preview').dataset.cfAction,'paste');
  click('cf-close');
  get('[data-do=setting-part][data-v=delivery]').click();
  get('[data-do=setting-part][data-v=startup]').click();
  assert.equal(selected(),key)
 }
 show('setup-3');choose('paws');
 assert.equal(selected(),'paws');
 assert.equal(symbol(),'fox');
 click('cf-open');assert.equal(get('.cf-preview').dataset.cfPreset,'paws');
 d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Escape',bubbles:true}));
 assert.equal(get('.cf-preview'),null);
 get('[data-do=wiz-step][data-v="6"]').click();click('finish');
 assert.equal(symbol(),'paws');
 show('setup-3');choose('clipboard');click('skip');
 assert.equal(symbol(),'fox');
 show('cf-motion-paws');
 const events=d.querySelectorAll('.cf-matrix tr[data-cf-action]');
 assert.equal(events.length,11);
 for(const row of events){
  const badges=[...row.querySelectorAll('.cf-badge')];
  if(row.dataset.cfAction==='capture'){
   assert.equal(badges.length,0);assert.ok(row.querySelector('[fill="#20ba5b"]'));continue
  }
  assert.ok(badges.length>=5);
  assert.match(badges.at(-1).getAttribute('transform'),/scale\(0\.25\)$/);
  for(const badge of badges){
   const [x,y,scale]=badge.getAttribute('transform').match(/[0-9.]+/g).map(Number);
   assert.equal(x,12);assert.ok(Math.abs(y-16.2)<.001);
   assert.ok(scale>0&&3.8-scale*12>=.499,'Keep a thin rim inside the pad at peak growth')
  }
 }
 show('cf-motion-fox');
 assert.match(get('[data-cf-action=capture]').textContent,/560 ms/);
 assert.match(get('[data-cf-action=capture] .cf-motion').getAttribute('transform'),/rotate\(31\)/);
 show('cf-history-empty');assert.ok(get('.cf-empty .brand-art'));
 show('cf-menu-auth');assert.equal(get('.menu-recents'),null)
};
