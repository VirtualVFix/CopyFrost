// SPDX-License-Identifier: GPL-3.0-or-later
// Replay setup through the same status menu that owns Pause and the recording banner.
module.exports=({show,get,click,d,f,assert})=>{
 const choose=(action,value)=>get(`[data-do="${action}"][data-v="${value}"]`).click();
 const nested=()=>get('.approved-surface').shadowRoot;
 const menu=()=>get('.menu-icon').click();
 const replay=()=>{menu();click('replay')};
 const finish=()=>{choose('wiz-step','6');click('finish')};
 const change=(el,value)=>{el.value=value;el.dispatchEvent(new f.Event('change',{bubbles:true}))};
 const assertMasked=()=>{
  const stage=get('#stage');
  assert.match(stage.textContent,/Screen recording detected/);
  const rows=stage.querySelectorAll('.record,.menu-record');
  assert.ok(rows.length>0);
  assert.ok([...rows].every(row=>row.dataset.kind==='hidden'));
  assert.doesNotMatch(stage.textContent,/•+\u200b?456/);
  assert.equal(get('#stage [data-do=edit-example]'),null)
 };
 show('match-masked');
 assertMasked();
 replay();finish();
 assertMasked();
 replay();click('skip');
 assertMasked();
 show('match-record-menu');
 click('replay');finish();
 assertMasked();
 // A changed policy must also reflect the current detection state, not the editor's demo.
 show('match-masked');
 replay();choose('wiz-step','5');
 change(get('[data-change=wiz-recording]'),'0');finish();
 assert.equal(get('.record[data-kind=hidden]'),null);
 replay();choose('wiz-step','5');
 change(get('[data-change=wiz-recording]'),'2');finish();
 assertMasked();
 // Running setup is not a request to discard unrelated settings or start monitoring again.
 show('preferences-capture-excluded');
 nested().querySelector('[data-do=add-app]').click();
 nested().querySelector('[data-do=add-app-ok][data-val=Notes]').click();
 const ignoresNotes=()=>assert.ok(nested().querySelector('[data-do=remove-app][title="Stop ignoring Notes"]'));
 ignoresNotes();
 choose('setting-part','limits');
 const size=kind=>nested().getElementById('cr-max'+kind);
 change(size('Image'),'13');change(size('Text'),'7');
 const retained=()=>{
  assert.equal(size('Image').value,'13');assert.equal(size('Text').value,'7');
  choose('setting-part','excluded');ignoresNotes()
 };
 menu();click('pause-capture');
 for(const apply of [true,false]){
  click('replay');
  if(apply)finish();else click('skip');
  menu();
  assert.equal(get('[data-do=pause-capture]').textContent,'Resume');
  choose('route','settings');choose('settings-route','capture');retained();
  menu()
 }
 // New fixtures must remain independent of edited preferences.
 show('preferences-capture-limits');
 assert.equal(size('Image').value,'10');assert.equal(size('Text').value,'4');
 choose('setting-part','excluded');
 assert.equal(nested().querySelector('[data-do=remove-app][title="Stop ignoring Notes"]'),null)
};
