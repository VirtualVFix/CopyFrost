# SPDX-License-Identifier: GPL-3.0-or-later
"""Ask for launch at login on the Review page of a first setup."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # Setup and Settings share one value. It stands for the login item in macOS.
    edit("delivery:'paste',showNews:true,", "delivery:'paste',login:true,showNews:true,")
    edit("c.updates=p.showNews;", "c.updates=p.showNews;c.login=p.login;")
    edit("p.showNews=c.updates;", "p.showNews=c.updates;p.login=c.login;")
    edit("""  ${f==='Custom'||t==='Custom'?`<p class="note custom-review">""",
         """  ${w.initial?`<div class="login-choice">${group('General',setting('Launch CopyFrost at login','login',c.login,'wiz-toggle'))}</div>`:''}
  ${f==='Custom'||t==='Custom'?`<p class="note custom-review">""")
    # Until setup ends, setup and Settings show one choice. Only Finish adds the login item.
    edit(" S.setup='pending';S.reminder=true;", " S.setup='pending';S.reminder=true;prefs().login=S.savedDraft.config.login;")
    edit("S.setup='skipped';startSaving();", "S.setup='skipped';prefs().login=false;startSaving();")
    edit("  for(const key of Object.keys(current))if(changed(key))w.config[key]=clone(current[key]);",
         """  for(const key of Object.keys(current))if(changed(key))w.config[key]=clone(current[key]);
  w.config.login=current.login;""")
    return source
