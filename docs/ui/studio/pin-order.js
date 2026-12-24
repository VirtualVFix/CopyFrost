// SPDX-License-Identifier: GPL-3.0-or-later
// Keep reorder events local to the active Settings list, separate from History drags.
let movingPin=null;
function pinnedRow(target){
 const row=target.closest?.('[data-pin-row]');
 if(!row||!row.isConnected||row.closest('[inert]')||S.modal||S.locked)return null;
 return row.dataset.pinRow.startsWith(S.page+'|')?row:null
}
function placePin(row,index){
 const [type,id]=row.dataset.pinRow.split('|');
 const pins=prefs()[type],from=pins.indexOf(id);
 if(from<0||index<0||index>=pins.length||from===index)return;
 pins.splice(from,1);pins.splice(index,0,id);
 recordPins(type);
 render(true);
 const moved=$$('[data-pin-row]').find(entry=>entry.dataset.pinRow===row.dataset.pinRow);
 moved.focus({preventScroll:true});
 keepInList(moved,moved.parentElement);
}
function clearPinDrop(){
 movingPin?.classList.remove('pin-moving');
 movingPin=null;
 $$('.pin-insert-before,.pin-insert-after').forEach(el=>el.classList.remove('pin-insert-before','pin-insert-after'))
}
document.addEventListener('keydown',e=>{
 const row=pinnedRow(e.target);
 if(!row||e.target!==row||e.isComposing||e.altKey||e.ctrlKey||e.metaKey||e.shiftKey)return;
 if(e.key!=='ArrowUp'&&e.key!=='ArrowDown')return;
 e.preventDefault();e.stopImmediatePropagation();
 placePin(row,[...row.parentElement.children].indexOf(row)+(e.key==='ArrowDown'?1:-1))
},true);
document.addEventListener('click',e=>{
 const row=pinnedRow(e.target);
 if(row&&!e.target.closest('button'))row.focus({preventScroll:true})
});
document.addEventListener('dragstart',e=>{
 clearPinDrop();
 const row=pinnedRow(e.target);
 if(!row)return;
 movingPin=row;
 row.classList.add('pin-moving');
 e.dataTransfer.effectAllowed='move';
 e.dataTransfer.setData('text/plain','')
});
function pinDestination(e){
 const row=pinnedRow(e.target);
 if(!movingPin?.isConnected||!row||row.parentElement!==movingPin.parentElement)return null;
 const box=row.getBoundingClientRect();
 return {row,after:e.clientY>=box.top+box.height/2}
}
document.addEventListener('dragover',e=>{
 if(!movingPin)return;
 const target=pinDestination(e);
 $$('.pin-insert-before,.pin-insert-after').forEach(el=>el.classList.remove('pin-insert-before','pin-insert-after'));
 if(!target)return;
 e.preventDefault();e.dataTransfer.dropEffect='move';
 if(target.row!==movingPin)target.row.classList.add(target.after?'pin-insert-after':'pin-insert-before')
});
document.addEventListener('drop',e=>{
 const target=pinDestination(e),source=movingPin;
 clearPinDrop();
 if(!target)return;
 e.preventDefault();
 const rows=[...source.parentElement.children];
 const offset=rows.indexOf(target.row)+Number(target.after);
 placePin(source,offset-Number(rows.indexOf(source)<offset))
});
document.addEventListener('dragend',clearPinDrop);
