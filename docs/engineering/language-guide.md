# CopyFrost language guide

Use the relevant locale section with the [localization checklist](localization.md). English is the source and per-element fallback.

## Project languages

Use this list for translation choices, assignments and coverage reports. The approved release manifest or direct request determines which languages to translate. Track bundled resources and native verification separately.

| Scope | Languages |
|---|---|
| Launch plan | English (`en`), German (`de`), Japanese (`ja`), French (`fr`), Spanish (`es`), Simplified Chinese (`zh-Hans`), Korean (`ko`) |
| Also in the setup prototype | Russian (`ru`) |
| Additional translation targets | Italian (`it`), Traditional Chinese (`zh-Hant`), Portuguese for Brazil (`pt-BR`), Dutch (`nl`) |

Current state (2026-12-28): the owner assigned all eleven languages and the app has them. Portuguese is the Brazilian variant (`pt-BR`), which macOS also shows to a reader from Portugal. Each language had one translation, one independent review of every text and one of its screens. No native speaker has read them yet, and nobody has checked them with VoiceOver. Texts that only a Debug build shows stay English.

“All project languages” covers English and the eleven translation targets above. Keep the two Chinese scripts distinct. Count Portuguese once in language inventories. The texts of the app are Brazilian, so a form from Portugal is a fault. A second variant (`pt-PT`) would be a new language and needs the owner's word.

## Decide what the text must do

Read the visible screen and control role, then trace its implementation. A label should let someone predict the result. Match the same operation in a localized Mac app, ideally the exact control in Finder, TextEdit, System Settings, Notes or another Apple app. Record OS, locale, path, visible term, effect and the reason for any difference. For specialized workflows compare a second native utility if available. A competitor's feature or the Paper Nest prototype can suggest wording. The current action determines whether it fits.

The command pairs below come from Apple’s localized Mac **Edit** menus. Check the installed target OS for exact permission and menu names. Do not copy article headlines onto buttons. For instance, Apple's German article uses “Einfügen” in its headline and “Einsetzen” for the actual Paste command. [Apple writing guidance](https://developer.apple.com/design/human-interface-guidelines/writing) · [Additional language style references](https://learn.microsoft.com/en-us/globalization/reference/microsoft-style-guides)

| Intent | Confirm before choosing a word |
|---|---|
| Copy, paste, paste as plain text | Copy updates the clipboard. Paste may deliver to the previous app. Manual fallback still needs ⌘V. Plain text removes formatting. Confirm that a text representation exists. |
| Pause, lock, mask, hide, reveal | Pause stops new capture. Explicit lock protects access and stops capture. Mask changes display. Hide reverses a reveal. Do not imply that masking encrypts, deletes or stops capture. Distinguish pausing media from pausing history. |
| Pin, unpin, pinned | Check the object. A pinned item affects retention and order. A pinned action changes order. Verify the difference between a command and a state. |
| Clear, delete, remove, reset | State the affected object. Clearing a filter preserves history. Clearing unpinned history acts across filters. Removing a reference differs from deleting an original file. Name the destructive action on the confirmation button. |
| Locate, show, save, replace | Locate may prompt for a missing original. Show in Finder selects an existing file. Replace can change an item or file. Confirm which one and preserve warnings. |
| Permission, setting, state | Asking for access, opening System Settings, and reporting permission granted have distinct meanings. Check the exact macOS version. Preserve uncertainty when detection is limited. |

## Editorial pass

Read each screen as a native user, including the text spoken in sequence. Check spelling, verb and noun agreement, article and case, polarity, time, plurality and the subject of every action. Use one term for the same object and change it when the operation changes. Read errors as a pair of questions. What happened? What can I do next? Keep only helpful information.

The examples below flag potential boilerplate or traces of literal translation. Punctuation and word choice cannot establish authorship. Review context before changing a phrase. Avoid generic praise, filler introductions, repetitive mini-headings, overstated certainty and lists inserted for rhythm. Preserve natural punctuation, required nonbreaking spaces and platform conventions. Never strip Unicode or punctuation wholesale. Check pasted straight quotes, doubled spaces, stray Markdown, invisible controls, placeholder syntax, repeated wording, title case imported from English and unnecessary exclamation marks. Preserve code and user content verbatim.

### English · en

Use a direct verb for an action and a short phrase for a state. Match capitalization to neighboring native controls. Use the same apostrophe and ellipsis style throughout a surface. An ellipsis on a command signals a needed follow-up step. Check progress labels separately. Avoid em dashes in CopyFrost prose, repeated “please”, “simply”, “effortlessly”, “seamlessly”, “rest assured” and “unlock the power of”. Keep **Unlock** when it opens locked history. Prefer “9 min left” over “left 9 min”. Avoid mixing first-person and second-person instructions. [Edit → Copy / Paste](https://support.apple.com/en-us/102553)

### German · de

Use concise infinitives for actions. In guidance use the familiar singular consistently with the wizard and Apple's Mac help. Check noun capitalization, compound nouns, case after prepositions, separable verbs, German quotation marks („…“) and decimal commas. Replace stacked nouns and passive constructions such as “Die Durchführung des … erfolgt” with a verb. Flag “problemlos”, “ganz einfach”, “nahtlos” and “Bitte beachten Sie” when they add no meaning. Check long compound labels at the narrowest width and ensure a final negation remains visible. [Bearbeiten → Kopieren / Einsetzen](https://support.apple.com/de-de/102553) The words the app uses are in [Words in German](words/de.md).

### Japanese · ja

Use short conventional action labels and consistent です・ます explanations. Omit an obvious subject. Check particles around product names and variables, counters such as 件 for records, and distinctions between a setting and a completed action. Avoid repeated あなた, 簡単に, シームレスに, 〜することができます and excessive お願いいたします. Use 「」 and Japanese punctuation where natural. Keep code, units and shortcuts legible. Check line starts for closing punctuation and line ends for opening marks. A button rarely needs a final 。 [編集 → コピー / ペースト](https://support.apple.com/ja-jp/102553) The words the app uses are in [Words in Japanese](words/ja.md).

### French · fr

Use infinitives for actions and consistent vous in explanatory text. Check elision, gender, accents on capitals, agreement and count-sensitive phrasing, including zero. Use typographic apostrophes and locale-appropriate nonbreaking spaces with « … » and double punctuation. Review Canadian French separately when selected. Flag “en toute simplicité”, “de manière fluide”, “veuillez noter que” and repeated “vous pouvez”. Distinguish clearing a search field from deleting saved entries. [Édition → Copier / Coller](https://support.apple.com/fr-fr/102553) The words the app uses are in [Words in French](words/fr.md).

### Spanish · es

Use infinitives for commands and a consistent direct voice in instructions. Prefer a neutral solution where Spain and Latin America differ, then check regional system terms separately. Check opening ¿ and ¡, accents, agreement, pronouns and singular versus plural verbs with countdowns. Avoid English heading capitalization, “de forma sencilla”, “sin problemas”, “cabe destacar que” and repeated “puedes”. Review the object of borrar, eliminar and desmarcar before choosing a destructive label. [Edición → Copiar / Pegar](https://support.apple.com/es-es/102553) The words the app uses are in [Words in Spanish](words/es.md).

### Simplified Chinese · zh-Hans

Use compact verb–object actions, Simplified characters and consistent macOS terminology. Check measure words such as 项 or 条, negation, time units and whether a phrase means an action or a completed state. Avoid redundant 您可以, 轻松, 一键, 无缝, 为您 and mechanical 进行…操作. Use full-width Chinese punctuation in sentences and preserve literal symbols in code and shortcuts. Do not insert spaces between Chinese characters. Verify CJK and Latin boundaries in the actual font. Compare the localized Mac Copy menu with the design's 复制 before adopting either term for a specific action. [编辑 → 拷贝 / 粘贴](https://support.apple.com/zh-cn/102553) The words the app uses are in [Words in Simplified Chinese](words/zh-hans.md).

### Korean · ko

Use concise action nouns on controls and a consistent polite style in guidance. Check spacing, counters, particles and endings after variable names and numbers. Prefer rephrasing to displaying mechanical 은(는), 이(가) or (으)로 constructions. Avoid repeated 사용자는, 손쉽게, 원활하게, 간편하게 and 할 수 있습니다 when a direct instruction is clearer. Check word breaks, mixed Hangul and Latin text and the baseline beside keycaps. Review the spoken action as well as the visible label. [편집 → 복사 / 붙여넣기](https://support.apple.com/ko-kr/102553) The words the app uses are in [Words in Korean](words/ko.md).

### Russian · ru

Prefer infinitives for actions and direct, consistent instructions. Check case after verbs and prepositions, aspect, agreement, and the difference between an action and a past result. Test 1, 2, 5, 11, 21, 22, 25 and 101 with each noun. Use «…», appropriate nonbreaking spaces and a consistent ё policy. Avoid “данный”, “осуществить”, “с лёгкостью”, “позволяет вам” and impersonal chains such as “будет произведено удаление”. Preserve natural Russian syntax when a variable cannot be declined. [Правка → Копировать / Вставить](https://support.apple.com/ru-ru/102553) The words the app uses are in [Words in Russian](words/ru.md).

### Italian · it

Use short imperatives for commands and consistent direct instructions. Check articles, elision, accents and agreement around counts and file names. Distinguish the clipboard (Appunti) from saved history. Verify whether a command removes a reference or deletes the file before choosing Rimuovi or Elimina. Check long confirmations at the minimum width. [Modifica → Copia / Incolla](https://support.apple.com/it-it/102553) The words the app uses are in [Words in Italian](words/it.md).

### Traditional Chinese · zh-Hant

Use concise verb–object labels and review terminology in the requested region. For Taiwan, check 剪貼板 for the clipboard and 貼上 for Paste. Converting characters from Simplified Chinese can leave the wrong command or vocabulary. Check counters, negation, full-width punctuation, line breaks around 「」 and mixed Latin text. Review Hong Kong terminology separately when assigned. [編輯 → 拷貝 / 貼上](https://support.apple.com/zh-tw/102553) The words the app uses are in [Words in Traditional Chinese](words/zh-hant.md).

### Portuguese · pt

Use infinitives for commands. Check agreement, contractions, accents and plural forms with zero, one and several items. Keep the form of address and system terminology consistent within each variant. For example, Apple uses “Pressione” in Brazil and “Prima” in Portugal for a keyboard instruction. Check the names of modifier keys and the clipboard in the same region. [Brazil (`pt-BR`) · Editar → Copiar / Colar](https://support.apple.com/pt-br/102553) · [Portugal (`pt-PT`) · Editar → Copiar / Colar](https://support.apple.com/pt-pt/102553) The words the app uses are in [Words in Brazilian Portuguese](words/pt-br.md).

### Dutch · nl

Use concise imperatives on controls and consistent je in explanations. Check compound nouns, separable verbs, articles and word order around placeholders. Keep the distinction between the clipboard (klembord) and its history (klembordgeschiedenis). Check long compounds at narrow widths and keep the object visible on destructive actions. [Wijzig → Kopieer / Plak](https://support.apple.com/nl-nl/102553) The words the app uses are in [Words in Dutch](words/nl.md).

## Record the decision

For a new or disputed term, record the language, object, full action, native reference and location, accepted full/compact/spoken forms and examples of where the word would be wrong. Keep compact and spoken forms linked to one intent. Use the [review forms](../prompts/localization.md) to record uncertain choices or missing native evidence.
