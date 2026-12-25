// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,assert})=>{
 const mark=q=>get(q+' .deadline');
 // Every running deadline has the timer icon and the color of the time left.
 show('match-secret');
 assert.equal(mark('.preview-name').dataset.urgency,'soon');
 assert.ok(mark('.preview-name').querySelector('use[href="#i-timer"]'));
 assert.ok(mark('.record').querySelector('use[href="#i-timer"]'));
 // The protected preview names no characters, in the text font of the panel.
 show('feature-secret-info');
 assert.equal(get('.approved-surface').shadowRoot.querySelector('.cr-secret-body .cr-cover-title').textContent,'Protected item');
 // Item details of a protected record: the same words as the app, in a popover at the info button.
 show('match-secret-info');
 const fields=[...get('.item-dl').children].map(el=>el.textContent);
 assert.deepEqual(fields.slice(0,4),['Type','Protected item','Protection','Detected automatically']);
 assert.ok(mark('.item-dl').querySelector('use[href="#i-timer"]'));
 assert.ok(get('.item-dialog.anchored'));
 // Save options closes Save to File without saving and opens the Save to File group in General.
 for(const scene of ['match-history','match-secret-visible']){
  show(scene);
  get('[data-do=save-item]').click();
  assert.equal(get('[data-bind=save-name]').value,scene==='match-history'?'CopyFrost item':'Protected item',scene);
  get('[data-do=save-options]').click();
  assert.equal(get('#overlay').hidden,true,scene);
  assert.ok([...get('#stage').querySelectorAll('h3')].some(h=>h.textContent==='Save to File'),scene);
  assert.equal(get('[data-do=do-save]'),null,scene);
 }
};
