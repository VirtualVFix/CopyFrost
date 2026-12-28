# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a file:// compatible snapshot. Keep the two source galleries untouched."""
import sys
sys.dont_write_bytecode = True
import argparse
import identity
import monitoring
import media
import history
import alerts
import cleanup
import continuity
import creation
import custom
import editors
import strip
import logs
import search
import settings
import support
import tour
import transforms
import login
import language
import paste
import telemetry
import peek
import pending
import examples
import surfaces
import menu
import panel
import json
from pathlib import Path
import re

here = Path(__file__).resolve().parent
ui = here.parent
read = lambda file: (ui / file).read_text(encoding="utf-8")


def replace(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Check changed gallery hook: {old[:80]}")
    return text.replace(old, new)


def protected_examples(source):
    # Fixed examples only. Never derive a mask from a record or show it while recording.
    old = next(line for line in source.splitlines() if line.startswith("  const secretExamples="))
    source = replace(source, old, "")
    # The zero-width spaces let a narrow card break beside the visible ends, never inside them.
    source = replace(source, "const freshPrefs=()=>({", """const secretExamples={
 'Hide all':'••••••••••••••••','Show tail':'•••••••••••••\\u200b456',
 'Show head':'1234\\u200b••••••••••••','Show both ends':'1234\\u200b••••••••\\u200b3456'
};
const freshPrefs=()=>({
 secrets:'Show tail',""")
    source = replace(source, "secrets:'Hide all'", "secrets:'Show tail'")
    source = replace(source, "c.ttl.secret=p.secretTTL;c.updates=p.showNews;", "c.secrets=p.secrets;c.ttl.secret=p.secretTTL;c.updates=p.showNews;")
    source = replace(source, "p.limit=c.max;p.secretTTL=c.ttl.secret;", "p.secrets=c.secrets;p.limit=c.max;p.secretTTL=c.ttl.secret;")
    source = replace(source, "if(isHidden(r))return '••••••••••••';",
                     "if(isHidden(r))return S.masked||S.locked?'••••••••••••':secretExamples[prefs().secrets];")
    return source


def comparison_layout(source):
    # The settings and recipe controls live in the nested Swift reference stylesheet.
    for selector in ('.original-builder .sample-pair', '#swift-review .cr-compare-text ', '#swift-review .cr-script-test '):
        source = replace(source, selector+'{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));',
                         selector+'{display:grid;grid-template-columns:minmax(0,1fr);')
    source = replace(source, '.cr-compare-text>div+div {border-left:', '.cr-compare-text>div+div {border-top:')
    source = replace(source, '.guide-diff{display:grid;grid-template-columns:minmax(0,1fr) auto minmax(0,1fr);',
                     '.guide-diff{display:grid;grid-template-columns:minmax(0,1fr);')
    source = replace(source, "${sample('Original',pair[0])}${icon('chevron-r')}${sample('Result',pair[1])}",
                     "${sample('Original',pair[0])}${sample('Result',pair[1])}")
    return source.replace("Test results and errors appear beside your draft.", "Test results and errors appear below your draft.")


def runtime():
    source = read("activities.html")
    prefix, data = source.split('<script id="assets" type="application/json">')
    raw, suffix = data.split('</script>', 1)
    # The 90 MB thumbnail atlas and native captures stay in their reference pages.
    assets = {"sample-photo": json.loads(raw)["sample-photo"]}
    source = prefix + '<script id="assets" type="application/json">' + json.dumps(assets) + '</script>' + suffix
    source = replace(source, 'img-src data: blob:', "img-src 'self' file: data: blob:")
    source = replace(source, '</head>', '<style>\n' + read('studio/desktop.css') + read('studio/strip.css') + read('studio/peek.css') + read('studio/help.css') + read('studio/menu.css') + read('studio/panel.css') + '</style></head>')
    source = replace(source, 'function drawAtlas(){', 'function drawAtlas(){return;')
    source = replace(source, 'function sourceFor(id){', """function sourceFor(id){
 if(id.endsWith('-app-icon')||id.endsWith('-paper-fox')) return A[id];""")
    source = replace(source, "if(location.hash!=='#'+id)try{history.replaceState(null,'','#'+id)}catch{}", "studioRoute=id;")
    source = replace(source, 'let debugReview=false;', 'let debugReview=false;\nconst flagDefinitions='+read('studio/build-flags.json')+';')
    source = protected_examples(source)
    source = comparison_layout(source)
    source = cleanup.apply(source)
    source = custom.apply(source)
    source = strip.apply(source)
    source = peek.apply(source, replace)
    source = history.apply(source, replace)
    source = monitoring.apply(source, replace)
    source = media.apply(source, replace)
    source = identity.apply(source, replace)
    source = support.apply(source, replace)
    source = telemetry.apply(source, replace, read('studio/telemetry.css'))
    source = creation.apply(source, replace)
    source = logs.apply(source, replace)
    source = continuity.apply(source, replace)
    source = pending.apply(source, replace)
    source = examples.apply(source, replace)
    source = alerts.apply(source, replace)
    source = search.apply(source, replace)
    source = tour.apply(source, replace)
    source = transforms.apply(source, replace)
    source = settings.apply(source, replace)
    source = editors.apply(source, replace)
    source = surfaces.apply(source, replace)
    source = menu.apply(source, replace)
    source = panel.apply(source, replace)
    source = login.apply(source, replace)
    source = paste.apply(source, replace)
    source = language.apply(source, replace)
    source = replace(source, "navigate(location.hash.slice(1)||'setup');\n})();", read('studio/help.js') + read('studio/limit-review.js') + read('studio/pin-order.js') + read('studio/large-cleanup.js') + read('studio/adapter.js') + '\n})();')
    return source


def frost():
    source = read('copyfrost.html').replace("script-src 'self' file:", "script-src 'unsafe-inline'")
    source = source.replace('<script defer src="brand-preview.js"></script>', '')
    source = source.replace('<link rel="stylesheet" href="brand-preview.css">','<style>'+read('brand-preview.css') + 'header.top,.desktop,.scene-tools,.backgrounds{display:none!important} #icons,#animations{margin:24px auto} [hidden]{display:none!important}'+'</style>')
    source = replace(source, 'aria-label="Menu bar symbol"', 'aria-label="Menu bar icon set"')
    source = replace(source, '<link rel="stylesheet" href="fox-capture.css">', '<style>'+read('fox-capture.css')+'</style>')
    js = read('brand-preview.js').replace("location.hash", "studioHash")
    js = "let studioHash = '#history';\n" + js + """
window.studio = {
 route:()=> 'frost-'+studioHash.slice(1),
 show(id,theme,art,wall,symbolId){
   studioHash='#'+id.slice(6);
   selectedIcon=artwork.find(([key])=>key===art)||artwork[0];
   background=Array.from(backgrounds).find(b=>b.dataset.background===wall)||backgrounds[0];
   setTone(theme);setSymbol(symbolId||'fox',false);
   $('#icons').hidden=id!=='frost-icons';$('#animations').hidden=id!=='frost-animations';
   showScene()
 }
};
document.addEventListener('click',event=>{
 const a=event.target.closest('a');
 if(!a||a.download)return;
 event.preventDefault();
 if(a.getAttribute('href').startsWith('#'))parent.location.hash=a.hash;
 else if(a.getAttribute('href').startsWith('activities.html'))parent.location.hash=a.hash;
 else window.open(a.href,'_blank','noopener')
});
"""
    return replace(source, '</body>', '<script>'+js+'</script></body>')


def decisions():
    rows = []
    for path in ('../engineering/design-acceptance.md','../engineering/paper-nest-plan.md','design-refresh.md'):
        for line in read(path).splitlines():
            if not re.match(r'^\| (?:\d+ |CN\d+ |\[)',line):
                continue
            fields = [f.strip() for f in line.split('|')[1:-1]]
            if len(fields) == 5 and fields[0].isdigit():
                key, title, _, _, rule = fields
            elif fields[0].startswith('CN'):
                key, title, rule = fields[:3]
            elif len(fields)==2:
                key, title, rule = 'Review', *fields
            else:
                continue
            clean = lambda s: re.sub(r'\[([^]]+)\]\([^)]+\)',r'\1',s).replace('**','').replace(chr(96),'')
            routes = re.findall(r'(?:swift-review/|html#)([\w-]+)', title)
            rows.append([key,clean(title),clean(rule),path,routes])
    assert len([r for r in rows if r[0].isdigit()]) == 76
    return rows


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare without writing")
    options = parser.parse_args()
    specs = []
    for path in sorted((ui.parent/'specs').glob('*.json')):
        specs.extend(json.loads(path.read_text(encoding="utf-8")))
    updates = re.findall(r'^\| \[(.*?)\]\(../studio\.html#([\w-]+)\) \| (.*?) \|$', read('studio/updates.md'), re.M)
    pack = dict(buildFlags=json.loads(read("studio/build-flags.json")), app=runtime(), frost=frost(), updates=updates, decisions=decisions(), specs=specs)
    output = '// Generated by studio/build.py · GPL-3.0-or-later\nwindow.snapshot = '+json.dumps(pack,ensure_ascii=False)+';\n'
    dest = here/'snapshot.js'
    if options.check:
        if not dest.exists() or dest.read_text(encoding="utf-8") != output:
            raise SystemExit("Studio snapshot is stale. Review inputs and run python3 docs/ui/studio/build.py")
    else:
        dest.write_text(output,encoding='utf-8')
