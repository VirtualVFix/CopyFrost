// SPDX-License-Identifier: GPL-3.0-or-later
// The filter and transform editors. The app has the same limits, step kinds and saving rules.
module.exports=({show,get,click,d,f,assert})=>{
 const save=()=>get('[data-do=store-custom]');
 const text=()=>get('#overlay .sheet').textContent;
 const change=(selector,value)=>{
  const el=get(selector);el.value=value;
  el.dispatchEvent(new f.Event(el.tagName==='SELECT'?'change':'input',{bubbles:true}))
 };
 const run=()=>{click('test-rule');return get('#test-feedback').textContent};

 // Only one text layer: the clear text over the colored one must not have a fill of its own.
 show('filter-code');
 assert.match(f.getComputedStyle(get('.source-box textarea')).background,/none|rgba\(0, 0, 0, 0\)|^$/);

 // Any code runs in the app, on the sample only.
 for(const id of ['filter-code','transform-code']){show(id);assert.match(text(),/Only the test sample is used\. Protected records are excluded\./);assert.doesNotMatch(text(),/listed examples/)}
 show('filter-code');

 // Filter code is for tests. It is never saved, also after it passes.
 assert.match(get('#test-feedback').textContent,/^Test the code/);
 assert.match(run(),/^Match/);
 assert.ok(save().disabled);
 assert.match(get('.sheet-foot').textContent,/Code can’t be saved\. Use Rules\./);
 save().disabled=false;save().click();
 assert.ok(get('#builder-title'),'A forced save keeps the editor open');
 get('[data-do=editor-mode][data-v=rules]').click();
 run();assert.ok(!save().disabled);
 assert.doesNotMatch(get('.sheet-foot').textContent,/can’t be saved/);

 // Each editor names its own limits.
 const limits=id=>{show(id);click('limits');return get('.explanation').textContent};
 assert.match(limits('filter-builder'),/^Local limits.*16 conditions/);
 assert.match(limits('filter-code'),/16 comparisons/);
 assert.match(limits('transform-builder'),/16 steps/);
 assert.match(limits('transform-code'),/1,000 loop iterations/);
 for(const id of ['filter-builder','filter-code','transform-builder','transform-code'])assert.doesNotMatch(limits(id),/Proposed/);

 // Both steps the app had before the design.
 show('transform-builder');
 assert.deepEqual(Array.from(get('[data-change=rule-op-0]').options,o=>o.textContent),
  ['Trim spaces','Uppercase','Lowercase','Replace','Replace first','Add prefix','Add suffix','Remove blank lines','Convert color']);
 click('rule-minus');
 change('[data-change=rule-op-0]','first');
 assert.match(run(),/Supply text/);
 change('[data-bind=rule-input-0]','a');change('[data-bind=rule-to-0]','o');
 change('[data-bind=sample-text]','sail away');
 assert.equal(run(),'soil away');
 change('[data-change=rule-op-0]','color');
 change('[data-bind=sample-text]','#0A84FF');
 assert.equal(run(),'#0A84FF');
 change('[data-change=rule-value-0]','RGB');
 assert.equal(run(),'rgb(10, 132, 255)');
 change('[data-bind=sample-text]','harbor');
 assert.match(run(),/valid channels/);
 assert.ok(save().disabled);
 show('match-history')
};
