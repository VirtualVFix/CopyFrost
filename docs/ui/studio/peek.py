# SPDX-License-Identifier: GPL-3.0-or-later
"""Use the active Peek as the editing surface in list and strip layouts."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("function inlinePeek(r){", """function inlinePeek(r){
 if(!S.example&&S.editing===r.id&&!isHidden(r)&&!S.masked&&!r.protected){
  return `<div class="peek peek-edit" data-peek="${r.id}">${editArea(r,true)}</div>`
 }""")
    edit("function editArea(r){", """function openPeekEditorExample(strip){
 const id=strip?'prompt':'reply';
 setLayout(prefs(),strip?'strip':'list');
 resetSelection(id);S.peek=id;go('history',true);
 startEditor(id)
}
function editArea(r,inline=false){""")
    edit('return `<section class="preview editor-open"><header class="preview-head">',
         '''return `<section class="${inline?'':'preview '}editor-open" aria-label="Edit stored text"><header class="preview-head">''')
    edit("S.editing=r.id;S.editMode='raw';S.editCopy=r.text;S.edits=[];S.redos=[];S.chip='all';S.query='';S.peek=null;S.mode='side';",
         """S.editing=r.id;S.editMode='raw';S.editCopy=r.text;S.edits=[];S.redos=[];
 if(S.page==='history'&&S.mode!=='side'){
  // Keep the search, category, scroll state and window frame that own this row.
  S.peek=r.id
 }else{
  S.chip='all';S.query='';S.peek=null;S.mode='side'
 }""")
    edit("attrs('title',wildcardHelp)+disabled(S.masked)", "attrs('title',wildcardHelp)+disabled(S.masked||!!S.editing)")
    edit("const use=selected&&!isHidden(selected)", "const use=selected&&!S.editing&&!isHidden(selected)")
    edit("if(save&&(!S.editCopy?.trim()||!S.editing||S.locked||S.masked))return;",
         """if(save&&(!S.editCopy?.trim()||!S.editing||S.locked||S.masked||!ordered().some(r=>r.id===S.editing&&!r.protected&&!unavailable(r))))return;""")
    edit("An edit temporarily opens a side pane. Save your changes or cancel to return to the previous layout, selection and scroll position.",
         "Edit directly in the expanded Peek. Save or cancel to return to the same item and layout.")
    # Embedded reference examples also use their existing inline text editor inside Peek.
    edit("    if(state.scene!=='history'){\n      showScene('history');if(panelLocked())return;",
         "    if(state.scene!=='history'&&state.scene!=='strip'){\n      showScene('history');if(panelLocked())return;")
    edit("state.editor.origin=origin;state.peek=!cfg().pane;state.zoom=innerWidth<760;",
         "state.editor.origin=origin;state.peek=state.scene==='strip'||!cfg().pane;state.zoom=!state.peek&&innerWidth<760;")
    edit("#swift-review .cr-strip{position:relative}", """#swift-review .cr-strip{position:relative}
#swift-review .cr-peek .cr-inline-edit {min-height:180px;max-height:282px}
#swift-review .cr-peek .cr-inline-edit .cr-edit-bar {flex-wrap:wrap}
#swift-review .cr-peek .cr-inline-edit textarea {min-height:110px}
""")
    return source
