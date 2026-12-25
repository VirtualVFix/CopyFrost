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
    return replace(source, "could not be verified for this example build.", "could not be verified for this build.")
