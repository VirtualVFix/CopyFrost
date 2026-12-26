// SPDX-License-Identifier: GPL-3.0-or-later
// DOM checks only. jsdom supplies neither layout nor a native clipboard.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {JSDOM,VirtualConsole}=require('jsdom');
const errors=[];
const virtualConsole=new VirtualConsole();
virtualConsole.on('jsdomError',e=>errors.push(e.message));
const read=file=>fs.readFileSync(__dirname+'/'+file,'utf8');
function polyfill(w){
 w.matchMedia=()=>({matches:false,addEventListener(){}});
 w.HTMLElement.prototype.scrollIntoView=w.HTMLElement.prototype.scrollTo=w.scrollTo=()=>{};
 w.ResizeObserver=class{observe(){} disconnect(){}};
 Object.assign(w,{TextEncoder,TextDecoder,structuredClone,CSS:{escape:x=>x}});
}
const {window:w}=new JSDOM(read('../studio.html'),{url:'file:///studio.html',virtualConsole,
 runScripts:'dangerously',pretendToBeVisual:true,beforeParse:polyfill});
const $=q=>w.document.querySelector(q);
const iframe=$('iframe');
const f=iframe.contentWindow,d=f.document,get=q=>d.querySelector(q);
polyfill(f);
Object.defineProperty(iframe,'srcdoc',{set(html){
 // jsdom does not parse iframe.srcdoc. Run its inline script in the child document.
 d.open();d.write(html);d.close();
 iframe.onload();
}});
function script(name){
 const s=w.document.createElement('script');s.textContent=read(name+'.js');w.document.body.append(s)
}
for(const name of ['snapshot','spec','studio'])script(name);
assert.deepEqual(errors,[]);
const api=f.studio;
const ids=new Set(w.eval('catalog.map(scene=>scene.id)'));
if(process.argv.includes('--catalog')){
 console.log(JSON.stringify([...ids]));
 process.exit(0);
}
for(const target of w.eval("flows.flatMap(flow=>flow[4].map(node=>node.split('|')[1])).filter(Boolean)")){
 assert.ok(ids.has(target),'Missing diagram scene '+target)
}
for(const spec of w.snapshot.specs){
 for(const id of spec.scenes)assert.ok(ids.has(id),'Unknown scene '+id+' in '+spec.id)
}
function show(id){api.show(id,'dark','ice-fold','folded-tail')}
function click(cmd){get('[data-do="'+cmd+'"]').click()}
function testFlow(){
 assert.equal(api.route(),'match-history');
 $('#inspect').click();
 const pin=get('[data-do=pin-row]'),before=pin.outerHTML;
 pin.click();
 assert.match($('#panel').textContent,/Toggle the pin/);
 assert.equal(get('[data-do=pin-row]').outerHTML,before);
 $('.tabs button:nth-child(3)').click();
 assert.ok($('#nodes').children.length>24);
 $('.tabs button:nth-child(2)').click();
 assert.ok($('.flow'));
 $('.tabs button:last-child').click();
 assert.equal($('#rules').children.length,w.snapshot.decisions.length);
 $('.tabs button').click();
 $('#try').click();
 const cleanupTab='[data-v=cleanup].side-tab';
 const escape=el=>el.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Escape',bubbles:true}));
 const selected=()=>d.querySelectorAll('[data-clean-id]:checked').length;
 for(const route of ['history-full','menu-full','preferences-capture-limits']){
  show(route);click('open-cleanup');
  assert.ok(get('.settings-grid .tab-cleanup .cleanup-filters'));
  assert.ok(get(cleanupTab+'[aria-pressed=true]'));
  assert.equal(d.querySelectorAll('#stage .window').length,1);
 }
 show('settings');
 get(cleanupTab).click();
 assert.ok(get('.settings-grid .tab-cleanup'));
 const search=get('[data-bind=settings-search]');
 search.value='Clean Up History';
 search.dispatchEvent(new f.Event('input',{bubbles:true}));
 search.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Enter',bubbles:true}));
 assert.ok(get(cleanupTab+'[aria-pressed=true]'));
 get('.tab-cleanup').dispatchEvent(new f.KeyboardEvent('keydown',{key:'f',metaKey:true,bubbles:true}));
 assert.equal(d.activeElement,get('[data-bind=settings-search]'));
 show('cleanup');
 assert.equal(d.querySelectorAll('.tab-cleanup [role=switch]').length,1);
 assert.ok(get('[data-do=clean-toggle][data-v=pins]'));
 assert.equal(d.querySelectorAll('[data-clean-id]').length,23);
 assert.equal(selected(),21);
 click('clean-all');assert.equal(selected(),23);
 click('clean-none');assert.equal(selected(),0);
 assert.ok(get('[data-do=clean-review]').disabled);
 click('clean-reset');assert.equal(selected(),21);
 const query=()=>get('[data-bind=clean-query]');
 const searchFor=text=>{
  const el=query();el.value=text;el.dispatchEvent(new f.Event('input',{bubbles:true}));
  return Array.from(d.querySelectorAll('[data-clean-id]'),row=>row.dataset.cleanId);
 };
 assert.equal(d.querySelectorAll('.cleanup-filters input[type=text]').length,1);
 assert.ok(searchFor('  fInDeR  ').includes('archive-film'));
 assert.deepEqual(searchFor('*chapter*'),['archive-review']);
 assert.deepEqual(searchFor('*.pdf'),['pdf','archive-pdf']);
 assert.equal(searchFor('*').length,21); // protected records never participate
 assert.equal(searchFor('  ').length,23);
 assert.equal(searchFor('*review*').length,6);
 assert.equal(selected(),6);
 click('clean-none');assert.equal(selected(),0);
 click('clean-all');assert.equal(selected(),6);
 for(const id of ['terminal','pdf','reply','archive-draft'])get('[data-clean-id="'+id+'"]').click();
 click('clean-review');
 assert.match(get('#overlay dl').textContent,/Search\*review\*MatchWildcard in any field/);
 assert.equal(d.activeElement.dataset.do,'cancel-modal');
 escape(d.activeElement);
 assert.ok(get('#overlay').hidden);
 assert.equal(selected(),2);
 click('clean-review');click('clean-confirm');
 assert.match(get('#overlay [role=dialog]').textContent,/23 items left/);
 assert.equal(d.activeElement.dataset.do,'clean-done');
 assert.equal(api.route(),'cleanup-done');
 click('clean-done');
 assert.ok(get('#overlay').hidden);
 assert.ok(get(cleanupTab+'[aria-pressed=true]'));
 assert.equal(query().value,'*review*');
 assert.equal(selected(),0);
 show('preferences-security-history');
 const security=get('.approved-surface').shadowRoot;
 assert.equal(security.querySelector('[data-do=clear-history]'),null);
 assert.doesNotMatch(security.textContent,/Remove unpinned records/);
 show('cleanup-wildcards');
 assert.equal(selected(),6);
 click('clean-unpinned');
 assert.match(get('#delete-title').textContent,/23 unpinned/);
 assert.equal(d.activeElement.dataset.do,'cancel-modal');
 click('cancel-modal');assert.equal(selected(),6);
 assert.equal(query().value,'*review*');
 click('clean-toggle');click('clean-unpinned');
 assert.match(get('#delete-title').textContent,/23 unpinned/);
 click('clean-confirm');assert.ok(get('#protected-title'));click('clean-confirm');
 assert.match(get('#receipt-message').textContent,/2 items left/);
 click('clean-done');
 assert.equal(query().value,'*review*');
 assert.ok(get('[data-do=clean-unpinned]').disabled);
 click('clean-reset');click('clean-toggle');
 assert.equal(d.querySelectorAll('[data-clean-id]').length,2);
 show('feature-clear');assert.ok(get('.tab-cleanup'));assert.ok(get('#delete-title'));
 show('settings');
 const unpinnedSearch=get('[data-bind=settings-search]');
 unpinnedSearch.value='Remove unpinned records';
 unpinnedSearch.dispatchEvent(new f.Event('input',{bubbles:true}));
 unpinnedSearch.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Enter',bubbles:true}));
 assert.equal(d.activeElement.dataset.do,'clean-unpinned');
 show('cleanup-empty');assert.ok(get('[data-do=clean-review]').disabled);
 assert.ok(get('[data-do=clean-all]').disabled);
 show('cleanup');
 click('clean-toggle');assert.equal(d.querySelectorAll('[data-clean-id]').length,25);
 click('clean-all');assert.equal(selected(),25);
 click('clean-review');click('clean-confirm');assert.ok(get('#protected-title'));
 click('cancel-modal');assert.equal(selected(),25);
 click('clean-review');click('clean-confirm');click('clean-confirm');
 assert.match(get('#overlay [role=dialog]').textContent,/0 items left/);
 escape(d.activeElement);
 assert.ok(get('#overlay').hidden);
 assert.equal(api.route(),'cleanup-empty');
 show('cleanup-done');
 assert.match(get('#overlay [role=dialog]').textContent,/23 items left/);
 click('clean-done');click('clean-reset');
 assert.match(get('.tab-cleanup .page-heading').textContent,/23 items in History/);

}
testFlow();
const context={show,get,click,d,f,assert};
require('./custom-test.cjs')(context);
require('./creation-test.cjs')(context);
require('./editors-test.cjs')(context);
require('./flags-test.cjs')({...context,w,$});
require('./telemetry-test.cjs')(context);
require('./strip-test.cjs')(context);
require('./peek-test.cjs')(context);
require('./identity-test.cjs')(context);
require('./continuity-test.cjs')(context);
require('./pending-test.cjs')(context);
require('./menu-test.cjs')(context);
require('./panel-test.cjs')(context);
require('./examples-test.cjs')(context);
require('./alerts-test.cjs')(context);
require('./search-test.cjs')(context);
require('./tour-test.cjs')(context);
require('./transforms-test.cjs')(context);
require('./surfaces-test.cjs')(context);
require('./login-test.cjs')(context);
require('./paste-test.cjs')(context);
require('./help-test.cjs')(context);
require('./media-test.cjs')(context);
require('./comparison-test.cjs')(context);
require('./icon-set-test.cjs')(context);
require('./cleanup-layout-test.cjs')(context);
require('./settings-layout-test.cjs')(context);
require('./large-cleanup-test.cjs')(context);
require('./limit-review-test.cjs')(context);
require('./inspector-test.cjs')({...context,w,$,iframe});
assert.ok(w.snapshot.updates.length>=21);
for(const [title,route] of w.snapshot.updates)assert.ok(ids.has(route),'Missing example for '+title);
for(const [old,id] of [['frost-history','match-history'],['frost-empty','match-empty'],['frost-about','about']]){
 assert.equal(w.eval('aliases')[old],id);assert.ok(ids.has(id));
}
if(process.argv.includes('--all')){
 for(const {id} of api.catalog){
  try{
   show(id);
   assert.ok(get('#stage').children.length);
   for(const root of [get('#desktop'),get('.approved-surface')?.shadowRoot].filter(Boolean)){
    const visibleCopy=[...root.querySelectorAll('h1,h2,h3,.titlebar,button,[aria-label]')].map(el=>el.textContent+' '+el.getAttribute('aria-label')).join(' ');
    const stale=visibleCopy.replaceAll('github.com/VirtualVFix/CopyNest','repository').match(/.{0,30}(?:CopyNest|CopyNext|Paper Nest|Use as Custom|Enable clipboard capture|Enable capture|Capture off|Capture is off).{0,30}/);
    assert.ok(!stale,'Outdated label '+stale?.[0])
   }
   assert.deepEqual(errors,[])
  }
  catch(e){throw Error(id+' '+e.message)}
 }
}
assert.deepEqual(errors,[]);
console.log('Inspector, navigation, cleanup and protection passed.',api.catalog.length,'app scenes indexed.');
// Let Reset's queued render finish while its document still exists.
queueMicrotask(()=>{assert.deepEqual(errors,[]);w.close()});
for(const id of ['icons','animations']){
 const {window:g}=new JSDOM(w.snapshot.frost,{virtualConsole,url:'file:///frost.html',runScripts:'dangerously',beforeParse:polyfill,pretendToBeVisual:true});
 g.studio.show('frost-'+id,'light');
 assert.equal(g.studio.route(),'frost-'+id);
 assert.equal(g.document.getElementById(id).hidden,false);
 assert.equal(g.document.getElementById(id==='icons'?'animations':'icons').hidden,true);
 if(id==='animations'){
  const glyph=()=>g.document.querySelector('#large-glyph .glyph');
  const motion=()=>g.getComputedStyle(glyph()).animation;
  const replay=g.document.getElementById('replay');
  replay.click();
  assert.match(motion(),/^fox-capture-bow /);
  assert.equal(glyph().style.getPropertyValue('--duration'),'560ms');
  assert.equal(glyph().querySelector('use').getAttribute('href'),'#i-fox-capture');
  assert.equal(g.document.querySelector('.selected-art.pulse'),null);
  const css=[...g.document.styleSheets].flatMap(sheet=>[...sheet.cssRules]);
  const bow=css.find(rule=>rule.name==='fox-capture-bow');
  const frames=[...bow.cssRules].map(rule=>rule.style.transform);
  assert.ok(frames.every(t=>/^rotate\(-?\d+deg\)$/.test(t)));
  assert.equal(frames[0],frames.at(-1));
  assert.ok(frames.includes('rotate(31deg)'));
  for(const key of ['paw','clipboard']){
   g.document.querySelector('#symbols [data-symbol='+key+']').click();
   assert.doesNotMatch(motion(),/fox-capture-bow/);
   assert.equal(glyph().style.getPropertyValue('--duration'),'350ms');
   if(key==='paw'){
    assert.equal(glyph().querySelector('.badge'),null);
    g.document.querySelector('#events [data-event=pin]').click();
    const badge=g.getComputedStyle(glyph().querySelector('.badge'));
    assert.equal(badge.width,'25%');assert.equal(badge.height,'25%');
    assert.equal(badge.inset,'55% auto auto 37.5%');
    g.document.querySelector('#events [data-event=capture]').click()
   }
  }
  g.document.querySelector('#symbols [data-symbol=fox]').click();
  assert.match(motion(),/^fox-capture-bow /);
  g.document.querySelector('#events [data-event=copy]').click();
  assert.doesNotMatch(motion(),/fox-capture-bow/)
 }
 g.close()
}
assert.deepEqual(errors,[]);
console.log('CopyFrost icon and animation settings passed.');
