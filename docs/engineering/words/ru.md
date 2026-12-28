# Words in Russian

**Related**:

> [language-guide](../language-guide.md): planned languages and the wording rules of each  
> [localization](../localization.md): how a text gets into the app and when it's translated

The texts say вы with a small letter, and commands are infinitives. Quotes are «», ё is always written, and … has no space before it.

## Words
| English | Translation | Note |
|---|---|---|
| History | история | Capital "История" for the window. |
| item or record | запись | Feminine. Screen recording is "запись экрана", so say which one is meant. |
| capture (save copies) | сохранение / сохранять | |
| pause | приостановить | |
| resume | возобновить | |
| lock | заблокировать | |
| unlock | разблокировать | |
| protect | защитить | |
| protected | защищённый | |
| secret | секрет | |
| reveal | показать | |
| hide | скрыть | |
| mask | маска / маскировать | |
| pin | закрепить | |
| unpin | открепить | |
| pinned | закреплено | Neuter short form for a state, "Закреплённые" for a list. |
| filter | фильтр | |
| transform (noun) | преобразование | |
| transform (verb) | преобразовать | |
| activity | задача | |
| set | набор | |
| category | категория | |
| Quick strip | быстрая лента | |
| Peek | раскрыть | Opens a row in place. Not "Быстрый просмотр", which is Apple's Quick Look. |
| Quick Look | - | No text in the app names it. Apple calls it "Быстрый просмотр" in macOS 15, so keep Peek apart from it. |
| side preview | просмотр сбоку | |
| preview pane | область просмотра | |
| list only | только список | |
| density | плотность | |
| file proxy | ссылка на файл | "ссылка" alone also means a web link. |
| row buttons | кнопки в строке | |
| expire | срок хранения | For a passed one, "Срок истёк". |
| cleanup | очистка / очистить | |
| plain text | обычный текст | |
| setup | настройка | "Настройки" is Settings. |
| Settings | настройки | |
| notice | уведомление | |
| watched folder | отслеживаемая папка | |
| clipboard | буфер обмена | |
| screenshot | снимок экрана | |
| screen recording | запись экрана | |
| keyboard shortcut | сочетание клавиш | |
| shortcut (a pinned filter or transform) | ярлык | |
| Bin | Корзина | |
| Copy | скопировать | The button. The noun is "копия". |
| Paste | вставить | |
| Delete | удалить | |
| Remove | удалить / убрать | "убрать" for a mask or a filter taken away. |
| Clear | очистить / сбросить | "Очистить" a search, "Сбросить" search and filters together. A selection is "Снять выбор". |
| Reset | сбросить | |
| restart (CopyFrost) | перезапустить | macOS says "Перезагрузить" for the Mac. |
| Restore | восстановить / вернуть | "вернуть" for going back to suggested or earlier choices. |
| Save | сохранить | |
| Basic | Базовый | |
| Custom | Свои | "Другой…" for a value of your own. |
| Suggested | Подборка | |
| default | по умолчанию | A few buttons say "стандартные". |

## Keep in mind
- Plural forms are "one", "few", "many" and "other". "one" also covers 21, 31 and 101, so keep the number in it. Exactly 1 often has its own "1 …" text.
- An unknown name isn't declined: put it in «%@» or after a colon ("Срок хранения: %@", "%@, источник: %@").
- "CopyFrost", "Ice Fold", "Finder", "Touch ID" and "Secure Enclave" stay as they are. Terminal is "Терминал".
- Sample texts keep two fixed parts in English: "Prompt:" at the start and the line "## Format". A Terminal repair sample needs one of the ASCII marks . ! ? … : ) before a list number or bullet, or there's nothing left to repair.
- Cancel and Undo are both "Отменить", as in macOS. The key hints of the editor stand side by side, so Undo is "Отменить ввод" there.
- The appearance choices agree with "оформление": "Системное", "Светлое", "Тёмное".
- Open for a native speaker: "задача" for activity, "раскрыть" for Peek, "Поручения" for Action items, and "маска" both for masking and for a wildcard.
