# SPDX-License-Identifier: GPL-3.0-or-later
"""Gate new custom filters and transforms in the main and embedded galleries."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # Keep pinning, preset selection and existing saved items independent of authoring.
    edit("const categoryName=type=>", """const creationBadge=()=>debugReview?'<span class="debug-flag" title="Debug preview">Debug</span>':'';
const codeAuthoring=()=>debugReview&&studioEnabled('code');
function createButton(type,cls='btn primary'){
 if(!studioEnabled(type))return '';
 const name=type==='filters'?'filter':'transform';
 return btn(icon('plus')+' New '+name+'…'+creationBadge(),'new-custom',type,cls)
}
const categoryName=type=>""")
    edit("#stage>.strip{container-type:inline-size}", """#stage .btn.primary[data-do=new-custom] .debug-flag{color:white;background:#0002;box-shadow:none}
#stage>.strip{container-type:inline-size}""")
    edit("btn(icon('plus')+' New '+label.toLowerCase()+'…','new-custom',type,'btn primary')", "createButton(type)")
    edit("btn('New '+label.toLowerCase()+'…','new-custom',type,'btn')", "createButton(type,'btn')")
    # Recipes has the button in its own list.
    edit("primary('New transform…','new-custom','transforms')", "part==='recipes'?'':createButton('transforms')")
    edit("'<hr>'+send('sliders','New Filter…','new-custom','filters')+send('wand','New Transform…','new-custom','transforms')+",
         """(studioEnabled('filters')||studioEnabled('transforms')?'<hr>':'')+
 (studioEnabled('filters')?send('sliders','New Filter…','new-custom','filters'):'')+
 (studioEnabled('transforms')?send('wand','New Transform…','new-custom','transforms'):'')+""")
    edit("${esc(label)}</span>`+grow+(chosen?icon('check')", "${esc(label)}</span>`+grow+(action==='new-custom'?creationBadge():'')+(chosen?icon('check')")
    edit("['filters','new','New filter','Filters','rules code test'],", """...libraries.filter(type=>studioEnabled(type)).map(type=>[type,'new','New '+categoryName(type).toLowerCase()+(debugReview?' · Debug':''),type==='filters'?'Filters':'Transforms',
    (type==='filters'?'rules test':'recipe steps test')+(codeAuthoring()?' code':'')]),""")
    edit("if(id==='transforms')S.recipeOptions=key!=='pins';", """if(key==='new'&&libraries.includes(id)&&studioEnabled(id)){go(id);openEditor(id);return}
 if(id==='transforms')S.recipeOptions=key!=='pins';""")
    edit('"My transforms","My transforms","new recipe steps code edit test"', '"My transforms","My transforms","recipe steps edit test"')
    edit("'Build a filter…'", "studioEnabled('filters')?'Build a filter…':'Manage filters…'")
    edit("function openEditor(type,id,mode='rules'){\n if(!debugReview&&", """function openEditor(type,id,mode='rules'){
 if(!libraries.includes(type)||(id?!item(type,id)?.custom:!studioEnabled(type)))return;
 if(!codeAuthoring()&&""")
    edit("function saveEditor(){", """function saveEditor(){
 if(!S.editor||(!S.editor.id&&!studioEnabled(S.editor.type))||(S.editor.mode==='code'&&!codeAuthoring()))return;""")
    edit("${c?debugBadge():''}${mode}", "${!e.id?creationBadge():c?debugBadge():''}${mode}")
    edit("const mode=debugReview?switcher('Editor mode'", "const mode=codeAuthoring()?switcher('Editor mode'")
    edit("if(e.mode==='code')return debugReview?", "if(e.mode==='code')return codeAuthoring()?")
    edit("if(v==='code'&&!debugReview)break", "if(v==='code'&&!codeAuthoring())break")
    source=source.replace("it.mode!=='code'||debugReview", "it.mode!=='code'||codeAuthoring()")

    # The reference components are rendered in a separate shadow tree.
    edit("rows+line(debugReview?'Steps or code':'Steps',btn('+ New transform…','new-custom','','cr-button cr-small')),",
         """rows+(studioEnabled('transforms')?line(codeAuthoring()?'Steps or code':'Steps',btn('+ New transform…'+creationBadge(),'new-custom','','cr-button cr-small')):
        rows?'':line('No custom transforms','')),""")
    edit("'Choose a method, enter sample text and run a test before saving. The editor shows limits, results and any errors in place.'",
         "studioEnabled('transforms')?'Enter sample text and run a test before saving. The editor shows limits, results and errors in place.':''")
    edit("line('Save a custom format',btn('+ New color transform…','new-color','','cr-button cr-small')),",
         "(studioEnabled('transforms')?line('Save a custom format',btn('+ New color transform…'+creationBadge(),'new-color','','cr-button cr-small')):''),")
    edit("mi('plus','New transform…','new-custom')", "studioEnabled('transforms')?mi('plus','New transform…','new-custom','',creationBadge()):''")
    edit("${p.program?debugBadge():''}", "${!p.edit?creationBadge():p.program?debugBadge():''}")
    edit("if(name==='new-color')return present('custom-editor',colorDraft(c.colorFormat));",
         "if(name==='new-color')return studioEnabled('transforms')&&present('custom-editor',colorDraft(c.colorFormat));")
    edit("if(name==='new-custom')return present('custom-editor',transformDraft());",
         "if(name==='new-custom')return studioEnabled('transforms')&&present('custom-editor',transformDraft());")
    edit("if(name==='edit-custom')return present('custom-editor',transformDraft(c.custom.find(t=>t.id===value)));",
         """if(name==='edit-custom'){
      const existing=c.custom.find(t=>t.id===value);
      if(existing&&(codeAuthoring()||!existing.program))present('custom-editor',transformDraft(existing));
      return
    }""")
    edit("function saveTransform(p){\n    if(p?.type!=='custom-editor')return;",
         "function saveTransform(p){\n    if(p?.type!=='custom-editor'||(!p.edit&&!studioEnabled('transforms'))||(p.program&&!codeAuthoring()))return;")
    edit("debugReview?btn('Code','editor-mode'", "codeAuthoring()?btn('Code','editor-mode'")
    edit("value==='steps'||debugReview&&value==='code'", "value==='steps'||codeAuthoring()&&value==='code'")
    edit("(!p.program||debugReview)&&!viewingOutput()", "(!p.program||codeAuthoring())&&!viewingOutput()")
    edit("Choose Code for loops, variables and regular expressions.", "${codeAuthoring()?'Choose Code for loops, variables and regular expressions.':''}")
    return source
