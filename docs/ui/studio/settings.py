# SPDX-License-Identifier: GPL-3.0-or-later
"""Give the settings groups of the gallery the lines, switches and spacing of the rest of the window."""


def apply(source, replace):
    hook = "#swift-review .cr-box>div+div,#swift-review .cr-box>label+label {border-top:1px solid var(--line)}"
    source = replace(source, hook, hook + """
#swift-review .cr-settings-page .cr-box>*+*{position:relative;border-top:1px solid transparent}
#swift-review .cr-settings-page .cr-box>*+*::before{content:"";position:absolute;top:-1px;left:12px;right:12px;border-top:1px solid var(--line)}
#swift-review .cr-settings-page .cr-toggle{width:38px;height:22px}
#swift-review .cr-settings-page .cr-toggle::after{width:20px;height:20px;left:1px;top:1px}
#swift-review .cr-settings-page .cr-toggle[aria-checked=true]::after{transform:translateX(16px)}
#swift-review[data-embed="prefs"] .cr-settings-page>:not([hidden])~[hidden]+:not([hidden]){margin-top:13px}""")
    # The icon set is no section, so the gap below the settings above it did not reach it.
    source = replace(source, ".settings-body>.surface-host+section{margin-top:16px}",
                     ".settings-body>.surface-host+:is(section,.cf-general-symbol){margin-top:16px}")
    # The icon set of the Review page has a wrapper that keeps its name in every language. The lines go around it too.
    source = replace(source, ".form-row+.form-row{border-top:1px solid var(--edge)}",
                     ".form-row+.form-row,.review-grid [translate=no]>.form-row,.review-grid [translate=no]+.form-row{border-top:1px solid var(--edge)}")
    # Keys use the symbols and the order of the app: Control, Option, Shift, Command. Run test has one shortcut.
    source = replace(source, "kbd('Ctrl+Z')", "kbd('⌃Z')")
    source = replace(source, "'Undo (⌘Z or Ctrl+Z)':'Redo (⇧⌘Z or Ctrl+Shift+Z)'", "'Undo (⌘Z or ⌃Z)':'Redo (⇧⌘Z or ⌃⇧Z)'")
    source = replace(source, "'Run test (⌘↩ or Ctrl+Enter)'", "'Run test (⌘↩)'")
    # A 21 point popup has no room for the padding of the taller ones.
    source = replace(source, "{width:125px;height:21px;min-height:21px;flex:0 0 125px}",
                     "{width:125px;height:21px;min-height:21px;flex:0 0 125px;padding-block:0}")
    source = replace(source, "line('Clipboard '+chip(cfg().clipboard,cfg().clipboard==='Allowed'?'cr-green':'cr-warning'),btn('Review…','permission','clipboard'),",
                     "line('Clipboard '+chip(cfg().clipboard,cfg().clipboard==='Allowed'?'cr-green':'cr-warning'),btn('Review…','permission','clipboard','cr-button cr-small'),")
    # The sidebar marks General with the gear of the menu. The sun drawing read as an appearance switch.
    source = replace(source, "['settings','General','sun','#1286ef',", "['settings','General','gear','#1286ef',")
    source = replace(source, "'These permission states are simulated. The installed app links to System Settings.'",
                     "'Review opens System Settings. Only macOS can grant these permissions.'")
    source = replace(source, "'Paste on click follows your delivery choice. Arrow keys select without pasting. Masked items allow safe actions only.'",
                     "`${deliveryLabel(c)} on click hides the ${deliveryLabel(c)} button. Arrow keys select without ${automaticDelivery(c)?'pasting':'copying'}. Masked items allow safe actions only. Control-click a row for other actions.`")
    # A recorder and the other windows are not in our hands, and a whole row can be dragged.
    source = replace(source, "Check its preview. A camera sees everything you reveal.'",
                     "Check its preview. A camera sees everything you reveal. Other apps control their own windows.'")
    source = replace(source, "'Drag the item itself or press Option and an arrow key.'",
                     "'Press Option and an arrow key, or drag the whole row.'")
    source = replace(source, "return line(esc(label),btn(kbd(esc(value))+icon('sliders'),'key-binding',id,'cr-bind','Change '+label+' shortcut'));",
                     "return line(esc(label),btn(kbd(esc(value))+icon('sliders'),'key-binding',id,'cr-bind','Change '+label+' shortcut'),"
                     "id!=='peek'?'':prefs().layout==='side'?'Side preview shows the selected item. Switch to List only or Quick strip to peek.':"
                     "'Use this shortcut in List only, Space peek or Quick strip.');")
    # A global shortcut would take its keys away from History, also the ones that nobody can change there.
    source = replace(source, "    if(!numbered(id)&&!shortcutKeys.includes(base))return 'Choose a supported key from the list.';",
                     "    const combinations=(key,value)=>numbered(key)?Array.from({length:9},(_,i)=>value+(i+1)):[value];\n"
                     "    const global=key=>['shortcut','panic'].includes(key);\n"
                     "    if(global(id)&&(['⌥←','⌥→','⌥↑','⌥↓','⌃Z','⌃⇧Z'].includes(value)||keyDefinitions.some(([key])=>!global(key)&&combinations(key,binding(key)).includes(value))))return 'A History shortcut already uses these keys.';\n"
                     "    if(!numbered(id)&&!shortcutKeys.includes(base))return 'Choose a supported key from the list.';")
    source = replace(source, "return 'This shortcut is reserved for the system or editing.';\n"
                     "    const combinations=(key,value)=>numbered(key)?Array.from({length:9},(_,i)=>value+(i+1)):[value];",
                     "return 'This shortcut is reserved for the system or editing.';")
    source = replace(source, "      ['bind-key','keyboard','main','Change shortcut','Record a combination or use the on-screen keys. Conflicts are flagged.'],",
                     "      ['bind-key','keyboard','main','Change shortcut','Record a combination or use the on-screen keys. Conflicts are flagged.'],\n"
                     "      ['bind-global','keyboard','main','Global shortcut · Keys in use','Lock now can’t take the keys of a History shortcut. Cancel keeps the old shortcut.'],")
    source = replace(source, "      case 'bind-key':s.scene='settings';",
                     "      case 'bind-global':s.scene='settings';s.tab='keyboard';s.popup={type:'binding',key:'panic',draft:'⌘1'};break;\n"
                     "      case 'bind-key':s.scene='settings';")
    source = replace(source, "['Numbered paste','bind-key'],", "['Numbered paste','bind-key'],['Keys in use','bind-global'],")
    return replace(source, "The entitlement could not be verified for this example build.",
                   "The App Sandbox entitlement could not be verified for this build.")
