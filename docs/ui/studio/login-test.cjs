// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,assert})=>{
 const choose=(action,value)=>get(`[data-do="${action}"][data-v="${value}"]`).click();
 const choice=()=>d.querySelector('#stage .login-choice [role=switch]');
 const on=el=>el.getAttribute('aria-checked')==='true';
 const menu=()=>get('.menu-icon').click();
 // Open General the way a person does. A new scene would start from the defaults.
 const general=()=>{
  menu();choose('route','settings');choose('setting-part','startup');
  return get('.approved-surface').shadowRoot.querySelector('[role=switch][data-val=login]')
 };
 const reopen=()=>{menu();click('replay');choose('wiz-step','6')};

 // The last page of a first setup asks with the words of Settings, and the switch is on.
 for(const step of [0,1,2,3,4,5]){show('setup-'+step);assert.equal(choice(),null,'step '+step)}
 show('setup-6');assert.ok(on(choice()));
 assert.equal(choice().closest('.form-row').textContent.trim(),'Launch CopyFrost at login');

 // Finish applies the answer.
 click('finish');assert.ok(on(general()));
 show('setup-6');choice().click();assert.ok(!on(choice()));
 click('finish');assert.ok(!on(general()));

 // Skip adds nothing. The reopened setup doesn't ask and leaves the login item alone.
 show('setup-6');click('skip');assert.ok(!on(general()));
 reopen();assert.equal(choice(),null);
 click('finish');assert.ok(!on(general()));
 show('setup-6');click('skip');general().click();
 reopen();click('finish');assert.ok(on(general()));

 // Closing the window keeps one choice for setup and Settings.
 show('setup-6');choice().click();click('close-setup');
 assert.ok(!on(general()));general().click();
 reopen();assert.ok(on(choice()));
 click('finish');assert.ok(on(general()));

 // A finished setup doesn't ask again.
 reopen();assert.equal(choice(),null)
};
