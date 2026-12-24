# SPDX-License-Identifier: GPL-3.0-or-later
"""Apply CopyFrost product copy to the studio, leaving historical references intact."""
import re


def apply(source, replace):
    # English changes must fall back individually. Do not silently retarget translated keys.
    head, rest = source.split('const setupTranslations={')
    catalog, tail = rest.split('function setupText(source)')
    substitutions = [
        ('Capture & delivery', 'Capture & paste'),
        ('Capture and delivery', 'Clipboard capture and paste'),
        ("'Delivery',automaticDelivery(c)", "'Using saved items',automaticDelivery(c)"),
        ("group('Delivery',row('When I use an item',select('Paste delivery'", "group('Using saved items',row('Use a saved item',select('How to use a saved item'"),
        ("section('Delivery',deliveryNote(c)", "section('Using saved items',deliveryNote(c)"),

        ('Put the item on the clipboard. Press ⌘V where you want it.', 'Copy only. Switch to the destination app and press ⌘V.'),
        ('Paste into the app you just used. Requires Accessibility access.', 'Return to the previous app and paste automatically. Requires Accessibility access.'),
        ('History payloads are encrypted on this Mac. Keys are managed by Keychain.', 'Saved content is encrypted on this Mac. Keychain protects the encryption key.'),
        ('Paper Nest', 'Ice Fox'),
        ('Menu bar symbol', 'Menu bar icon set'),
    ]

    def english(text):
        for old, new in substitutions:
            text = text.replace(old, new)
        # Keep repository links and license text byte-for-byte intact.
        text = re.sub(r'(?<!/)CopyNe(?:st|xt)', 'CopyFrost', text)
        return re.sub(r'<(small|p) class="(?:promise|cr-info-text)"><b>C</b>opy .*?</\1>', '', text)

    def product(text):
        return ''.join(line if line.startswith(('const notices=', '  const licenseTexts =', '// Copyright')) else english(line)
                       for line in text.splitlines(keepends=True))

    source = product(head) + 'const setupTranslations={' + catalog + 'function setupText(source)' + product(tail)

    # Share the current gallery picker, preview and status renderer. Only the studio
    # capture bow differs from the native reference motion.
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # Center at (12,16.2) on the 24-unit paw. At peak growth the disc radius
    # reaches 3.3 units, leaving 0.5 units at the narrowest edge.
    edit("preset === 'paws' ? [.5, .67, .28]", "preset === 'paws' ? [.5, .675, .25]")
    edit("const cfDuration = action =>", "const cfDuration = (action, preset) => preset==='fox' && action==='capture' ? 560 :")
    edit("cfDuration(action)} ms", "cfDuration(action,key)} ms")
    edit("const duration = cfDuration(action);", "const duration = cfDuration(action,preset);")
    edit("duration=action==='copy'||action==='capture'?350:520", "duration=mark==='fox'&&action==='capture'?560:action==='copy'||action==='capture'?350:520")
    edit("if (peak === .28) {", """if (peak === .44) {
      const poses=[[0,0],[.13,-4],[.44,31],[.54,29],[.86,-2],[1,0]];
      const end=poses.findIndex(([time],i)=>i>0&&time>=t);
      const [a,x0]=poses[end-1], [b,x1]=poses[end];
      angle=x0+(x1-x0)*cfEase((t-a)/(b-a));
    } else if (peak === .28) {""")
    edit("function cfPeak(preset, action) {", "function cfPeak(preset, action) {\n    if(preset==='fox'&&action==='capture')return .44;")
    edit("preset === 'fox' ? [9.6, 17.28]", "peak === .44 ? [7.92,16.8] : preset === 'fox' ? [9.6, 17.28]")
    edit("fox: 'A green eye confirms a new capture.'", "fox: 'The fox dips her head to pick up the new item. Her eye glows green.'")
    edit("$('#menubar').innerHTML=commandBar();", """$('#menubar').innerHTML=commandBar();
 $('#menubar .menu-icon').dataset.symbol=cfPreset(prefs());
 setStudioSymbol(cfPreset(prefs()));""")
    edit("if(first)copy.appearance=prefs().appearance;", "if(first){copy.appearance=prefs().appearance;copy.menuSymbol=cfPreset(prefs())}")
    return source
