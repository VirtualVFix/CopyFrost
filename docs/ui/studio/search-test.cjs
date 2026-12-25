// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,d,f,assert})=>{
 const all=q=>[...d.querySelectorAll(q)];
 const box=()=>get('[data-bind=settings-search]'),clear=()=>get('[data-do=clear-settings-search]');
 const type=text=>{box().value=text;box().dispatchEvent(new f.Event('input',{bubbles:true}))};
 const press=key=>box().dispatchEvent(new f.KeyboardEvent('keydown',{key,bubbles:true}));
 const titles=()=>all('.setting-hit b').map(el=>el.textContent);
 const sections=()=>all('#sidebar-tabs .side-tab').map(el=>el.dataset.v);
 const chosen=()=>get('#sidebar-tabs [aria-pressed=true]');

 // Both examples list the same results as the app, with their sections below and the open page still there.
 for(const scene of ['feature-search-options','settings-wildcards']){
  show(scene);
  assert.equal(f.studio.route(),scene);
  assert.deepEqual(titles(),['Auto-lock after','Require authentication','Reveal secrets','Global shortcuts','History filters','Pinned transforms'],scene);
  assert.deepEqual(sections(),['filters','transforms','security','keyboard'],scene);
  assert.equal(get('.settings-body h1').textContent,'General');
  assert.equal(get('.setting-hit small').textContent,'Security · Lock and authentication');
  assert.equal(chosen().querySelector('b').textContent,'Auto-lock after')
 }

 // The clear button appears with the text and returns to the field.
 show('settings');
 assert.ok(clear().hidden);
 type('lock');assert.ok(!clear().hidden);
 clear().click();
 assert.equal(box().value,'');assert.ok(clear().hidden);
 assert.equal(d.activeElement,box());assert.equal(sections().length,12);
 type('lock');press('ArrowUp');assert.equal(chosen().querySelector('b').textContent,'Pinned transforms');
 press('ArrowDown');assert.equal(chosen().querySelector('b').textContent,'Auto-lock after');
 press('Escape');assert.equal(box().value,'');assert.equal(titles().length,0);
 assert.equal(d.activeElement.dataset.v,'settings');

 // When only a section matches, the arrow keys and Return work on the sections.
 type('onboarding');assert.equal(titles().length,0);
 assert.deepEqual(sections(),['settings']);press('Enter');
 assert.equal(f.studio.route(),'settings');assert.equal(box().value,'');
 type('no such setting');assert.match(get('#sidebar-tabs').textContent,/No sections match/);

 // The Settings window of the element examples searches in its sidebar too.
 show('feature-settings-general');
 const root=get('.approved-surface').shadowRoot,field=()=>root.querySelector('#cr-pref-query');
 field().value='lock';field().dispatchEvent(new f.Event('input',{bubbles:true}));
 assert.equal(root.querySelector('.cr-sidebar .cr-pref-result[aria-pressed=true] strong').textContent,'Auto-lock after');
 assert.equal(root.querySelector('#cr-page .cr-pref-result'),null);
 field().value='no such setting';field().dispatchEvent(new f.Event('input',{bubbles:true}));
 assert.match(root.querySelector('.cr-sidebar').textContent,/No sections match/);
 show('settings')
};
