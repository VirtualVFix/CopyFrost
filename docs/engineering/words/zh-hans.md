# Words in Simplified Chinese

**Related**:

> [language-guide](../language-guide.md): planned languages and the wording rules of each  
> [localization](../localization.md): how a text gets into the app and when it's translated

The texts address the reader as 你, not 您. Sentences use full-width punctuation and “ ” around names, with a space between Chinese and Latin letters or numbers ("解锁 CopyFrost").

## Words
| English | Translation | Note |
|---|---|---|
| History | 历史记录 | |
| item or record | 项目 | Counted as "个项目". |
| capture (save copies) | 记录 | Also the Capture tab. Not "捕获" or a screenshot word. |
| pause | 暂停 | |
| resume | 继续 | |
| lock | 锁定 | |
| unlock | 解锁 | |
| protect | 保护 | |
| protected | 受保护 | |
| secret | 机密 | A single one is "机密项目". |
| reveal | 显示 | |
| hide | 隐藏 | |
| mask | 遮盖 | |
| pin | 置顶 | |
| unpin | 取消置顶 | |
| pinned | 已置顶 | |
| filter | 筛选条件 | Shortened to "筛选" on the Filters tab. |
| transform (noun) | 转换 | |
| transform (verb) | 转换 | |
| activity | 用途 | |
| set | 组合 | |
| category | 类别 | |
| Quick strip | 快捷条 | |
| Peek | 速览 | Not "快速查看", which is Apple's Quick Look. |
| Quick Look | - | No text in the app names it. Apple calls it "快速查看" in macOS 15, so keep Peek apart from it. |
| side preview | 侧边预览 | |
| preview pane | 预览栏 | |
| list only | 仅列表 | |
| density | 密度 | |
| file proxy | 引用 | "文件引用" in longer texts. |
| row buttons | 行按钮 | |
| expire | 过期 | |
| cleanup | 清理 | |
| plain text | 纯文本 | |
| setup | 初始设置 | "设置" alone means Settings, so the first-run setup always has "初始". |
| Settings | 设置 | |
| notice | 提醒 | A notice inside the app. "通知" is for notifications. |
| watched folder | 监视的文件夹 | |
| clipboard | 剪贴板 | |
| screenshot | 截屏 | |
| screen recording | 录屏 | |
| keyboard shortcut | 快捷键 | |
| shortcut (a pinned filter or transform) | 快捷方式 | Not "快捷键", which is a key combination. |
| Bin | 废纸篓 | |
| Copy | 拷贝 | Apple's word for Copy, not "复制". |
| Paste | 粘贴 | |
| Delete | 删除 | |
| Remove | 移除 | |
| Clear | 清除 | |
| Reset | 还原 | |
| restart (CopyFrost) | 重新开启 | macOS says "重新启动" for the Mac. |
| Restore | 恢复 | |
| Save | 存储 | Apple's word for Save, not "保存". |
| Basic | 基础 | |
| Custom | 自定 | |
| Suggested | 推荐 | |
| default | 默认 | |

## Keep in mind
- The only plural form is "other". Items take "个项目" or "项".
- Chinese needs no endings on values: "置顶%@", "%@，来自 %@". Don't join two sentences with a space.
- "CopyFrost" and "Ice Fold" stay. macOS names follow Apple: "访达" for Finder, "触控 ID" for Touch ID, "安全隔区" for Secure Enclave, "终端" for Terminal.
- Sample texts keep two fixed parts in English: "Prompt:" at the start and the line "## Format". A Terminal repair sample needs one of the ASCII marks . ! ? … : ) before a list number or bullet, or there's nothing left to repair. Chinese 。 doesn't count there.
- A name or key that goes into %@ can be a Chinese word, so put it in quotes without spaces (“%@”). Numbers, sizes and symbols such as ⌘V keep a space.
- Secrets is the name of a list: “机密” in "Move to Secrets".
- Open for a native speaker: nothing was listed.
