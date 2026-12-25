// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const choose=(action,value)=>get(`[data-do="${action}"][data-v="${value}"]`).click();
 const text=()=>get('#stage').textContent;
 const menu=()=>get('.menu-icon').click();
 const type=(field,value)=>{field.value=value;field.dispatchEvent(new f.Event('input',{bubbles:true}))};

 // Closing a first setup saves nothing and keeps the draft.
 show('first-run');
 choose('wiz-step','3');click('close-setup');
 assert.ok(get('#toast').hidden);
 assert.match(text(),/Finish or skip setup to start saving new copies\./);
 assert.equal(get('.record'),null);
 assert.equal(get('.reminder [data-do=replay]').textContent,'Continue setup');
 menu();
 assert.match(get('.menu-status').textContent,/Setup not finished/);
 assert.equal(get('.menu-record'),null);
 get('.reminder [data-do=replay]').click();
 assert.match(text(),/Step 4 of 7/);
 const done=[...d.querySelectorAll('.step.done .step-dot')];
 assert.equal(done.length,3);
 assert.ok(done.every(dot=>dot.querySelector('svg')&&f.getComputedStyle(dot).backgroundColor==='rgb(39, 151, 80)'));
 click('close-setup');menu();
 assert.match(get('.menu-status').textContent,/Setup not finished/);
 get('.reminder [data-do=replay]').click();
 click('skip');
 assert.ok(get('.record'));
 menu();assert.doesNotMatch(get('.menu-status').textContent,/Setup not finished/);
 show('pending');get('.reminder [data-do=replay]').click();
 choose('wiz-step','6');click('finish');
 assert.ok(get('.record'));assert.equal(get('.reminder'),null);
 show('pending-menu');
 assert.match(get('.menu-status').textContent,/Setup not finished/);
 choose('route','settings');
 assert.match(text(),/Continue setup…/);

 show('match-locked-menu');
 assert.match(text(),/Nothing is saved while locked\./);

 // A pause stays announced at the top of the menu until Resume.
 const pauseAlert=()=>get('.status-menu>.pause-alert');
 show('match-paused');
 assert.match(pauseAlert().textContent,/Capture paused.*New copies aren’t saved\..*Resume/);
 assert.ok(pauseAlert().compareDocumentPosition(get('.menu-recents'))&4);
 assert.match(get('.status-quick').textContent,/Resume/);
 pauseAlert().querySelector('[data-do=pause-capture]').click();
 assert.equal(pauseAlert(),null);
 assert.match(get('.status-quick').textContent,/Pause/);
 get('.status-quick [data-do=pause-capture]').click();
 assert.ok(pauseAlert());
 get('.status-quick [data-do=lock]').click();
 if(!get('.status-menu'))menu();
 assert.match(text(),/Nothing is saved while locked\./);
 assert.equal(pauseAlert(),null);
 show('match-menu');assert.equal(pauseAlert(),null);
 // Other alerts stay first, and each keeps its own action.
 for(const [id,other] of [['menu-full','.storage-alert'],['match-record-menu','.record-warning'],['pending-menu','.reminder']]){
  show(id);get('.status-quick [data-do=pause-capture]').click();
  const first=get('.status-menu>'+other);
  assert.ok(first&&pauseAlert(),id);
  assert.ok(first.compareDocumentPosition(pauseAlert())&4,id)
 }

 // Custom names stay out of Setup and Settings search while content is hidden.
 for(const [kind,step,generic] of [['filters','1','Custom filter'],['transforms','2','Custom transform']]){
  const name='Zebra ledger '+kind;
  const find=()=>{
   menu();choose('route','settings');
   type(get('[data-bind=settings-search]'),'zebra ledger');
   return get('#sidebar-tabs [data-do=settings-route][data-v='+kind+']')
  };
  const openStep=()=>{menu();click('replay');choose('wiz-step',step)};
  show(kind);
  choose('new-custom',kind);
  type(get('[data-bind=editor-name]'),name);
  click('test-rule');click('store-custom');
  assert.ok(find());
  openStep();assert.ok(text().includes(name));
  choose('wiz-step','5');
  const recording=get('[data-change=wiz-recording]');
  recording.value='1';recording.dispatchEvent(new f.Event('change',{bubbles:true}));
  choose('wiz-step','6');click('finish');
  assert.equal(find(),null);
  openStep();
  assert.ok(!text().includes(name));
  assert.ok(text().includes(generic));
  click('browse-draft');
  assert.ok(!d.body.textContent.includes(name));
  assert.ok(get('#sheet-list').textContent.includes(generic));
  type(get('#overlay [data-bind]'),'zebra');
  assert.ok(!get('#sheet-list').textContent.includes(generic));
  click('chooser-done')
 }

 // Row clicks and delivery to another app have different names.
 const open=(query,title)=>{
  show('settings');
  type(get('[data-bind=settings-search]'),query);
  const hit=[...d.querySelectorAll('.setting-hit')].find(el=>el.querySelector('b').textContent===title);
  assert.ok(hit,title);hit.click()
 };
 for(const [title,pref] of [['Paste on click','stripPaste'],['Automatic Peek','stripPeek']]){
  open(title,title);
  assert.ok(get('#stage [data-do=pref-toggle][data-v='+pref+']'))
 }
 open('icon set','Menu bar icon set');
 assert.ok(get('.cf-picker[aria-label="Menu bar icon set"]'));
 const root=()=>get('.approved-surface').shadowRoot;
 show('preferences-permissions-app');
 assert.match(root().textContent,/Paste into active app/);
 show('preferences-permissions-macos');
 assert.match(root().textContent,/checks the system decision/);
 root().querySelector('[data-do=permission][data-val=clipboard]').click();
 root().querySelector('[data-do=permission-ok]').click();
 assert.match(root().textContent,/macOS is set to ask, so CopyFrost reads nothing\. Choose Allow in System Settings to save new copies\./);
 show('settings')
};
