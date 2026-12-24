// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const choose=(action,id)=>get(`[data-do="${action}"][data-v="${id}"]`).click();
 const set=(binding,value)=>{
  const field=get('[data-change='+binding+']');
  field.value=value;
  field.dispatchEvent(new f.Event('change',{bubbles:true}))
 };
 const key=value=>d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{key:value,bubbles:true,cancelable:true}));
 for(const id of ['match-strip','match-strip-multi','setup-strip','review-strip','updates-strip']){
  show(id);
  const card=get('.strip-entry[data-kind=video].has-image');
  assert.ok(card,id+' video thumbnail');
  const poster=card.querySelector('[data-do=strip-pick]');
  const play=card.querySelector('[data-do=strip-media]');
  assert.ok(poster.querySelector('.strip-poster'));
  assert.equal(f.getComputedStyle(card).display,'grid');
  assert.equal(f.getComputedStyle(play).gridArea,'1/1');
  assert.equal(f.getComputedStyle(poster).gridArea,'1/1');
  assert.equal(f.getComputedStyle(play).placeSelf,'center');
  assert.equal(f.getComputedStyle(play).inset,'auto')
 }
 for(const id of ['match-strip','match-strip-multi']){
  show(id);
  click('strip-pick');
  assert.match(get('#toast').textContent,/Paste preview/);
  click('strip-options');click('strip-click');
  click('strip-pick');assert.ok(get('#toast').hidden);
  assert.ok(get('.strip-use'));
  click('full');choose('bar','window');click('try-strip');
  click('strip-pick');assert.ok(get('#toast').hidden)
 }
 for(const id of ['match-strip','match-strip-multi']){
  show(id);click('strip-options');click('strip-auto-peek');
  click('strip-pick');
  const current=()=>get('.strip-entry.selected').dataset.row;
  const first=current();
  assert.equal(get('.strip>.peek').dataset.peek,first);
  assert.ok(get('#toast').hidden);
  key('ArrowRight');assert.notEqual(current(),first);
  assert.equal(get('.strip>.peek').dataset.peek,current());
  assert.ok(get('#toast').hidden);
  key(' ');assert.equal(get('.strip>.peek'),null);
  key('ArrowLeft');assert.equal(get('.strip>.peek').dataset.peek,first);
  key('Enter');assert.match(get('#toast').textContent,/Paste preview/);
  click('strip-options');click('strip-click');
  assert.equal(get('.strip>.peek'),null);
  click('strip-pick');assert.match(get('#toast').textContent,/Paste preview/);
 }
 show('strip-auto-peek');assert.ok(get('.strip>.peek'));
 show('view-strip');
 const checked=name=>get('[data-v='+name+']').getAttribute('aria-checked');
 assert.equal(checked('stripPeek'),'false');
 choose('pref-toggle','stripPeek');
 assert.equal(checked('stripPaste'),'false');
 assert.equal(checked('stripPeek'),'true');
 click('try-strip');click('strip-pick');
 assert.ok(get('.strip>.peek'));
 show('setup-strip');
 choose('wiz-toggle','stripPeek');assert.equal(checked('stripPaste'),'false');
 choose('wiz-step','6');click('finish');click('strip-pick');
 assert.ok(get('.strip>.peek'));
 show('view-rows');
 const choice=key=>get('[data-change=row-'+key+']').value;
 assert.equal(choice('stripPaste'),'click');
 assert.equal(choice('pasteOnClick'),'button');
 assert.equal(choice('menuPaste'),'button');
 set('row-stripPaste','button');
 set('row-pasteOnClick','click');
 assert.equal(choice('stripPaste'),'button');
 assert.equal(choice('menuPaste'),'button');
 show('setup-strip');
 assert.equal(get('[data-v=stripPaste]').getAttribute('aria-checked'),'true');
 choose('wiz-toggle','stripPaste');choose('wiz-layout','side');
 assert.equal(get('[data-v=pasteOnClick]').getAttribute('aria-checked'),'false');
 choose('wiz-layout','strip');
 assert.equal(get('[data-v=stripPaste]').getAttribute('aria-checked'),'false');
 show('match-strip');
 assert.equal(get('.strip-numbers').textContent,'⌘1–9');
 assert.ok(get('.strip-entry .strip-title .strip-more'));
 const current=get('.strip-entry.selected').dataset.row;
 key('ArrowRight');
 assert.notEqual(get('.strip-entry.selected').dataset.row,current);
 assert.equal(d.activeElement,get('.strip-entry.selected [data-do=strip-pick]'));
 assert.ok(get('#toast').hidden);
 key('Enter');
 assert.match(get('#toast').textContent,/Paste preview/);
 click('strip-options');click('strip-click');
 assert.ok(get('.strip-use'));
 get('.strip-use').click();
 assert.match(get('#toast').textContent,/Paste preview/);
 show('strip-narrow');
 for(const limit of [2,3,4]){
  click('strip-options');choose('strip-rows',limit);
  assert.equal(get('#stage>.strip').style.width,'');
  assert.equal(get('.strip-bank').style.getPropertyValue('--lines'),String(limit))
 }
 show('strip-peek');
 assert.ok(get('.strip>.peek>.poster'));
 click('toggle-peek');
 for(const [id,part] of [['movie','.cr-player'],['photo','.poster'],['sound','.cr-track'],['pdf','.cr-pdf'],['swift','pre.source'],['note','.reading']]){
  choose('strip-pick',id);key(' ');
  assert.ok(get('.strip>.peek '+part),'Expected expanded '+id);
  key(' ');assert.equal(get('.strip>.peek'),null)
 }
 for(const mode of ['light','dark']){
  f.studio.show('list-peek',mode,'ice-fold','folded-tail');
  const shortcut=()=>get('.history-foot .peek-shortcut');
  const rest=()=>{
   const code=f.getComputedStyle(shortcut().querySelector('kbd'));
   return [f.getComputedStyle(shortcut()).color,code.backgroundColor,code.boxShadow,code.border]
  };
  assert.equal(shortcut().getAttribute('aria-expanded'),'true');
  const expanded=rest();
  click('toggle-peek');
  assert.equal(shortcut().getAttribute('aria-expanded'),'false');
  assert.deepEqual(rest(),expanded);
  assert.equal(expanded[0],f.getComputedStyle(get('.history-foot .status-action:not(.peek-shortcut)')).color);
 }
 show('match-history');click('views');set('layout-indicator','bar');
 assert.ok(get('.row-main>.color-bar+.digit'));
 assert.equal(get('.row-main>.digit+.color-bar'),null);
 show('setup-3');choose('wiz-layout','strip');
 const sample='.mini-window>.strip';
 for(const [limit,columns] of [[1,4],[2,5],[3,5],[4,4]]){
  set('wiz-rows',limit);
  assert.equal(get(sample).dataset.columns,String(columns));
  assert.equal(get(sample).style.width,(columns*107+19)+'px')
 }
 choose('wiz-step','6');
 assert.ok(get(sample));
 show('slide-4');choose('story-choice','strip');assert.ok(get(sample));
};
