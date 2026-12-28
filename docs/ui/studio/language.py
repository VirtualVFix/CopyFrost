# SPDX-License-Identifier: GPL-3.0-or-later
"""Choose the language of the app in General. The prototype itself stays in English."""

# Every language by its own name, so that a person who can't read the current one still finds theirs.
SAME = "Same as macOS"
NAMES = ["Deutsch", "English", "Español", "Français", "Italiano", "Nederlands", "Português (Brasil)", "Русский",
         "한국어", "日本語", "简体中文", "繁體中文"]


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # `language` is the choice, `running` the one CopyFrost was started with. The sample Mac is in English.
    edit("login:true,showNews:true,", f"login:true,language:'{SAME}',running:'{SAME}',showNews:true,")
    edit("    login:true, auto:false, ", f"    login:true, language:'{SAME}', running:'{SAME}', auto:false, ")
    edit("c.login=p.login;", "c.login=p.login;c.language=p.language;c.running=p.running;")
    edit("p.login=c.login;p.animateMenu", "p.login=c.login;p.language=c.language;p.running=c.running;p.animateMenu")
    # Like the login item, the language belongs to macOS. A reset keeps it.
    for name in ("reset[key]=old[key]", "preserved[key]=oldLive[key]"):
        edit("for(const key of ['access','clipboard','detection','nextCustom','login'])" + name,
             "for(const key of ['access','clipboard','detection','nextCustom','login','language','running'])" + name)

    edit("  function settingsGeneral(){", f"""  const appLanguages=['{SAME}',{','.join(f"'{name}'" for name in NAMES)}];
  const spokenLanguage=choice=>choice==='{SAME}'?'English':choice;
  function languageRows(){{
    const next=spokenLanguage(cfg().language);
    return picker('language','Language',appLanguages)+(next===spokenLanguage(cfg().running)?'':
      line('Restart CopyFrost to use '+next,btn('Restart Now','restart-language','','cr-button cr-small')));
  }}
  function settingsGeneral(){{""")
    edit("setting('login','Launch CopyFrost at login')+setting('pulse',",
         "setting('login','Launch CopyFrost at login')+languageRows()+setting('pulse',")
    edit("    if(name==='relaunch'){showScene('menu');return;}", """    if(name==='relaunch'){showScene('menu');return;}
    if(name==='restart-language'){
      cfg().running=cfg().language;render();
      toast('CopyFrost restarted and opened this page again. The prototype stays in English.');return;
    }""")
    edit("""  const settingTerms=[["general","login","Launch CopyFrost at login","General","startup start automatically"],""",
         f"""  const settingTerms=[["general","login","Launch CopyFrost at login","General","startup start automatically"],
    ["general","language","Language","General","translation locale restart english german french spanish italian dutch portuguese russian korean japanese chinese {' '.join(NAMES)}"],""")

    edit("      ['reset-all','gear','secret','Reset all settings',",
         "      ['language','gear','main','Language · Restart','Deutsch is chosen. CopyFrost uses it after a restart.'],\n"
         "      ['reset-all','gear','secret','Reset all settings',")
    edit("      case 'reset-all':s.scene='settings';", "      case 'language':s.scene='settings';s.tab='general';c.language='Deutsch';break;\n"
         "      case 'reset-all':s.scene='settings';")
    edit(" if(id==='animation-hints')return cfScene(", """ if(id==='language'){
  prefs().language='Deutsch';prefs().running='Same as macOS';
  showPart('settings','startup');setHash('feature-language');return
 }
 if(id==='animation-hints')return cfScene(""")
    edit("  settings:[['Icon animations','animation-hints'],", "  settings:[['Language','language'],['Icon animations','animation-hints'],")
    return source
