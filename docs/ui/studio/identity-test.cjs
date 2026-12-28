// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,d,f,assert})=>{
 for(const id of ['setup','setup-4','setup-6','about','updates','settings','match-history','setup-strip','review-strip','updates-strip']){
  show(id);
  assert.match(get('#menubar').textContent,/CopyFrost/);
  assert.doesNotMatch(get('#stage').textContent,/CopyNext|Paper Nest/);
  if(id.endsWith('-strip'))assert.ok(get('.mini-window .strip'),id)
 }
 show('about');
 assert.equal(get('.about h1').textContent,'CopyFrost');
 assert.match(get('.about img').src,/copyfrost\/ice-fold-dark.png/);
 assert.equal(get('.about-links a').getAttribute('href'),'https://github.com/VirtualVFix/CopyFrost');
 assert.ok(get('.about-links [data-v=website]'));
 // Set Up CopyFrost… has room on both sides, and the row is as wide as the three buttons above it.
 const width=q=>[...get('.about').querySelectorAll(q)].map(el=>parseFloat(el.ownerDocument.defaultView.getComputedStyle(el).width));
 assert.deepEqual(width('.about-guide .btn'),[168,122]);
 assert.equal(168+8+122,width('.about-links .btn').reduce((sum,w)=>sum+w,16));
 assert.ok(get('#menubar .menu-icon').dataset.symbol==='fox');
 f.studio.theme('light','polar-cut','drift','paw');
 assert.match(get('.about img').src,/polar-cut-light.png/);
 assert.equal(get('#menubar .menu-icon').dataset.symbol,'paws');
 show('setup-4');
 const change=(el,v)=>{el.value=v;el.dispatchEvent(new f.Event('change',{bubbles:true}))};
 const paused=()=>get('[data-do=pause-capture]');
 const menu=()=>get('.menu-icon').click();
 const noSwitch=()=>assert.equal(get('[data-do=wiz-toggle][data-v=capture],[data-do=pref-toggle][data-v=capture]'),null);
 noSwitch();
 assert.match(get('#stage').textContent,/starts saving when you finish or skip setup/);
 assert.equal(get('[data-change=wiz-limit]').value,'25');
 assert.ok(get('[data-change=wiz-limit] option[value="512"]'));
 get('[data-do=wiz-step][data-v="6"]').click();
 assert.match(get('#stage').textContent,/Copy for ⌘V/);
 get('[data-do=finish]').click();menu();
 assert.equal(paused().textContent,'Pause');
 paused().click();
 assert.equal(paused().textContent,'Resume');
 get('[data-do=replay]').click();
 get('[data-do=wiz-step][data-v="6"]').click();
 assert.match(get('#stage').textContent,/stay paused/);
 get('[data-do=finish]').click();menu();
 assert.equal(paused().textContent,'Resume');
 paused().click();assert.equal(paused().textContent,'Pause');
 get('[data-do=sim-quit]').click();
 assert.match(get('#stage').textContent,/CopyFrost has quit/);
 show('setup');get('[data-do=skip]').click();menu();
 assert.equal(paused().textContent,'Pause');
 show('preferences-capture-limits');noSwitch();
 const settings=()=>get('.approved-surface').shadowRoot;
 const sizeField=key=>settings().querySelector('#cr-'+key);
 for(const [key,initial,limit,custom] of [['maxImage',10,50,13],['maxText',4,16,7]]){
  const field=sizeField(key);
  assert.equal(field.type,'number');assert.equal(field.value,String(initial));
  assert.equal(field.min,'1');assert.equal(field.max,String(limit));
  assert.ok(field.labels.length);
  assert.equal(settings().querySelector('select[data-set='+key+']'),null);
  const input=v=>{field.value=v;field.dispatchEvent(new f.Event('input',{bubbles:true}))};
  const keydown=key=>field.dispatchEvent(new f.KeyboardEvent('keydown',{key,bubbles:true,cancelable:true}));
  input(custom);
  if(key==='maxImage')keydown('Enter');
  else field.dispatchEvent(new f.Event('focusout',{bubbles:true}));
  for(const invalid of ['',0,limit+1,1.5]){
   input(invalid);keydown('Enter');
   assert.equal(field.getAttribute('aria-invalid'),'true');
   keydown('Escape');assert.equal(field.value,String(custom));
   assert.equal(field.getAttribute('aria-invalid'),'false')
  }
 }
 get('[data-do=setting-part][data-v=media]').click();
 get('[data-do=setting-part][data-v=limits]').click();
 assert.equal(sizeField('maxImage').value,'13');assert.equal(sizeField('maxText').value,'7');
 const range=settings().querySelector('#cr-range');
 assert.equal(range.min,'10');assert.equal(range.max,'512');assert.equal(range.value,'25');
 const number=()=>settings().querySelector('#cr-max');
 assert.equal(number().min,'5');assert.equal(number().max,'5000');
 range.value='512';range.dispatchEvent(new f.Event('input',{bubbles:true}));
 assert.equal(number().value,'512');
 settings().querySelector('[data-do=apply-limit]').click();
 assert.equal(number().value,'512');
 show('preferences-security-history');
 const mask=()=>settings().querySelector('[data-set=secrets]');
 const example=()=>settings().querySelector('.cr-redact').textContent;
 assert.equal(mask().value,'Show tail');
 assert.match(example(),/^•+\u200b?456$/);
 change(mask(),'Hide all');
 assert.match(example(),/^•+$/);
 get('[data-do=setting-part][data-v=lock]').click();
 get('[data-do=setting-part][data-v=history]').click();
 assert.equal(mask().value,'Hide all');
 assert.match(example(),/^•+$/);
 show('match-secret');
 assert.match(get('.record.selected .row-title').textContent,/•+\u200b?456$/);
 show('match-masked');
 assert.doesNotMatch(get('#stage').textContent,/•+\u200b?456/);
 // Without Paste on click the menu selects in place and never opens History.
 show('match-menu');
 const item=[...d.querySelectorAll('[data-do=menu-select]')].at(-1).dataset.v;
 get('[data-do=menu-select][data-v="'+item+'"]').click();
 assert.ok(get('.status-menu'));
 assert.equal(get('.menu-record.selected').dataset.row,item);
 show('setup-6');
 assert.match(get('.finish-guide').textContent,/starts saving new copies when you finish/);
 show('setup-4');
 assert.match(get('#stage').textContent,/starts saving when you finish or skip setup/);
 assert.doesNotMatch(get('#stage').textContent,/CopyNext|Enable clipboard capture/);
};
