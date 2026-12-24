// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({w,$,f,get,assert})=>{
 const display=(scene,profile='debug',flags={})=>f.studio.show(scene,'dark','ice-fold','folded-tail','fox',{profile,flags});
 const nested=()=>get('.approved-surface').shadowRoot;
 const sidebar=()=>get('.side-tab[data-v=telemetry]');
 const usage=()=>nested().querySelector('[data-do=toggle][data-val=usage]');
 const share=()=>nested().querySelector('[data-do=usage-share]');
 const search=()=>{
  const q=get('[data-bind=settings-search]');
  q.value='telemetry';
  q.dispatchEvent(new f.Event('input',{bubbles:true}))
 };
 display('settings','release',{telemetry:true,code:true});
 assert.equal(sidebar(),null);
 search();assert.equal(get('.setting-hit'),null);
 display('settings','debug',{telemetry:false});assert.equal(sidebar(),null);
 display('settings');
 assert.equal(sidebar().nextElementSibling.dataset.v,'logs');
 search();assert.ok(sidebar());sidebar().click();
 assert.equal(f.studio.route(),'telemetry');
 assert.ok(get('.tab-telemetry .debug-flag'));
 assert.equal(usage().getAttribute('aria-checked'),'false');
 assert.equal(share().disabled,true);
 usage().click();assert.ok(nested().querySelector('.cr-stats'));
 assert.equal(nested().querySelector('[data-set=usagePeriod]').options.length,4);
 nested().querySelector('[data-do=usage-view][data-val=features]').click();
 assert.ok(nested().querySelector('[data-do=usage-filter]'));
 assert.ok(nested().querySelector('[data-do=usage-clear]').disabled);
 display('telemetry');
 assert.ok(!nested().querySelector('[data-do=usage-clear]').disabled);
 nested().querySelector('[data-do=usage-clear]').click();
 nested().querySelector('[data-do=usage-clear-confirm]').click();
 assert.equal(usage().getAttribute('aria-checked'),'true');
 usage().click();assert.equal(nested().querySelector('.cr-stats'),null);
 display('telemetry','release');
 assert.equal(f.studio.route(),'settings');
 for(const option of ['feedback','bug']){
  display('help-menu','release',{[option]:true});
  assert.ok(get('#popover [data-v='+option+']'));
  assert.equal(get('#popover [data-v='+(option==='feedback'?'bug':'feedback')+']'),null);
  assert.equal(get('#popover [data-v=feature]'),null);
  assert.equal(get('#popover .debug-flag'),null)
 }
 display('help-menu','release');
 assert.equal(get('#popover [data-v=bug],#popover [data-v=feedback],#popover [data-v=feature]'),null);
 display('help-menu');
 assert.ok(get('#popover [data-v=feature]'));
 assert.equal(f.document.querySelectorAll('#popover .debug-flag').length,2);
 // Exercise the studio controls as well as the child adapter.
 const open=()=>{const el=$('#build-options');el.open=true;el.ontoggle()};
 const choose=id=>{w.location.hash=id;w.onhashchange()};
 choose('settings');open();
 $('[data-profile=release]').click();
 for(const name of ['filters','transforms','feedback','bug','telemetry','code']){
  const box=$('[data-flag='+name+']');
  assert.equal(box.checked,false);assert.equal(box.disabled,['telemetry','code'].includes(name))
 }
 $('[data-flag=feedback]').click();$('#build-apply').click();
 assert.equal(sidebar(),null);assert.equal($('#screens [data-scene=telemetry]'),null);
 choose('help-menu');assert.ok(get('#popover [data-v=feedback]'));assert.equal(get('#popover [data-v=bug]'),null);
 open();$('[data-profile=debug]').click();$('#build-apply').click();
 assert.ok(get('#popover [data-v=bug]'));choose('match-history')
};
