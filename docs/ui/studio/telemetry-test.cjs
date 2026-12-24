// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,f,assert})=>{
 const root=()=>get('.approved-surface').shadowRoot;
 const q=selector=>root().querySelector(selector);
 const action=(name,value)=>q('[data-do='+name+']'+(value?'[data-val='+value+']':''));
 const period=()=>q('[data-set=usagePeriod]');
 const total=()=>q('.cr-stat-hero strong').textContent;
 // jsdom does not cascade shadow styles. Mount the actual group and its styles
 // in a temporary light DOM so editor-size rules are exercised too.
 function checkSegments(name,count,width){
  const original=action(name).parentElement;
  assert.equal(original.querySelectorAll('button').length,count);
  assert.equal(original.querySelectorAll('[aria-pressed=true]').length,1);
  const fixture=f.document.createElement('div');
  fixture.id='swift-review';
  fixture.dataset.embed='prefs';
  for(const style of root().querySelectorAll('style'))fixture.append(style.cloneNode(true));
  fixture.append(q('.cr-telemetry').cloneNode(true));
  f.document.body.append(fixture);
  try{
   const button=fixture.querySelector('[data-do='+name+']');
   const css=f.getComputedStyle(button.parentElement);
   assert.equal(css.width,width);
   assert.equal(css.display,'inline-grid');
   assert.equal(css.gridTemplateColumns,'repeat('+count+', minmax(0, 1fr))');
   assert.equal(f.getComputedStyle(button).whiteSpace,'nowrap')
  }finally{fixture.remove()}
 }
 for(const mode of ['light','dark']){
  f.studio.show('telemetry',mode,'ice-fold','folded-tail');
  assert.ok(get('.tab-telemetry>.page-heading'));
  assert.ok(q('.cr-stats-paper>.cr-stats-toolbar [data-do=usage-view]'));
  assert.equal(q('.cr-stats-toolbar [data-set=usagePeriod]'),period());
  checkSegments('usage-view',2,'222px');
  assert.equal(period().value,'Last 7 days');
  assert.equal(total(),'346');
  assert.equal(root().querySelectorAll('.cr-stat-row').length,9);
  assert.match(q('.cr-stat-bottom').textContent,/Sample data/);
  assert.equal(action('usage-share').disabled,false);
  period().value='Today';period().dispatchEvent(new f.Event('change',{bubbles:true}));
  assert.equal(root().activeElement,period());
  assert.equal(total(),'38');
  action('usage-view','features').click();
  assert.equal(root().activeElement,action('usage-view','features'));
  checkSegments('usage-filter',3,'300px');
  for(const key of ['unused','used','all','unused']){
   action('usage-filter',key).click();
   const selected=action('usage-filter',key);
   assert.equal(selected.getAttribute('aria-pressed'),'true');
   assert.equal(root().activeElement,selected);
   const count=Number(selected.textContent.split(' ').at(-1));
   assert.equal(root().querySelectorAll('.cr-stat-row').length,count)
  }
  assert.ok(q('.cr-stat-row.is-empty'));assert.equal(q('.cr-stat-row:not(.is-empty)'),null);
  action('usage-share').click();
  assert.equal(JSON.parse(q('.cr-share-dialog pre').textContent).period_days,1);
  q('.cr-share-dialog [data-do=cancel]').click();
  action('usage-clear').click();action('usage-clear-confirm').click();
  assert.ok(action('usage-clear').disabled&&action('usage-share').disabled);
  assert.equal(q('.cr-stat-row'),null);
  get('[data-do=settings-route][data-v=logs]').click();
  get('[data-do=settings-route][data-v=telemetry]').click();
  assert.equal(q('.cr-stat-row'),null);
 }
 show('telemetry-off');assert.equal(q('.cr-stats'),null);
 show('feature-telemetry-share');assert.ok(q('.cr-share-dialog'));
 show('feature-telemetry-unused');assert.ok(q('.cr-usage-bars.is-features .is-empty'))
};
