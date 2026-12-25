// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const text=q=>get(q)?.textContent.replace(/\s+/g,' ').trim()||'';
 const buttons=()=>[...d.querySelectorAll('.transform-review .sheet-foot button')].map(b=>b.textContent);
 const captions=()=>[...d.querySelectorAll('.transform-review h3')].map(h=>h.textContent);
 // A missing symbol draws nothing and reports no error.
 const drawn=id=>{for(const use of d.querySelectorAll('.transform-review svg use'))assert.ok(d.querySelector(use.getAttribute('href')),id+' '+use.getAttribute('href'))};
 // Every transform window links to the other transforms. Nothing there is a second push button.
 for(const [id,title,caption,actions] of [
  ['match-quotes','Smart → straight quotes','Result · Plain text',['Cancel','Replace item…','Paste result']],
  ['match-pretty','JSON pretty-print','Result · Plain text',['Cancel','Replace item…','Paste result']],
  ['match-color-format','Color format','Result · CMYK',['Cancel','Replace item…','Paste result']],
  ['match-terminal','Restore terminal layout',null,['Cancel','Replace stored item…','Paste result']]]){
  show(id);
  assert.equal(text('#transform-title'),title,id);
  assert.equal(get('[data-do=other-transforms]').className,'link',id);
  assert.deepEqual(buttons(),['Other transforms…',...actions],id);
  assert.equal(captions()[0],'Original · Text',id);
  if(caption)assert.equal(captions()[1],caption,id);else assert.match(captions()[1],/^Result · \d+ lines$/,id);
  assert.match(text('.review-note'),/keeps the original/,id);
  drawn(id)
 }
 // Format and width lead to their saved defaults.
 for(const [id,label] of [['match-color-format','Color settings…'],['match-terminal','Terminal settings…']]){
  show(id);
  assert.equal(text('.transform-controls .link'),label,id);
  assert.ok(get('.transform-controls .link').nextElementSibling.matches('select,.select,label'),id)
 }
 // The replacement question keeps both texts in the same window. Back changes nothing.
 for(const id of ['match-replace-item','match-terminal-replace']){
  show(id);
  assert.equal(text('#transform-title'),'Replace stored item?',id);
  assert.deepEqual(buttons(),['Back','Replace stored item'],id);
  assert.equal(captions().length,2,id);
  assert.equal(get('.transform-controls'),null,id);
  assert.match(text('.review-warning'),/Nothing will be pasted\.$/,id);
  drawn(id);
  click('replace-back');
  assert.ok(buttons().includes('Cancel'),id)
 }
 show('match-replace-item');
 d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));
 assert.ok(get('.transform-review [data-do=replace-review]'));
 const result=d.querySelectorAll('.transform-review pre')[1].textContent;
 click('replace-review');click('confirm-replace');
 assert.equal(get('.transform-review'),null);
 assert.ok(text('.preview').includes(result.trim().split('\n')[0].replace(/\s+/g,' ')));
 // A failure shows in the same window: one card, a distance to the button row and nothing to paste or save.
 show('feature-invalid');
 assert.equal(text('#transform-title'),'JSON pretty-print');
 assert.equal(text('.review-failure b'),'This text isn’t valid JSON.');
 assert.equal(f.getComputedStyle(get('.review-failure')).marginBottom,'12px');
 assert.deepEqual(buttons(),['Other transforms…','Cancel']);
 assert.deepEqual(captions(),['Original · Text']);
 // The link leads to the list of transforms.
 show('match-quotes');click('other-transforms');
 assert.ok(get('#overlay [data-do=apply-transform]'))
};
