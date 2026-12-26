// SPDX-License-Identifier: GPL-3.0-or-later
// Null destinations deliberately leave future links inside the prototype.
// The public repository is also the support page. It has to exist before a build with these links ships.
const projectPage='https://github.com/VirtualVFix/CopyFrost';
const helpTopics={
 start:{label:'Getting Started',icon:'doc',destination:'Website guide',url:null,
  note:'This will open the Getting Started guide on the CopyFrost website.'},
 faq:{label:'Frequently Asked Questions',icon:'help',destination:'Website documentation',url:null,
  note:'This will open the FAQ on the CopyFrost website.'},
 feedback:{label:'Send Feedback…',icon:'edit',color:'#3978ce',destination:'Private email',
  note:'Share what works well or what could be better. Your message is intended for the CopyFrost team.',
  fields:[['subject','Subject','What is your feedback about?'],['message','Feedback','Describe your experience with CopyFrost.',6]]},
 bug:{label:'Report a Bug…',icon:'warn',color:'#cd7936',destination:'Private email',
  note:'Describe the problem so the support team can reproduce it.',
  fields:[['subject','Summary','What went wrong?'],['steps','Steps to reproduce','List the actions that led to the problem.',3],
   ['expected','Expected result','What did you expect to happen?',2],['actual','Actual result','What happened instead?',2],
   ['email','Reply email (optional)','name@example.com']]},
 feature:{label:'Suggest a Feature…',icon:'sparkle',color:'#8360c9',destination:'Website suggestions',
  note:'Tell us what you want to do and how the change would help.',
  fields:[['subject','Feature name','Give your idea a short title'],['need','What problem would this solve?','Describe what you are trying to do.',3],
   ['idea','How should it work?','Describe the change you would like to see.',4]]},
 rate:{label:'Rate on the App Store…',icon:'star',destination:'App Store',url:null,
  note:'This will open the CopyFrost app page in the App Store once the listing is available.'},
 support:{label:'Support',icon:'help',url:projectPage+'/blob/main/SUPPORT.md'},
 privacy:{label:'Privacy Policy',icon:'hand',url:projectPage+'/blob/main/PRIVACY.md'},
 website:{label:'Website',icon:'link',destination:'CopyFrost website',url:null,
  note:'This will open the CopyFrost website when it is available.'},
 source:{label:'Source Code',icon:'code',url:projectPage},
 about:{label:'About CopyFrost',icon:'info'}
};
const helpOrder=['start','faq',null,'feedback','bug','feature','rate',null,'support','privacy','website','source','about'];
const helpAvailable=key=>!key||sceneAvailable('help-'+key);
const helpTitle=topic=>topic.label.replace(/…$/,'');
function helpCommands(){
 return helpOrder.filter(helpAvailable).map(key=>{
  if(!key)return '<hr>';
  const topic=helpTopics[key];
  const mark=debugReview&&debugScene('help-'+key)?debugBadge():'';
  return btn(icon(topic.icon)+'<span>'+esc(topic.label)+'</span>'+grow+mark,'help-action',key,'command')
 }).join('')
}
function showHelpMenu(){
 const button=$('#menubar [data-do=bar][data-v=help]');
 if(!button||S.modal)return;
 popupOrigin=button;
 popupAt(button,helpCommands(),'bar-help');
 button.setAttribute('aria-expanded','true');
 $('#popover .menu').setAttribute('aria-label','Help');
 $('#popover .menu').setAttribute('role','group')
}
function openHelpTopic(key){
 const topic=helpTopics[key];
 if(!topic||S.modal||!helpAvailable(key))return;
 closePopup();
 if(key==='about'){go('about');return}
 if(topic.url){window.open(topic.url,'_blank','noopener,noreferrer');return}
 $('#menubar [data-do=bar][data-v=help]')?.focus({preventScroll:true});
 modal('support',{key,phase:topic.fields?'form':'pending',values:{},includeLogs:false});
 focusSupport()
}
function focusSupport(){
 const m=S.modal;
 if(m?.name!=='support')return;
 const query={form:'[data-support]',review:'[data-do=support-edit]',discard:'[data-do=support-keep]',
  pending:'[data-do=support-done]',done:'[data-do=support-done]'}[m.phase];
 $('#overlay '+query)?.focus({preventScroll:true})
}
function supportFormField([key,title,hint,rows],values){
 const value=esc(values[key]),id='support-'+key;
 const common=`id="${id}" data-support="${key}" placeholder="${esc(hint)}" autocomplete="off" ${key==='email'?'':'required'}`;
 const field=rows?`<textarea ${common} rows="${rows}" maxlength="3000">${value}</textarea>`:
  `<input ${common} type="${key==='email'?'email':'text'}" maxlength="${key==='email'?254:140}" value="${value}">`;
 return `<label class="stack-label" for="${id}">${esc(title)}${field}</label>`
}
const supportDone={'Opened in Mail':'Check the draft and send it from your mail app.',
 Copied:'The text is on the clipboard.',Saved:'The text is in the file you chose.'};
// Fixed fixtures only. Do not query the host, read an app log or infer device identifiers.
const bugLogSample=[
 '10:14:03  Info     Settings opened',
 '10:14:09  Info     History layout changed',
 '10:14:10  Warning  Preview unavailable'
].join('\n');
function bugDiagnostics(review,includeLogs){
 const logControl=review
  ? `<small>${includeLogs?'App logs attached · 3 sample events':'App logs not attached'}</small>`
  : `<div class="line"><label for="support-logs">Attach app logs</label>${grow}
     ${btn('<span></span>','support-logs','','switch','Attach app logs',' id="support-logs" role="switch"'+attrs('aria-checked',includeLogs))}</div>`;
 return `<section class="bug-diagnostics" aria-label="App and system information">
   <div class="line"><strong>App and system</strong></div>
   <div class="bug-environment">CopyFrost 0.1.0 (build 1) · macOS 15.6 · Apple silicon</div>
   ${logControl}
   ${includeLogs?`<details class="bug-logs"${review?' open':''}><summary>Preview app logs</summary><pre>${esc(bugLogSample)}</pre></details>`:''}
  </section>`
}
function supportWindow(){
 const {key,phase,values}=S.modal,topic=helpTopics[key],title=helpTitle(topic);
 const done=primary('Done','support-done');
 const cancel=btn('Cancel','support-close');
 const header=(name,detail)=>`<div class="support-heading">${tile(topic.icon,topic.color||'#387ed5','big')}
  <div><h2>${esc(name)}</h2><p>${esc(detail)}</p></div></div>`;
 const footer=buttons=>`<footer class="window-foot">${buttons}</footer>`;
 let content;
 if(phase==='pending'){
  content=header('Link coming soon',topic.note)+footer(grow+done)
 }else if(phase==='done'){
  const note=S.modal.result==='Copied'&&key==='feature'?'Paste the text into the form on the website.':supportDone[S.modal.result];
  content=header(S.modal.result,note)+footer(grow+done)
 }else if(phase==='discard'){
  content=header('Discard this draft?','Closing the window will remove everything you entered.')+
   footer(grow+btn('Keep editing','support-keep')+btn('Discard draft','support-done','','btn destructive'))
 }else if(phase==='review'){
  const rows=topic.fields.filter(([id])=>values[id]?.trim()).map(([id,label])=>
   `<dt>${esc(label)}</dt><dd data-draft-preview>${esc(values[id].trim())}</dd>`).join('');
  content=header(key==='bug'?'Review your report':'Review your message',
    key==='feature'?'This is the complete text. Paste it into the form on the website.':'This is the complete text of the draft.')+
   `<div class="support-review" data-scroll="support-review">
    ${key==='bug'?bugDiagnostics(true,S.modal.includeLogs):''}<dl>${rows}</dl></div>`+
   footer(btn('Edit','support-edit')+grow+cancel+btn('Copy','support-copy')+btn('Save…','support-save')+
    primary(key==='feature'?'Copy and Open Website':'Open in Mail','support-submit'))
 }else{
  content=header(topic.destination,topic.note)+
   `<div class="support-fields" data-scroll="support-fields">
    ${key==='bug'?bugDiagnostics(false,S.modal.includeLogs):''}
    ${topic.fields.map(field=>supportFormField(field,values)).join('')}
    <small>${key==='bug'?'Logs exclude clipboard contents, file paths and account details.':'No clipboard contents, files or logs are attached.'}</small></div>`+
   footer('<div role="alert" id="support-error" hidden></div>'+grow+cancel+primary('Review…','support-review'))
 }
 return `<section class="window support-window" data-topic="${key}" role="dialog" aria-modal="true" aria-label="${esc(title)}">
  ${windowTitle(title,'support-close',debugReview&&debugScene('help-'+key)?debugBadge():'')}${content}</section>`
}
document.addEventListener('input',event=>{
 const field=event.target;
 if(!field.dataset.support||S.modal?.name!=='support'||S.modal.phase!=='form')return;
 S.modal.values[field.dataset.support]=field.value;
 field.removeAttribute('aria-invalid');field.removeAttribute('aria-describedby');
 $('#support-error').hidden=true
});
function supportAction(action){
 const m=S.modal;
 if(m?.name!=='support')return;
 if(action==='support-logs'&&m.key==='bug'&&m.phase==='form'){
  m.includeLogs=!m.includeLogs;
  $('#overlay .bug-diagnostics').outerHTML=bugDiagnostics(false,m.includeLogs);
  $('#support-logs').focus({preventScroll:true});return
 }
 if(action==='support-close'){
  if(m.phase==='discard')m.phase=m.previous;
  else if(m.includeLogs||Object.values(m.values).some(value=>value.trim())){m.previous=m.phase;m.phase='discard'}
  else return cancelModal()
 }else if(action==='support-done')return cancelModal();
 else if(action==='support-keep')m.phase=m.previous;
 else if(action==='support-edit')m.phase='form';
 else if(['support-submit','support-copy','support-save'].includes(action)&&m.phase==='review'){
  // The app can't know whether the person sends the message, so it never says Sent.
  m.result=action==='support-save'?'Saved':action==='support-copy'||m.key==='feature'?'Copied':'Opened in Mail';
  m.values={};m.includeLogs=false;m.phase='done'
 }else if(action==='support-review'&&m.phase==='form'){
  for(const field of $$('#overlay [data-support]')){
   if(field.required&&!field.value.trim()||!field.validity.valid){
    field.setAttribute('aria-invalid','true');field.setAttribute('aria-describedby','support-error');
    const error=$('#support-error');error.hidden=false;
    error.textContent=field.type==='email'?'Enter a valid email address or leave it blank.':'Complete the highlighted field before reviewing.';
    field.focus();return
   }
  }
  m.phase='review'
 }else return;
 paintOverlay();focusSupport()
}
