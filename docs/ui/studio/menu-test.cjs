// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const points=(selector,name)=>parseFloat(f.getComputedStyle(get(selector)).getPropertyValue(name));

 // The alerts example is the current menu with one block above the list.
 show('feature-alerts-menu');
 const block=get('.status-menu>.menu-alerts');
 assert.match(block.textContent,/Couldn’t save to history\s*Review all\s*3 unresolved alerts · 2 need attention · 1 advisory/);
 assert.ok(block.compareDocumentPosition(get('.menu-recents'))&4);
 assert.match(get('.menu').textContent,/Set Up CopyFrost…/);
 assert.equal(get('.status-menu').querySelectorAll('.menu-record').length,5);
 show('match-menu');
 assert.equal(get('.menu-alerts'),null);

 // A skipped setup names the earlier choices, a pending one has none.
 show('reminder-menu');
 assert.match(get('.status-menu>.reminder').textContent,/Your earlier choices are ready to review\./);
 assert.equal(points('.status-menu>.reminder','padding-top'),8);
 show('pending-menu');
 assert.match(get('.status-menu>.reminder').textContent,/Choose your filters and layout\./);

 show('menu-full');
 assert.equal(points('.status-menu .tile.photo-tile','height'),27);
 assert.equal(points('.status-menu .menu hr','margin-left'),0);
 for(const id of ['match-locked-menu','cf-menu-auth']){
  show(id);
  assert.equal(points('.status-menu .menu-status+.menu','min-height'),0,id)
 }

 const gears=d.querySelectorAll('symbol#i-gear');
 assert.ok(gears.length&&[...gears].every(gear=>/Z$/.test(gear.querySelector('path').getAttribute('d'))));
};
