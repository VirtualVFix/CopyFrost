# Website

**Related**:

> [Style of the page](site-style.md): color, type, space, motion and words  
> [Films](site-film.md): the opening, the film, music and sounds  
> [Prompts for the site](../prompts/site.md): briefs for a change, a film, sounds and the review  
> [Delivery](copyfrost-delivery.md): the roles and the way of a change  
> [Branches](branches.md): the check of every commit, also for the branch `site`  
> [Tutorial](../release/docs/tutorial.md), [answers](../release/docs/faq.md): the source of the help pages

The site is at [virtualvfix.github.io/CopyFrost](https://virtualvfix.github.io/CopyFrost/). It has one job: a person who has never heard of CopyFrost should want it, and trust it, before they scroll. Later it sends them to the App Store. It also answers questions and takes reports. This guide says how to get there and what the pages must never do.

## Links
**Internal**:

- [website/README.md](../../website/README.md): the source of the website. Start there to change or rebuild something.
- [scripts/site.py](../../scripts/site.py): makes the help pages and the folder that goes online, checks, takes pictures, shows the site on this Mac
- [scripts/test_site.py](../../scripts/test_site.py): tests of the tool
- [scripts/site_pictures.py](../../scripts/site_pictures.py): takes the pictures of the app in the test Mac and cuts them
- [scripts/test_site_pictures.py](../../scripts/test_site_pictures.py): tests of that tool, without a test Mac
- [site-pictures.csv](site-pictures.csv): the list of these pictures
- [PRIVACY.md](../../PRIVACY.md): the limit of every privacy promise

## Where it lives
| Place | Holds |
|---|---|
| [`website/`](../../website/README.md) on `dev` | The source: the webpage, its app pictures, its opening, the films of its tour and their songs. Every change is made here. |
| Branch `site` | The website as visitors see it, nothing else. It shares no history with `dev` and is never merged. GitHub Pages shows it. The tool writes it, nobody edits it by hand. |
| Branch `claude/site-variants` | The drafts and turned-down variants of December 2026. It stays on the owner's Mac, and nothing is changed there any more. |
| `docs/`, `scripts/`, `.agents/`, `.claude/` and `.codex/` on `dev` | The guides and prompts, the tools, the skills and agents |

`SITE` in the commands below is `website/page`, the folder with `index.html`. Work in a worktree of your own, like every change on `dev`. The owner sees every version on this Mac first. A push of `site` puts it online at once, so it needs the owner's word each time.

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
- Not "all secrets" and not "100 %". Never write "hides your passwords", "long random passwords" or "what looks like a password", because the app misses ordinary ones. These sentences are checked, so use them as they are: "Keys, card numbers and most random strings of 20 characters or more are hidden, and they leave the history after 10 minutes." "Other passwords look like ordinary text, so CopyFrost can miss them. Click the shield to protect one." "Copies your password manager marks as confidential are never saved."
- "The contents are encrypted" is true. "Everything is encrypted" is not.
- macOS 26 and later has a clipboard history in Spotlight. Never write that a Mac can't do this. Say what CopyFrost adds, and answer the question in the FAQ.
- No "never lose a copy" and no "unlimited": History starts with 25 items plus pins. "Gone after 10 minutes" means gone from this history, not from the clipboard.
- The password question is answered by the second screen, because it stops people from using any clipboard history.
- The headline stands still. When it is a picture, the line below says plainly that this is a clipboard manager for the Mac that keeps a history.

### Words people search for
From the suggestions of Google and DuckDuckGo in English on 2026-12-30. They show that people type a phrase, not how often.

| Phrases | Where they stand |
|---|---|
| clipboard manager mac, clipboard manager macos, clipboard history mac | Title, description and first line of the main page |
| open source clipboard manager mac, clipboard manager mac github | Description, privacy part, answers, the readme files |
| how to see clipboard history on mac, clipboard history shortcut, sequoia | Answers, title of the tutorial |
| how to paste without formatting mac | Answers, description of the tutorial |
| recover copied text mac | Answers, and they say honestly that only a copy that was saved at that time comes back |
| is clipboard history safe, encrypted clipboard manager | Answers |
| clipboard manager mac free, best clipboard manager mac | Nowhere: no prices and no comparisons |

- Each phrase stands once, in a true sentence. Search engines count repeated words as spam, and answers of AI tools use such a page less.
- The title of a tab says what a stranger searches for. The head on the page stays short. Both are in `PAGES` of `scripts/site.py`, for the main page in `index.html`.
- The made-up items of the tour, in the window and in the menu, carry `data-nosnippet`, so that no search result shows them. A new drawn part outside `.live` needs it too.
- No keyword tag, no `llms.txt` and no markup for questions: the search engines don't use them.

## The parts
Each part carries `data-part` with its name, so that the check finds it.

| Part | Must do |
|---|---|
| `hero` | The first five seconds |
| `demo` | The tour: one window that does the daily work, scene by scene |
| `why` | The everyday moments in which this app saves time or trouble |
| `features` | The five to seven best features with a picture each, and the rest as a list |
| `privacy` | What is kept, hidden, skipped and for how long, with a link to the policy |
| `tutorial` | The first three steps, and a link to the full tutorial |
| `faq` | Six to eight questions that stop a person from trying it, and a link to all answers |
| `help` | Report a bug, suggest a feature, send feedback, with a warning never to post clipboard content |

`tutorial.html`, `faq.html` and `privacy.html` are made from the documents of the app. Change the document, never the page. `help.template.html` gives them the look of the site.

```sh
python3 -B scripts/site.py fonts website/page                      # once in a new clone, because dev doesn't keep fonts
python3 -B scripts/site.py pages website/page                      # after a change of a document
python3 -B scripts/site.py check website/page
python3 -B scripts/site.py shoot website/page reports/site-screens # pictures on a wide screen, a laptop and a phone
python3 -B scripts/site.py serve website                           # stays open, http://127.0.0.1:8791/page/
```

`site.py` checks the files. The checks in real browsers are in `website/tools/`, and [website/README.md](../../website/README.md) says what each one finds.

## Design
The look is settled: [the style guide](site-style.md) for the page, [the film guide](site-film.md) for everything that moves by itself. A change stays inside it. A new look is a decision of the owner, and then it starts as a copy, so that the version they liked stays as it was.

### Pictures of the app
Every window comes from the real app, taken in the test Mac with made-up items. Nothing inside a window is changed.

```sh
python3 -B scripts/site_pictures.py shoot reports/site-pictures history          # takes it in the test Mac
python3 -B scripts/site_pictures.py cut reports/site-pictures website/shared/app history
```

Without a name both commands do the whole [list](site-pictures.csv). The first one queues for the test Mac, about 1 minute a picture after the start, and **takes only what is missing**. So after a change of the app, first delete the old original, or give a new folder. An original is `reports/site-pictures/paste-on/TONE-SCENE-MOMENT.png` (`paste-off` for the ones with Copy, `paste-on-de` for a language): the picture `history`, dark, is `dark-history-before.png`. The scene and the moment are in the second column of the list. `history` is the window with the list and the preview, `history-list` the view that has only the list. A new clone has no originals.

A new picture is one line in the list: its name, the scene, the tone, with Paste or Copy, and a language if it isn't English. The page is dark, so Light is only for the three pictures of the films that need it. All languages go in one round. The scenes are in `scripts/guest/shots.sh`. A menu that reaches past the window is cut out with it, without the desktop of the test Mac.

**What else changes with a picture:**

| Where it's used | What to do |
|---|---|
| The webpage | `git grep -n "NAME" website/page` finds it. When its size changed, look at `data-cut` and the places in `playing.js`. |
| The drawn window of the tour | It's drawn after the picture `history`. Change `window.js` and `window.css`, or `menu.js` and `menu.css`. |
| The opening | Its pictures are listed in [website/film/README.md](../../website/film/README.md), and all of them have to come from the same build. A new footer or toolbar also moves the pixel numbers in `film/lib/appwin.js`. |
| The small pictures for slow lines | `bash website/tools/stills.sh` makes them again, those of the scenes and those of the setup. `node website/tools/test.cjs` fails until it has run. |
| The tour films | They film the webpage, so film both again. |
| The picture that chats show for a link | `img/preview.jpg` shows the first view: `node tools/preview.cjs OUT.png` in `website/`, then the command in its first lines |
| The tutorial | `python3 -B scripts/site_pictures.py tutorial reports/site-pictures`, then `site.py pages website/page` |
| The readme and tutorial pictures on `main` | They come from another tool, see "The documents of each branch" in [branches](branches.md). |
| The design | The studio and the specifications change first, see `AGENTS.md`. |

Look at every new picture before it goes on the site. The Debug buttons **New filter…** and **New transform…**, a note about full storage and the state of an old macOS in Permissions have been in pictures before.

The tutorial has pictures of its own in `docs/release/docs/images/tutorial/`, because it's also read on GitHub. In the document a picture is a line of its own: `![what it shows](images/tutorial/NAME.webp "what to look at")`. Then `site_pictures.py tutorial reports/site-pictures` cuts every picture that the document names, and `site.py pages` puts them on the site.

## Technical rules
| Topic | Rule |
|---|---|
| Requests | Nothing is loaded from another server: no fonts, scripts, counters, embedded players. A privacy app can't track its visitors. |
| Storage | No cookies, no local storage, no access to the visitor's clipboard |
| Code | Plain HTML, CSS and JavaScript without a build step. It also works when the file is opened directly. |
| Fonts | At most four `woff2` files with an open license, kept beside them. San Francisco may come from the system (`system-ui`), never as a file or in a film. |
| Links to GitHub | No `labels=` or `assignees=`: visitors without rights get a 404. The report form sets its label. |
| Weight | First view up to 1.8 MB without film, a picture up to 500 KB, the opening up to 8 MB, a film up to 15 MB, the code of one page (`.js` and `.css`) up to 155 KB zipped, as GitHub sends it |
| Slow lines | The words come first and never wait for a script. Until the opening can play to its end, the visitor sees slides. The frost, the fox and the night load after it. `tools/slow.cjs` measures it. The order is under "Loading" in [the style guide](site-style.md). `site.py publish` leaves the notes in the code out of what goes online, so write as many as the next person needs. |
| Access | Keyboard, visible focus, contrast 4.5 to 1, alternative texts, headings in order, reduced motion, works at 200 % zoom |
| Sizes | From 320 px to 3840 px wide, also a phone on its side. The list and the tool are in [the style guide](site-style.md). It never scrolls sideways. |
| Without scripts | All text and links are there |

## The way of a change
A word, a picture or a wrong fact: the session changes it itself, checks and shows it. The table "Change something" in [website/README.md](../../website/README.md) says which file it is and what else moves with it. Anything larger goes this way:

1. **Brief.** The site manager writes down the owner's words, what stays, the facts and who owns which file.
2. **Build.** A curator owns its files. It writes the text first, then the page, then looks at its own pictures and fixes them. Two curators can work at once when one has the tour and the other the part below it.
3. **Check.** `site.py check` is clean.
4. **Review.** One pass by `copyfrost-site-reviewer`, who didn't build it: first impression, truth, style, access. A HOLD is fixed and looked at once more.
5. **Show.** The owner gets an address on this Mac. Only the owner accepts a page.
6. **Publish.** After the owner's word, as described below. Then open the live page.

## Publish
GitHub Pages shows the branch `site` from its root folder. The tool writes that branch from `website/`. It takes only the webpages and the files they name, moves the shared files to `media/`, and adds the license, the page for a wrong address (from `404.template.html`), what a chat shows for a link (with `img/preview.jpg`) and `sitemap.xml`, the list of the pages for search engines. A page that didn't change keeps its date there. It removes what the new version doesn't need, and it stops when `check` finds a fault.

**Once on a Mac**, the branch gets a folder of its own beside the repository:

```sh
git fetch origin site:refs/remotes/origin/site
git worktree add -b site ../CopyFrost-worktrees/site-public origin/site
```

Leave out `-b site` and `origin/` when this clone has the local branch already. The commit check works only with the hooks installed, see "Set up a Mac" in [branches](branches.md).

**Each time:**

1. Merge the change into `dev` first, so that the source of what is online is never lost.
2. Write the branch and look at it. The live address has a folder too, so serve the folder above it, and stop the server when you're done, because it shows every worktree in there to the programs on this Mac. The page is then at `http://127.0.0.1:8792/site-public/`. If `publish` says that the folder is no worktree, the path is wrong, and nothing in it would go online.

   ```sh
   python3 -B scripts/site.py pages website/page
   python3 -B scripts/site.py publish website/page ../CopyFrost-worktrees/site-public
   python3 -B scripts/site.py serve ../CopyFrost-worktrees 8792
   ```
3. Show it to the owner and ask if it may go online. Say what changed since the last time (`git -C ../CopyFrost-worktrees/site-public status --short`).
4. After the yes, commit and push. The [commit check](branches.md) reads every file. A new file at the top or a new font needs a line in `scripts/branch-files.json` on `dev` first.

   ```sh
   cd ../CopyFrost-worktrees/site-public
   git add -A
   TZ=UTC git commit -m "What a visitor sees now"
   git push origin site
   ```

   The push needs the GitHub login that owns the repository. When `gh auth status` shows another one as active, switch, push and switch back.
5. GitHub needs a minute or two. Then look at the live page: `cd website && ADDRESS=https://virtualvfix.github.io/CopyFrost/ node tools/visit.cjs`, and open it once on a real phone if you can.

### Move to a domain
1. Set the DNS records of the domain, as [GitHub describes](https://docs.github.com/pages/configuring-a-custom-domain-for-your-github-pages-site).
2. Put the domain into the file `CNAME` in `site-public`, for example `copyfrost.app`, and publish again. The tool keeps the file and uses the domain for all full addresses.
3. Change the address in the readme files, in this guide and in `ADDRESS` of `site.py`. The old address leads to the new one.

### Reports and ideas
The links in `help` open a new issue with a title to complete. Discussions are off in the repository. When they are turned on, ideas and feedback can go there.
