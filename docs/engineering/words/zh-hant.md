# Words in Traditional Chinese

**Related**:

> [language-guide](../language-guide.md): planned languages and the wording rules of each  
> [localization](../localization.md): how a text gets into the app and when it's translated

The wording is for Taiwan and addresses the reader as 你. Names stand in 「」, the ellipsis is ⋯, and there is a space between Chinese and Latin letters or numbers.

## Words
| English | Translation | Note |
|---|---|---|
| History | 歷史記錄 | |
| item or record | 項目 | Counted as "個項目". |
| capture (save copies) | 收錄 | Not "記錄", which clashes with History, and not "擷取", which means a screenshot. |
| pause | 暫停 | |
| resume | 繼續 | |
| lock | 鎖定 | |
| unlock | 解鎖 | |
| protect | 保護 | |
| protected | 受保護 | |
| secret | 機密 | |
| reveal | 顯示 | |
| hide | 隱藏 | |
| mask | 遮蔽 | |
| pin | 釘選 | |
| unpin | 取消釘選 | |
| pinned | 已釘選 | |
| filter | 過濾條件 | Not "篩選", which no text uses. |
| transform (noun) | 轉換 | |
| transform (verb) | 轉換 | |
| activity | 用途 | |
| set | 組合 | |
| category | 類別 | |
| Quick strip | 快捷列 | |
| Peek | 速覽 | |
| Quick Look | - | No text in the app names it. Apple calls it "快速查看" in macOS 15, so keep Peek apart from it. |
| side preview | 側邊預覽 | |
| preview pane | 預覽面板 | |
| list only | 僅列表 | |
| density | 密度 | |
| file proxy | 參照 | "檔案參照" in longer texts. |
| row buttons | 列按鈕 | "列" is a row here. |
| expire | 過期 / 到期 | "到期" for the expiry time. |
| cleanup | 清理 | |
| plain text | 純文字 | |
| setup | 初始設定 | "設定" alone means Settings, so the first-run setup always has "初始". |
| icon | 圖像 | macOS says 圖像, not 圖示. An image is 影像. |
| authenticate | 認證 | For the identity of a person. 驗證 is for checking a file. |
| Space (key) | 空白鍵 | macOS says 空白鍵. 空格 is the character. |
| metadata | 後設資料 | |
| encryption key | 密鑰 | macOS says 密鑰, not 金鑰. |
| Settings | 設定 | |
| notice | 提示 | A notice inside the app. "通知" is for notifications. |
| watched folder | 監看的檔案夾 | |
| clipboard | 剪貼板 | |
| screenshot | 截圖 | |
| screen recording | 螢幕錄影 | |
| keyboard shortcut | 快速鍵 | |
| shortcut (a pinned filter or transform) | 捷徑 | Not "快速鍵", which is a key combination. |
| Bin | 垃圾桶 | |
| Copy | 拷貝 | Apple's word. "複製" is for Duplicate. |
| Paste | 貼上 | |
| Delete | 刪除 | |
| Remove | 移除 | |
| Clear | 清除 | |
| Reset | 重置 | |
| restart (CopyFrost) | 重新啟動 | macOS says "重新開機" for the Mac. |
| Restore | 回復 / 復原 / 還原 | "回復" for settings, "復原" for getting a file back, "還原" for Terminal layout. "還原" is also Undo. |
| Save | 儲存 | |
| Basic | 基本 | |
| Custom | 自訂 | |
| Suggested | 建議 | |
| default | 預設 | |

## Keep in mind
- The only plural form is "other". Items take "個項目".
- Chinese needs no endings on values. Quote unknown names: "返回「%@」".
- "CopyFrost", "Ice Fold", "Finder" and "Touch ID" stay as they are. "安全隔離區" is Secure Enclave and "終端機" is Terminal.
- Sample texts keep two fixed parts in English: "Prompt:" at the start and the line "## Format". A Terminal repair sample needs one of the ASCII marks . ! ? … : ) before a list number or bullet, or there's nothing left to repair. Chinese 。 doesn't count there.
- A name or key that goes into %@ can be a Chinese word, so put it in quotes without spaces (「%@」). Numbers, sizes and symbols such as ⌘V keep a space.
- Secrets is the name of a list: 「機密」 in "Move to Secrets".
- Open for a native speaker: "過濾條件" or "篩選條件" for a filter, "提取要求" or Pull Request, and "辦公文件" or Office 文件.
