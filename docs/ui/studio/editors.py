# SPDX-License-Identifier: GPL-3.0-or-later
"""The filter and transform editors: one text layer for code, real limits, and the rules for saving."""

LIMITS = """function editorLimits(e){
 const f=e.type==='filters',c=e.mode==='code';
 if(f)return c?['16 comparisons, 4 KiB and 100 lines of code and 64 KiB of sample text. Code tests the sample text only and is never saved. Switch to Rules to save a filter.']:
  ['16 conditions, 4 KiB for each value and 64 KiB of sample text. Protected and personal records stay out of custom filters.'];
 return c?['4 KiB and 100 lines of code, 64 KiB of text, 1,000 loop iterations and 150 ms per test. Code gets one text input. It cannot access files, networks or other records.',
   'If the transform service is unavailable, nothing runs. Keep the draft and try again. A failed test can’t change a record.']:
  ['16 steps, 4 KiB of recipe, 64 KiB of text and 150 ms per test. A step gets text only. It cannot access files, networks or other records.',
   'A failed step stops the test. A failed test can’t change a record.']
}
"""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # The shared text area rule for the samples also filled the clear text over the colored code.
    edit(".original-builder .sample-caption{margin-top:12px}",
         ".app-surface .original-builder .source-box textarea{background:none}\n.original-builder .sample-caption{margin-top:12px}")

    # The specification keeps code out of saved filters.
    edit("function saveEditor(){\n", "const unsavedCode=e=>e.type==='filters'&&e.mode==='code';\nfunction saveEditor(){\n if(S.editor&&unsavedCode(S.editor))return;\n")
    edit("(f?tag(selectedName(prefs(),e.type)):",
         "(unsavedCode(e)?'<small>Code can’t be saved. Use Rules.</small>':f?tag(selectedName(prefs(),e.type)):")
    edit("'store-custom','',!e.result||!!e.result.error)", "'store-custom','',unsavedCode(e)||!e.result||!!e.result.error)")
    # The app runs any code that is typed, on the sample alone.
    edit("${c?'Debug preview uses the listed examples only.':'Only the test sample is used. Protected records are excluded.'}",
         "Only the test sample is used. Protected records are excluded.")
    edit("${f?'Test the conditions to see a match or a non-match.':",
         "${f?'Test the '+(e.mode==='code'?'code':'conditions')+' to see a match or a non-match.':")

    edit("function builder(){", LIMITS + "function builder(){")
    start = source.index("<b>Proposed local limits</b>")
    end = source.index("</div>`:''}", start)
    source = source[:start] + "<b>Local limits</b>${editorLimits(e).map(t=>'<p>'+esc(t)+'</p>').join('')}" + source[end:]

    # Steps of saved recipes that the first drawing left out.
    edit("['replace','Replace'],['prefix','Add prefix'],['suffix','Add suffix'],['lines','Remove blank lines']]",
         "['replace','Replace'],['first','Replace first'],['prefix','Add prefix'],['suffix','Add suffix'],['lines','Remove blank lines'],['color','Convert color']]")
    edit("['prefix','suffix','replace'].includes(a.op))parameter=", "['prefix','suffix','replace','first'].includes(a.op))parameter=")
    edit(" if(a.op==='replace')parameter+=", " if(a.op==='color')parameter=select('Color format','rule-value-'+i,approved.formats,a.v);\n if(['replace','first'].includes(a.op))parameter+=")
    edit("['replace','prefix','suffix'].includes(a.op)&&!a.v", "['replace','first','prefix','suffix'].includes(a.op)&&!a.v")
    edit("  if(a.op==='prefix')out=a.v+out;", """  if(a.op==='first')out=out.replace(a.v,()=>a.to);
  if(a.op==='color'){
   const color=approved.convertSample('color-format',out,a.v);
   if(color.error)return {error:'Use a HEX, RGB, HSL, HSV or CMYK color with valid channels.'};
   out=color.text
  }
  if(a.op==='prefix')out=a.v+out;""")
    edit("step(val,val==='kind'?'text':", "step(val,val==='kind'?'text':val==='color'?'HEX':")

    # The app runs this code as written. A raw pattern has no line break escape.
    edit('return sub(r"\\\\n+", "\\\\n", text.strip())', 'return sub("\\\\n+", "\\\\n", text.strip())')
    edit("""script:'def matches(text):\\n    for tag in ["[review]", "[draft]"]:\\n        if tag in text:\\n            return True\\n    return False'""",
         """script:'def matches(text):\\n    return "[review]" in text or "[draft]" in text'""")
    return source
