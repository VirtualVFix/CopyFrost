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
 // Automatic paste is in every build. Without its flag the app only copies and never asks for Accessibility.
 const said=root=>[...root.querySelectorAll('*')].flatMap(el=>['STYLE','SCRIPT'].includes(el.tagName)?[]:[el.title,el.getAttribute('aria-label'),
  ...[...el.childNodes].filter(n=>n.nodeType===3).map(n=>n.data),...(el.shadowRoot?said(el.shadowRoot):[])]).filter(Boolean);
 const automatic=/Accessibility|Using saved items|into active app|\bPaste (button|on click|items|as text|selected)|^Paste$|Numbered paste|& paste|After pasting/;
 const appSays=q=>said(get(q)).filter(text=>automatic.test(text));
 const capture=()=>get('.wizard [data-do=wiz-toggle][data-v=delivery]');
 display('setup-4','release');assert.ok(capture());assert.equal(get('.debug-flag'),null);
 display('match-click-history','release');assert.equal(f.studio.route(),'match-click-history');
 for(const profile of ['debug','release']){
  const off=id=>display(id,profile,{paste:false});
  for(const id of ['setup-4','setup-6','guide-4','match-history','match-strip','view-rows','record-options','preferences-settings-delivery','preferences-permissions-macos','preferences-permissions-app','preferences-keyboard-keys','preferences-security-lock']){
   off(id);assert.deepEqual(appSays('#stage'),[],id)
  }
  off('setup-4');assert.equal(capture(),null);assert.equal(get('.wiz-heading h1').textContent,'Clipboard capture');
  assert.equal(get('.step.current').getAttribute('aria-label'),'Current step, Capture');
  off('preferences-permissions-macos');assert.match(nested().textContent,/Clipboard.*Screen Recording/s);
  off('match-history');
  for(const use of get('.history').querySelectorAll('[data-do=paste] use'))assert.equal(use.getAttribute('href'),'#i-copy');
  assert.ok(get('.history-foot'));assert.equal(get('.paste-hint'),null);
  for(const id of ['setup-delivery','match-click-history','match-click-menu','match-paste-refresh','match-pasted','match-manual-copy']){
   off(id);assert.equal(f.studio.route(),'settings',id)
  }
  const find=text=>{const q=get('[data-bind=settings-search]');q.value=text;q.dispatchEvent(new f.Event('input',{bubbles:true}));return get('.setting-hit')};
  for(const text of ['accessibility','paste into active app','move pasted'])assert.equal(find(text),null,text);
  assert.ok(find('copy on click'))
 }
 // Exercise the studio controls as well as the child adapter.
 const open=()=>{const el=$('#build-options');el.open=true;el.ontoggle()};
 const choose=id=>{w.location.hash=id;w.onhashchange()};
 choose('settings');open();
 $('[data-profile=release]').click();
 for(const name of ['filters','transforms','feedback','bug','feature','logs','telemetry','code']){
  const box=$('[data-flag='+name+']');
  assert.equal(box.checked,false);assert.equal(box.disabled,['telemetry','code'].includes(name))
 }
 assert.equal($('[data-flag=paste]').checked,true);assert.equal($('[data-flag=paste]').disabled,false);
 $('[data-flag=feedback]').click();$('[data-flag=paste]').click();$('#build-apply').click();
 assert.equal($('#screens [data-scene=setup-delivery]'),null);
 open();assert.equal($('[data-flag=paste]').checked,false);$('[data-flag=paste]').click();$('#build-apply').click();
 assert.ok($('#screens [data-scene=setup-delivery]'));
 assert.equal(sidebar(),null);assert.equal($('#screens [data-scene=telemetry]'),null);
 choose('help-menu');assert.ok(get('#popover [data-v=feedback]'));assert.equal(get('#popover [data-v=bug]'),null);
 open();$('[data-profile=debug]').click();$('#build-apply').click();
 assert.ok(get('#popover [data-v=bug]'));choose('match-history');
 // Only what Release leaves out carries the Debug mark in the list.
 assert.equal($('#screens [data-scene=setup-delivery] small'),null);assert.ok($('#screens [data-scene=logs] small'))
};
