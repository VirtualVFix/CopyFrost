# Words in Korean

**Related**:

> [language-guide](../language-guide.md): planned languages and the wording rules of each  
> [localization](../localization.md): how a text gets into the app and when it's translated

Facts use the formal polite style (합니다) and instructions use 하세요. Names inside a sentence stand in ‘ ’, and no text uses double particle forms such as 은(는).

## Words
| English | Translation | Note |
|---|---|---|
| History | 기록 | |
| item or record | 항목 | |
| capture (save copies) | 저장 | Also the Capture tab and Save. "캡처" means a screenshot. |
| pause | 일시 중지 | Saving. A video's button says "일시 정지". |
| resume | 재개 | |
| lock | 잠금 | |
| unlock | 잠금 해제 | |
| protect | 보호 | |
| protected | 보호된 | The label alone is "보호됨". |
| secret | 비밀 항목 | |
| reveal | 내용 보기 | |
| hide | 가리기 | Apple's Hide. |
| mask | 가리기 | Same word as hide. The state is "가려짐". |
| pin | 고정 | |
| unpin | 고정 해제 | |
| pinned | 고정됨 | The negative is "고정되지 않은". |
| filter | 필터 | |
| transform (noun) | 변환 | |
| transform (verb) | 변환 | |
| activity | 용도 | |
| set | 세트 | |
| category | 카테고리 | |
| Quick strip | 빠른 막대 | |
| Peek | 살짝 보기 | |
| Space (the key) | 스페이스 | "스페이스 키를" in a sentence, "스페이스 살짝 보기" for Space peek. |
| Quick Look | - | No text in the app names it. Apple calls it "훑어보기" in macOS 15, so keep Peek apart from it. |
| side preview | 측면 미리보기 | |
| preview pane | 미리보기 패널 | |
| list only | 목록만 | |
| density | 밀도 | |
| file proxy | 파일 참조 | |
| row buttons | 행 버튼 | |
| expire | 만료 | |
| cleanup | 정리 | |
| plain text | 일반 텍스트 | |
| setup | 초기 설정 | "설정" alone is Settings. |
| Settings | 설정 | |
| notice | 알림 | |
| watched folder | 감시 폴더 | |
| clipboard | 클립보드 | |
| screenshot | 스크린샷 | |
| screen recording | 화면 녹화 / 화면 기록 | "화면 기록" is the macOS permission. |
| keyboard shortcut | 키보드 단축키 | |
| shortcut (a pinned filter or transform) | 바로가기 | Not "단축키", which is a key combination. |
| Bin | 휴지통 | |
| Copy | 복사하기 | The command alone. Compounds say "복사". |
| Paste | 붙여넣기 | |
| Delete | 삭제 | |
| Remove | 제거 | |
| Clear | 지우기 | |
| Reset | 재설정 | |
| restart (CopyFrost) | 재실행 | macOS says "재시동" for the Mac. |
| Restore | 복원 | |
| Save | 저장 | Same word as capture. |
| Basic | 기본 | |
| Custom | 사용자 설정 | |
| Suggested | 추천 | |
| default | 기본값 | |

## Keep in mind
- The only plural form is "other". Items are counted with 개 after the number ("항목 %lld개").
- Don't put a particle that changes with the sound directly after %@. Add a noun or reorder: "‘%1$@’ 항목은", "%2$@의 %1$@".
- "CopyFrost", "Ice Fold", "Finder", "Touch ID" and "Secure Enclave" stay as they are. Terminal is "터미널".
- Sample texts keep two fixed parts in English: "Prompt:" at the start and the line "## Format". A Terminal repair sample needs one of the ASCII marks . ! ? … : ) before a list number or bullet, or there's nothing left to repair.
- "표시" can mean both show and mark. Use "내용 보기" for reveal and "지정" for what the person marked.
- A line can break between a Latin word or a closing quote and its particle. Where that showed on a screen, the text has a word joiner (U+2060) there.
- Open for a native speaker: the tab name "저장" for Capture, the names "빠른 막대" and "살짝 보기", "용도" for activity, and "바로가기" for pinned filters and transforms.
