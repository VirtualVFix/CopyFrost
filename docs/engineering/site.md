# Web site

**Related**:

> [Prompts for the site](../prompts/site.md): briefs for the manager, the curators, the film and the review  
> [Delivery](copyfrost-delivery.md): the roles and the way of a change  
> [Branches](branches.md): the check of every commit, also for the branch `site`  
> [Tutorial](../release/docs/tutorial.md), [answers](../release/docs/faq.md): the source of the help pages

The site has one job: a person who has never heard of CopyFrost should want it, and trust it, before they scroll. Later it sends them to the App Store. It also answers questions and takes reports. This guide says how to get there and what the pages must never do.

## Links
**Internal**:

- [scripts/site.py](../../scripts/site.py): makes the help pages, checks, takes pictures, shows the site on this Mac
- [scripts/test_site.py](../../scripts/test_site.py): tests of the tool
- [PRIVACY.md](../../PRIVACY.md): the limit of every privacy promise

## Where it lives
| Place | Holds |
|---|---|
| Branch `site` | The finished pages, nothing else. It shares no history with `dev` and is never merged. GitHub Pages publishes it. |
| Branch `claude/site-variants` | Drafts to choose from. It stays on this Mac. |
| `dev` | This guide, the prompts, the agents, the skill and the tool |

The worktree is `~/projects/CopyFrost-worktrees/site`. The owner sees every version on this Mac first. A push of `site` publishes it at once, so it needs the owner's word each time.

## The message
| Step | What the visitor thinks | What we show |
|---|---|---|
| 1. Loss | "That happened to me today." | A copy that is pushed out by the next one and gone |
| 2. Relief | "It was there all along." | One shortcut, one word, the lost thing |
| 3. Desire | "I'd use this ten times a day." | Previews, numbers, transforms, pins, each in a real moment |
| 4. Trust | "And my passwords?" | Secrets are hidden and leave after 10 minutes, nothing leaves the Mac |
| 5. Action | "Where do I get it?" | One button, the same words everywhere |

The picture that ties it together is frost. Copying freezes a thing in place. A pin keeps it frozen. Ordinary items thaw after some days. Secrets melt in ten minutes. Use it for the idea and the motion. Don't make every sentence a pun about ice.

### First five seconds
- The first view answers three questions without scrolling: what is it, what do I get, is it for my Mac.
- The headline names the result for the person, in at most eight words. The product name isn't the headline.
- The real app is visible and moving, or usable, within one second. It's large enough to read.
- One main button. A second, quieter link may lead to the demo.
- Nothing blocks the view: no cookie banner, no pop-up, no loader.

### What the words must be
- Plain, short, about the person. A feature is told as a moment: "Copy five things, then paste five things."
- Every statement is true for the Release build. Its source is the tutorial, the answers, the privacy policy or the code. A curator lists the source of each one.
- No prices, no "free", no "buy". No comparison with other apps and no names of them.
- No Apple logo and no App Store badge until the app can be downloaded there. Before that the button is plain text.
- No invented reviews, numbers of users, awards or press. We have none yet. The demo, the public source and exact privacy facts have to earn the trust.
- Not "all secrets" and not "100 %". The app recognizes keys, card numbers and long random strings. A short password that a person made up is saved as ordinary text. So never write "hides your passwords" or "what looks like a password". Write "copies your password manager marks as confidential are never saved" and "keys, card numbers and long random passwords are hidden", and name the limit in the privacy part.
- "The contents are encrypted" is true. "Everything is encrypted" is not.
- macOS 26 and later has a clipboard history in Spotlight. Never write that a Mac can't do this. Say what CopyFrost adds, and answer the question in the FAQ.
- No "never lose a copy" and no "unlimited": History starts with 25 items plus pins. "Gone after 10 minutes" means gone from this history, not from the clipboard.
- The password question is answered by the second screen, because it stops people from using any clipboard history.
- The headline stands still. When it is a picture, the line below says plainly that this is a clipboard history for the Mac.

## The parts
Each part carries `data-part` with its name, so that the check finds it.

| Part | Must do |
|---|---|
| `hero` | The first five seconds |
| `demo` | Let the visitor see or do the main thing: lose, find, paste |
| `why` | The everyday moments in which this app saves time or trouble |
| `features` | The five to seven best features with a picture each, and the rest as a list |
| `privacy` | What is kept, hidden, skipped and for how long, with a link to the policy |
| `tutorial` | The first three steps, and a link to the full tutorial |
| `faq` | Six to eight questions that stop a person from trying it, and a link to all answers |
| `help` | Report a bug, suggest a feature, send feedback, with a warning never to post clipboard content |

`tutorial.html`, `faq.html` and `privacy.html` are made from the documents of the app. Change the document, never the page. `help.template.html` gives them the look of the site.

```sh
python3 -B scripts/site.py pages SITE
python3 -B scripts/site.py check SITE
python3 -B scripts/site.py shoot SITE reports/site-pictures
python3 -B scripts/site.py serve SITE
```

## Design
- The site belongs to the app: ice blue, night blue, paper, the folded fox, soft light. Real windows, not drawings of windows.
- One strong idea per page, everything around it is quiet.
- One orchestrated moment when the page opens. After that motion answers what the visitor does. No fade-in on every block.
- Give each block the layout its content needs. A grid of equal cards is the last choice.
- The site is dark, whatever the Mac is set to, and shows the app in Light and Dark: a switch with System, Light and Dark changes the pictures of the app, never the site. (Owner, 2026-12-27.)
- On a phone the pictures are cut to the part that matters, because a whole Mac window is unreadable there.

### Pictures and films
- Windows come from the native pictures of the comparison page, cut by `make_shots.py` in the site worktree. Nothing inside a window is changed.
- An imitation of the app that a visitor can use says so: "Interactive demo with made-up items".
- Films are made in the tab `cl_media`, see [the prompts](../prompts/site.md). Sources stay out of the branch `site`.
- Films have music and sounds, composed for them in code: no samples, no libraries, no known tunes. A film with sound starts only on a click and can be muted. A loop that starts by itself is silent.
- Each film has a poster that sells the app on its own, a text description and a way to stop it. With reduced motion the poster stays, also when the browser refuses to play (Low Power Mode does).

## Technical rules
| Topic | Rule |
|---|---|
| Requests | Nothing is loaded from another server: no fonts, scripts, counters, embedded players. A privacy app can't track its visitors. |
| Storage | No cookies, no local storage, no access to the visitor's clipboard |
| Code | Plain HTML, CSS and JavaScript without a build step. It also works when the file is opened directly. |
| Fonts | At most four `woff2` files with an open license, kept beside them. San Francisco may come from the system (`system-ui`), never as a file or in a film. |
| Links to GitHub | No `labels=` or `assignees=`: visitors without rights get a 404. The report form sets its label. |
| Weight | First view up to 1.8 MB without film, a picture up to 500 KB, a loop up to 4.5 MB, the film up to 15 MB |
| Access | Keyboard, visible focus, contrast 4.5 to 1, alternative texts, headings in order, reduced motion, works at 200 % zoom |
| Sizes | Checked at 1728, 1280 and 390 px. It never scrolls sideways. |
| Without scripts | All text and links are there |

## The way of a change
1. **Brief.** The site manager names the angle, the parts, the material and what is out.
2. **Build.** A curator owns one folder. It writes the text first, then the page, then looks at its own pictures and fixes them.
3. **Check.** `site.py check` is clean.
4. **Review.** One pass by `copyfrost-site-reviewer`, who didn't build it: first impression, truth, look, access. A HOLD is fixed and looked at once more.
5. **Show.** The owner gets an address on this Mac. Only the owner accepts a page.
6. **Publish.** After the owner's word: commit on `site`, check, push, then open the live page.

## Publish
GitHub publishes the branch `site` from its root folder. It holds `CNAME` with the domain and an empty `.nojekyll`. The report form for faults has to be on `main`, and Discussions have to be turned on, before the links in `help` go live.
