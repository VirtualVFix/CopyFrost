# SPDX-License-Identifier: GPL-3.0-or-later
"""Keep the two clipboard choices and two folder lists independent in the studio."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    def span(start, end, new):
        i = source.index(start)
        edit(source[i:source.index(end, i)], new)

    edit("media:true,images:true,audio:true,large:true", "media:true,images:true,videos:true,watch:false,watchVideo:false,folders:[],videoFolders:[],audio:true,large:true")
    edit("watchVideo:false, folders:[], ocr:false", "watchVideo:false, folders:[], videoFolders:[], ocr:false")
    edit("'Video · Full copy · 126 MB',c.media&&c.images", "'Video · Full copy · 126 MB',c.media&&c.videos")
    span("   setting('Include images and videos'", "   setting('Include audio'", """   setting('Include images','images',c.images,'wiz-toggle','Save images you copy, including screenshots.')+
   setting('Include videos','videos',c.videos,'wiz-toggle','Save videos you copy, including screen recordings.')+
""")
    edit("Media choices apply to future copies.", "Images, videos and audio have separate clipboard choices. Choose folders for images and videos independently in Settings → Capture.")
    edit("function mediaPreferencePanel(){", """function activeMediaSources(c){
 return [c.images?'Images':'',c.videos?'Videos':'',c.audio?'Audio':'',
  c.watch&&c.folders?.length?'Image folders':'',c.watchVideo&&c.videoFolders?.length?'Video folders':''].filter(Boolean)
}
function mediaPreferencePanel(){""")
    source = source.replace("c.media&&!!(c.images||c.audio||c.watch)", "c.media&&activeMediaSources(c).length>0")
    edit("if(!c.images&&!c.audio&&!c.watch)", "if(!activeMediaSources(c).length)")
    edit("const labels=[c.images?'Images and videos':'',c.audio?'Audio':'',c.watch?'Watched folders':''].filter(Boolean);", "const labels=activeMediaSources(c);")
    edit("included=[c.images||c.videos?'Images and videos':'',c.audio?'Audio':'',c.watch?'Watched folders':''].filter(Boolean).join(' · ')", "included=activeMediaSources(c).join(' · ')")
    edit("if(key==='imageMaster') {", """if(key==='imageMaster') {
      if(!activeMediaSources(c).length)return showScene('settings','capture');""")
    edit("sample.type==='file'&&!c.fileReferences||sample.type==='video'", "sample.type!=='file'&&c.mediaEnabled===false||sample.type==='file'&&!c.fileReferences||sample.type==='video'")
    edit("s.locked||!c.videos||c.clipboard", "s.locked||!c.videos||c.mediaEnabled===false||c.clipboard")
    span("  function clipboardMedia(permissions=false){", "    const apps=cfg().excluded.map", """  const mediaFolders={
    images:{name:'images',watch:'watch',list:'folders',choices:['Example screenshots','Desktop','Pictures','Downloads']},
    videos:{name:'videos',watch:'watchVideo',list:'videoFolders',choices:['Example recordings','Movies','Desktop','Downloads']}
  };
  function clipboardMedia(key){
    return setting(key,'Save copied '+key,key==='images'?'Includes screenshots copied to the clipboard.':'Includes screen recordings copied to the clipboard.')
  }
  function watchedMedia(key){
    const c=cfg(),source=mediaFolders[key],folders=c[source.list];
    const controls=setting(source.watch,'Watch folders for '+source.name,
      'Save new or changed '+source.name+' from the folders you choose. Existing files are skipped.');
    if(!c[source.watch])return controls;
    const rows=folders.map((name,index)=>line(icon('folder')+' '+esc(name),
      '<div class="cr-inline">'+(name==='Desktop'&&key==='images'&&!c.desktopAuthorized?btn('Grant Access…','grant-desktop',key,'cr-button cr-small'):'')+
      ib('minus-circle','remove-folder','Stop watching '+name+' for '+source.name,key+'|'+index)+'</div>')).join('');
    const available=source.choices.some(name=>!folders.includes(name));
    return controls+rows+line(folders.length?'Watched folders':'No folders selected',
      btn('+ Add folder…','folder-grant',key,'cr-button cr-small','Add folder for '+source.name,available?'':' disabled'))
  }
  function folderPrompt(p,cancel,simulate){
    const key=p.kind||'images',source=mediaFolders[key],fixed=p.desktop||p.alert||p.reconnect;
    const choices=fixed?[p.desktop?'Desktop':'Example screenshots']:source.choices.filter(name=>!cfg()[source.list].includes(name));
    const field='<label class="cr-inline">Folder <select id="cr-media-folder" class="cr-select">'+
      choices.map(name=>'<option>'+esc(name)+'</option>').join('')+'</select></label>';
    return prompt('folder','main','Choose a folder for '+source.name,
      'Grant access for new and changed '+source.name+' only. Existing files are skipped.',
      primary('Grant access','folder-ok',key)+cancel,field,simulate)
  }
  function settingsCapture() {
""")
    span("      group('Images and video',clipboardMedia()+", "        setting('ocr'", """      group('Images',clipboardMedia('images')+watchedMedia('images')+
""")
    edit("      group('Audio',setting('audio'", """      group('Videos',clipboardMedia('videos')+watchedMedia('videos'))+
      group('Audio',setting('audio'""")
    edit("        clipboardMedia(true)+", "        clipboardMedia('images')+clipboardMedia('videos')+")
    edit("cfg().folders.length?cfg().folders.length+' selected':'No folders selected'",
         """['images','videos'].map(key=>{
          const src=mediaFolders[key];return (key==='images'?'Images':'Videos')+' · '+cfg()[src.list].length+(cfg()[src.watch]?' selected':' selected, off')
        }).join(' / ')""")
    span("    if(key==='clipboardMedia'){", "    if(!(key in c)", "")
    edit("    if(key==='watch')c.watchVideo=c.watch;\n", "")
    span("    if(name==='enable-media')", "    if(name==='open-animation')", "")
    span("      case 'folder':return prompt('folder'", "      case 'add-app':", """      case 'folder':return folderPrompt(p,cancel,simulate);
""")
    span("    if(name==='grant-desktop')", "    if(name==='add-app')", """    if(name==='grant-desktop')return present('folder',{kind:'images',desktop:true},element);
    if(name==='folder-grant')return present('folder',{kind:value||'images',reconnect:!value},element);
    if(name==='folder-ok'&&p?.type==='folder'&&!s.locked){
      const key=p.kind||'images',src=mediaFolders[key],folder=get('media-folder')?.value;
      if(!src||!src.choices.includes(folder))return;
      if(!c[src.list].includes(folder))c[src.list].push(folder);
      c[src.watch]=true;
      if(key==='images'&&folder==='Desktop')c.desktopAuthorized=true;
      if(p.alert==='folder-access')return settleAlert(p.alert,'Access restored');
      s.popup=null;if(key==='images'&&s.notice==='folder')s.notice='';
      if(s.scene==='settings')render();else showScene('settings','capture');
      toast('Watching '+folder+' for '+src.name+' in this example.');return
    }
    if(name==='remove-folder'){
      const [key,idx]=value.split('|'),src=mediaFolders[key],i=Number(idx);
      if(!src||!Number.isInteger(i)||i<0||i>=c[src.list].length)return;
      c[src.list].splice(i,1);render();return
    }
    if(name==='stop-watch'){c.watch=false;s.notice='';render();return;}
""")
    edit("c.watch=c.watchVideo=false;return settleAlert", "c.watch=false;return settleAlert")
    edit("s.settings.watch=s.settings.watchVideo=true;s.settings.folders", "s.settings.watch=true;s.settings.folders")
    edit("if(id==='folder'){c.watch=c.watchVideo=true;", "if(id==='folder'){c.watch=true;")
    edit("c.folders=['Desktop'];s.jumpGroup='Images and video';", "c.folders=['Desktop'];c.videoFolders=c.watchVideo?['Example recordings']:[];s.jumpGroup='Images';")
    edit("Watch a folder for images and video\",\"One shared folder list is independent of the clipboard and audio switches.",
         "Watch separate image and video folders\",\"Choose different folders for images and videos. Either list can stay off.")
    span('    ["capture","media","Save copied images', '    ["capture","ocr"', """    ["capture","media","Save copied images","Images","capture clipboard screenshots photos"],
    ["capture","folders","Watch folders for images","Images","auto capture watch watched directories screenshots monitor"],
    ["capture","video","Save copied videos","Videos","capture clipboard movies screen recordings"],
    ["capture","video-folders","Watch folders for videos","Videos","auto capture watch watched directories movies recordings monitor"],
""")
    edit('"Search text in new images","Images and video"', '"Search text in new images","Images"')
    edit("['Shared folders','capture-folders']", "['Image and video folders','capture-folders']")
    edit("['Images and video','Audio']", "['Images','Videos','Audio']")
    edit("'Capture media','Images and video'", "'Capture media','Images'")
    edit("c.images=c.videos=p.images;c.audio=p.audio;", """c.images=p.images;c.videos=p.videos;c.audio=p.audio;c.mediaEnabled=p.media;
 c.watch=p.watch;c.watchVideo=p.watchVideo;c.folders=p.folders.slice();c.videoFolders=p.videoFolders.slice();c.ocr=p.ocr??false;""")
    edit("p.images=c.images&&c.videos;p.audio=c.audio;", """p.images=c.images;p.videos=c.videos;p.audio=c.audio;
 p.watchVideo=c.watchVideo;p.folders=c.folders.slice();p.videoFolders=c.videoFolders.slice();""")
    edit("images:!!p.images,audio:!!p.audio,watch:!!p.watch", """images:!!p.images,videos:!!p.videos,audio:!!p.audio,watch:!!p.watch,watchVideo:!!p.watchVideo,
  folders:[...(p.folders||[])],videoFolders:[...(p.videoFolders||[])]""")
    # The outer master is outside the embedded settings view. Keep it current
    # without remounting the folder dialog or losing focus on a nested switch.
    edit("p.watch=!!c.watch;p.ocr=!!c.ocr;p.access=!!c.access", """p.watch=!!c.watch;p.ocr=!!c.ocr;p.access=!!c.access;
 const master=$('#stage .settings-body [data-do=capture-media]');
 if(master)master.setAttribute('aria-checked',String(p.media&&activeMediaSources(p).length>0))""")
    return source
