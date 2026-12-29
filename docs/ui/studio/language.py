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

    # General opens with Setup & files, so the popup is the first thing on the first page of Settings.
    edit("function settingsContent(key){", f"""const appLanguages=['{SAME}',{','.join(f"'{name}'" for name in NAMES)}];
const spokenLanguage=choice=>choice==='{SAME}'?'English':choice;
function languageRows(c){{
 const next=spokenLanguage(c.language);
 return row('Language',select('Language','language',appLanguages,c.language))+(next===spokenLanguage(c.running)?'':
  row('Restart CopyFrost to use '+next,btn('Restart Now','restart-language')))
}}
function settingsContent(key){{""")
    edit(""" ${group('Get started',
 row('Set up CopyFrost',""", """ ${group('Get started',languageRows(c)+
 row('Set up CopyFrost',""")
    edit("  case 'show-news':prefs().showNews=input.checked;break;",
         "  case 'show-news':prefs().showNews=input.checked;break;\n  case 'language':prefs().language=val;render(true);break;")
    edit("  case 'replay':replaySetup();break;", """  case 'replay':replaySetup();break;
  case 'restart-language':prefs().running=prefs().language;render(true);
   notice('CopyFrost restarted and opened this page again. The prototype stays in English.');break;""")
    edit("  ['settings','guide','Set Up CopyFrost','Get started',", f"""  ['settings','language','Language','Get started','translation locale restart english german french spanish italian dutch portuguese russian korean japanese chinese {' '.join(NAMES)}'],
  ['settings','guide','Set Up CopyFrost','Get started',""")

    edit("      ['reset-all','gear','secret','Reset all settings',",
         "      ['language','gear','main','Language · Restart','Deutsch is chosen. CopyFrost uses it after a restart.'],\n"
         "      ['reset-all','gear','secret','Reset all settings',")
    edit("      case 'reset-all':s.scene='settings';", "      case 'language':s.scene='settings';s.tab='general';break;\n"
         "      case 'reset-all':s.scene='settings';")
    edit(" if(id==='animation-hints')return cfScene(", """ if(id==='language'){
  prefs().language='Deutsch';prefs().running='Same as macOS';
  showPart('settings','setup');setHash('feature-language');return
 }
 if(id==='animation-hints')return cfScene(""")
    edit("  settings:[['Icon animations','animation-hints'],", "  settings:[['Language','language'],['Icon animations','animation-hints'],")

    # Setup opens in the language of the Mac, like the app. Its old popup and the translations behind it had seven
    # of the eleven languages, and the app never had that popup.
    def cut(start, end, new):
        nonlocal source
        if source.count(start) != 1:
            raise ValueError(f"Check changed gallery hook: {start}")
        first = source.index(start)
        source = source[:first] + new + source[source.index(end, first):]

    cut("// Only the setup preview is localized.", "function setupText(source){", "")
    cut("function setupText(source){", "\n// Search without interpreting metacharacters",
        "const setupText=source=>source;\nfunction localizeSetup(){}\n")
    cut(" if(key==='setup-language'&&S.page==='setup'", " if(key.startsWith('layout-'))", "")
    edit("'wizard','close-setup',`${setupLanguagePicker()}", "'wizard','close-setup',`")
    edit("t.lang=S.page==='setup'?setupLanguage:'en';", "t.lang='en';")
    edit("dialog.lang=wizard?setupLanguage:'en';", "dialog.lang='en';")
    edit(" const suffix=/^paper\\/setup-[0-6]$/.test(pair)&&setupLanguage!=='en'?'/1/1/pair/'+setupLanguage:'';\n", "")
    edit("'/'+pair+suffix+", "'/'+pair+")
    return source
