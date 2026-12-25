// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,assert,f})=>{
 const shadow=()=>get('.approved-surface').shadowRoot;
 const labels=(el,tag)=>Array.from(el.querySelectorAll(tag),node=>node.textContent);
 const column=el=>assert.equal(f.getComputedStyle(el).gridTemplateColumns,'minmax(0,1fr)');
 show('guide-2');
 const guide=get('.guide-diff');
 assert.deepEqual(labels(guide,'small'),['Original','Result']);
 assert.equal(guide.children.length,2);
 column(guide);
 for(const id of ['transform-builder','transform-code','filter-builder']){
  show(id);
  const pair=get('.sample-pair');
  assert.ok(pair.firstElementChild.querySelector('textarea'));
  assert.ok(pair.lastElementChild.querySelector('#test-feedback'));
  column(pair)
 }
 show('preferences-transforms-recipes');
 const pair=shadow().querySelector('.cr-compare-text');
 assert.deepEqual(labels(pair,'small'),['Original','Result']);
 assert.ok(pair.firstElementChild.querySelector('pre').textContent);
 assert.ok(pair.lastElementChild.querySelector('pre').textContent);
 show('feature-recipe-limits');
 const editor=shadow().querySelector('.cr-script-test');
 assert.ok(editor.firstElementChild.querySelector('#cr-script-sample'));
 assert.ok(editor.lastElementChild.querySelector('#cr-script-output'));
 // jsdom does not expose computed styles for shadow roots. Parse the actual embedded stylesheet.
 const css=[...shadow().querySelectorAll('style')].map(node=>node.textContent).join('\n');
 for(const name of ['cr-script-test','cr-compare-text']){
  const rule=css.split('#swift-review .'+name+' {display:grid;')[1].split('}')[0];
  assert.ok(rule.includes('grid-template-columns:minmax(0,1fr)'))
 }
 show('match-pretty');
 const window=get('.transform-review .sheet-body');
 assert.deepEqual(labels(window,'h3'),['Original · Text','Result · Plain text']);
 assert.deepEqual([...window.children].map(el=>el.tagName),['H3','PRE','H3','PRE'])
};
