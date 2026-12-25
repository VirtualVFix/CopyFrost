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
 const forms=['feedback','bug','feature'];
 for(const option of forms){
  display('help-menu','release',{[option]:true});
  for(const key of forms)assert.equal(!!get('#popover [data-v='+key+']'),key===option);
  assert.equal(get('#popover .debug-flag'),null)
 }
 display('help-menu','release');
 assert.equal(get('#popover [data-v=bug],#popover [data-v=feedback],#popover [data-v=feature]'),null);
 display('help-menu');
 assert.ok(get('#popover [data-v=feature]'));
 for(const key of forms){
  display('help-menu');
  assert.ok(get('#popover [data-v='+key+'] .debug-flag'),key);
  display('help-'+key);
  assert.ok(get('.support-window .debug-flag'),key)
 }
 display('help-menu');
 assert.equal(f.document.querySelectorAll('#popover .debug-flag').length,3);
 // Logs is a Debug feature. Without it nothing leads to the page, and the alerts stay complete.
 const alerts=flags=>{
  display('feature-alerts-review','debug',flags);
  return nested().querySelector('.cr-alert-center')
 };
 display('logs');assert.equal(f.studio.route(),'logs');
 assert.ok(nested().querySelector('.cr-timeline h2 .debug-flag'));
 assert.ok(alerts({}).querySelector('[data-do=alert-logs]'));
 assert.equal(alerts({logs:false}).querySelector('[data-do=alert-logs]'),null);
 display('feature-failure','debug',{logs:false});
 assert.ok(!nested().textContent.includes('View log'));
 for(const id of ['logs','feature-settings-logs']){
  display(id,'release');
  assert.equal(f.studio.route(),'settings',id);
  assert.equal(get('.side-tab[data-v=logs]'),null,id)
 }
 const query=get('[data-bind=settings-search]');
 query.value='export logs';query.dispatchEvent(new f.Event('input',{bubbles:true}));
 assert.equal(get('.setting-hit'),null);
 display('logs','release',{logs:true});
 assert.equal(f.studio.route(),'logs');assert.ok(get('.side-tab[data-v=logs]'));
 assert.equal(nested().querySelector('.debug-flag'),null);
 // Exercise the studio controls as well as the child adapter.
 const open=()=>{const el=$('#build-options');el.open=true;el.ontoggle()};
 const choose=id=>{w.location.hash=id;w.onhashchange()};
 choose('settings');open();
 $('[data-profile=release]').click();
 for(const name of ['filters','transforms','feedback','bug','feature','logs','telemetry','code']){
  const box=$('[data-flag='+name+']');
  assert.equal(box.checked,false);assert.equal(box.disabled,['telemetry','code'].includes(name))
 }
 $('[data-flag=feedback]').click();$('#build-apply').click();
 assert.equal(sidebar(),null);assert.equal($('#screens [data-scene=telemetry]'),null);
 choose('help-menu');assert.ok(get('#popover [data-v=feedback]'));assert.equal(get('#popover [data-v=bug]'),null);
 open();$('[data-profile=debug]').click();$('#build-apply').click();
 assert.ok(get('#popover [data-v=bug]'));choose('match-history')
};
