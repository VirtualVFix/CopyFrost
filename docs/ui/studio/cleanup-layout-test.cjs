// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=function cleanupLayout({get,f,assert}){
 const style=(selector,...keys)=>{
  const element=get(selector);
  assert.ok(element,selector);
  const css=f.getComputedStyle(element);
  return keys.map(k=>css[k])
 };
 const page=()=>[
  style('.settings-body','paddingTop','paddingRight','paddingLeft','paddingBottom'),
  style('.page-heading','marginBottom','alignItems'),
  style('.page-heading h1','fontSize','letterSpacing')
 ];
 const group=()=>[
  style('.field-group>h3','fontSize','marginBottom'),
  style('.field-group>.form-box','paddingLeft','paddingRight','borderRadius','backgroundColor'),
  style('.form-row','fontSize','minHeight','paddingTop','paddingBottom')
 ];
 for(const theme of ['dark','light']){
  const open=id=>f.studio.show(id,theme,'ice-fold','folded-tail');
  open('filters');const pageMetrics=page();
  open('settings');const groupMetrics=group();
  for(const id of ['cleanup','cleanup-range','cleanup-empty','cleanup-2000']){
   open(id);
   assert.deepEqual(page(),pageMetrics,id+' page');
   assert.deepEqual(group(),groupMetrics,id+' sections');
   assert.ok(get('.tab-cleanup>.page-heading [data-do=clean-review]'));
   assert.ok(get('.tab-cleanup>.field-group>.form-box .form-row [data-do=clean-unpinned]'));
   assert.equal(get('.tab-cleanup .window-foot'),null);
   assert.equal(style('.cleanup-filters','overflow')[0],'auto');
   assert.equal(style('.cleanup-preview .clean-results','overflow')[0],'auto');
   assert.ok(get('.cleanup-filters .form-box .form-row [data-do=clean-toggle]'));
   assert.ok(get('.cleanup-filters .form-box [data-bind=clean-query]'))
  }
  // Every record keeps its title in the same column, pictures and protected records included.
  open('cleanup-all');
  const tiles=[...f.document.querySelectorAll('.cleanup-preview .clean-record>.tile')];
  assert.ok(tiles.some(t=>t.classList.contains('photo-tile')));
  for(const tile of tiles){
   const {width,height}=f.getComputedStyle(tile);
   assert.deepEqual([width,height],['22px','22px'],tile.className)
  }
 }
};
