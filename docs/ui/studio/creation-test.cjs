// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const build=(id,flags={},profile='release')=>f.studio.show(id,'dark','ice-fold','folded-tail','fox',{profile,flags});
 const newButton=type=>get('[data-do=new-custom][data-v='+type+']');
 const shadow=()=>get('.approved-surface').shadowRoot;
 const menu=()=>get('[data-do=bar][data-v=file]').click();
 const search=text=>{
  const field=get('[data-bind=settings-search]');
  field.value=text;field.dispatchEvent(new f.Event('input',{bubbles:true}));
  return get('#sidebar-tabs').textContent
 };
 for(const type of ['filters','transforms']){
  const other=type==='filters'?'transforms':'filters';
  const name=type==='filters'?'New filter':'New transform';
  build(type);
  assert.ok(get('[data-change=active-'+type+']'));
  assert.ok(get('[data-do=pin-tool]'));
  assert.equal(newButton(type),null);
  assert.ok(!search(name).includes(name));
  build('all-'+type);assert.equal(newButton(type),null);
  build('match-history',{[type]:true});menu();
  assert.ok(newButton(type));assert.equal(newButton(other),null);
  assert.ok(!newButton(type).querySelector('.debug-flag'));
  newButton(type).click();assert.ok(get('#builder-title'));
  assert.equal(get('[data-do=editor-mode][data-v=code]'),null);
  assert.equal(get('#overlay .debug-flag'),null);
  build(type,{[type]:false},'debug');
  assert.equal(newButton(type),null);
  show(type);
  assert.ok(newButton(type).querySelector('.debug-flag'));
  assert.ok(search(name).includes(name+' · Debug'));
  get('.setting-hit').click();
  assert.ok(get('#overlay .debug-flag'));
  assert.ok(get('[data-do=editor-mode][data-v=code]'))
 }
 build('match-history');menu();
 assert.equal(get('[data-do=new-custom]'),null);
 build('preferences-transforms-recipes');
 assert.ok(shadow().querySelector('.cr-compare-text'));
 assert.equal(shadow().querySelector('[data-do=new-custom]'),null);
 build('preferences-transforms-format');assert.equal(shadow().querySelector('[data-do=new-color]'),null);
 build('preferences-transforms-recipes',{transforms:true,code:true});
 shadow().querySelector('[data-do=new-custom]').click();
 assert.ok(shadow().querySelector('.cr-script-editor'));
 assert.equal(shadow().querySelector('[data-do=editor-mode][data-val=code]'),null);
 build('preferences-transforms-format',{code:false},'debug');
 assert.ok(shadow().querySelector('[data-do=new-color] .debug-flag'));
 shadow().querySelector('[data-do=new-color]').click();
 assert.ok(shadow().querySelector('.cr-script-editor .debug-flag'));
 assert.equal(shadow().querySelector('[data-do=editor-mode][data-val=code]'),null);
 show('preferences-transforms-recipes');
 assert.equal(get('.page-heading [data-do=new-custom]'),null);
 assert.equal(shadow().querySelectorAll('[data-do=new-custom]').length,1);
 show('preferences-transforms-format');
 assert.ok(get('.page-heading [data-do=new-custom]'));
 show('match-history')
};
