// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const choose=q=>{
  const button=get(q);
  assert.ok(button,q);
  button.click()
 };
 const key=(value,mod=false)=>d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{
  key:value,metaKey:mod,bubbles:true,cancelable:true
 }));
 const edit=()=>{
  choose('.peek [data-do=more]');
  choose('#popover [data-do=edit-example]')
 };
 const input=()=>get('.peek-edit [data-bind=edit-copy]');
 const set=value=>{
  input().value=value;
  input().dispatchEvent(new f.Event('input',{bubbles:true}))
 };
 // The embedded sample asks before it deletes. Cancel keeps every row.
 show('feature-options');
 const embedded=()=>get('.approved-surface').shadowRoot;
 const deletable=()=>embedded().querySelectorAll('[data-do=remove]');
 const total=deletable().length;
 deletable()[total-1].click();
 assert.match(embedded().textContent,/Remove this item\?/);
 embedded().querySelector('.cr-prompt [data-do=cancel]').click();
 assert.equal(deletable().length,total);
 deletable()[total-1].click();
 embedded().querySelector('[data-do=remove-ok]').click();
 assert.equal(embedded().querySelector('.cr-prompt'),null);
 assert.equal(deletable().length,total-1);
 for(const scene of ['list-peek','match-peek','match-strip']){
  show(scene);
  const strip=scene==='match-strip';
  if(strip)key(' ');
  const layout=strip?'#stage>.strip':'#stage>.history.no-side',row=get('.peek').dataset.peek;
  const width=get(layout).style.width;
  edit();
  assert.ok(get(layout+' .peek-edit'));
  assert.equal(get(layout).style.width,width);
  assert.equal(get('.with-side'),null);
  assert.equal(get('.peek-edit').dataset.peek,row);
  assert.equal(d.activeElement,input());
  assert.equal(get('.record.selected,.strip-entry.selected').dataset.row,row);
  assert.ok(get('[data-do=save-edit]').disabled);
  const before=input().value;
  set('Updated inline draft');
  key('z',true);assert.equal(input().value,before);
  set('Updated inline draft');
  choose('[data-do=edit-mode][data-v=preview]');
  assert.match(get('.peek-edit .editor-content').textContent,/Updated inline draft/);
  choose('[data-do=edit-mode][data-v=raw]');
  key('s',true);
  assert.equal(input(),null);
  assert.ok(get(layout));
  assert.equal(get('.peek').dataset.peek,row);
  assert.match(get('.peek').textContent,/Updated inline draft/);
  edit();set('Discard this change');key('Escape');
  assert.ok(!get('#overlay').hidden);
  choose('#overlay [data-do=cancel-modal]');
  assert.equal(input().value,'Discard this change');
  click('edit-close');
  assert.ok(get('#overlay .alert-actions.keep-first>button').textContent==='Keep editing','macOS lists Keep editing first');
  choose('#overlay [data-do=edit-discard]');
  assert.equal(input(),null);
  assert.match(get('.peek').textContent,/Updated inline draft/);
  assert.equal(get('.peek').dataset.peek,row)
 }
 for(const route of ['edit-from-peek','strip-edit-peek']){
  show(route);assert.ok(input());
  assert.equal(get('.peek-edit').dataset.peek,route==='edit-from-peek'?'reply':'prompt');
  assert.ok(get('[data-do=format-edit]'));
  key('Escape');assert.ok(get('.peek'))
 }
 show('match-list');key(' ');key('.',true);
 choose('#popover [data-do=edit-example]');assert.ok(input());
 key('Escape');assert.ok(get('.no-side .peek'));
 show('match-masked');key('.',true);assert.equal(get('#popover [data-do=edit-example]'),null);
 show('match-secret');key('.',true);assert.equal(get('#popover [data-do=edit-example]'),null);
 show('match-history');choose('.preview-head [data-do=edit-example]');
 assert.ok(get('.with-side .preview.editor-open'));assert.equal(input(),null);key('Escape')
};
