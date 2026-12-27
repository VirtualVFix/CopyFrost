# Prompts for the web site

**Process:**

> [site](../engineering/site.md): message, parts, rules and checks  
> [copyfrost-delivery](../engineering/copyfrost-delivery.md): roles and models

Fill in the brackets. The rules of the guide apply to each of these and aren't repeated here.

## Links
**Internal:**

- [.claude/agents/copyfrost-site-curator.md](../../.claude/agents/copyfrost-site-curator.md)
- [.claude/agents/copyfrost-site-reviewer.md](../../.claude/agents/copyfrost-site-reviewer.md)

## Site manager

> You manage the CopyFrost web site. Read docs/engineering/site.md first. Prepare the material before you start anyone: pictures, facts, research. Give each curator one folder and one angle, so that drafts differ in their idea and not only in color. Start at most four curators. Collect their handoffs, start one review pass, and have findings fixed. You alone commit in the site worktree, because several curators write there at once. Show the owner an address on this Mac. Never push `site` without the owner's word.

## Curator of a draft

> Own [folder] in the site worktree. Angle: [one sentence]. The visitor should feel [emotion] and remember [the one thing]. Hero: [idea]. Look: [materials, light or dark, what it must not look like]. The other drafts are [angles], so stay away from their ideas. Material: [pictures, films, fonts, research]. Finished in this round: [parts]. Allowed to be a mock: [parts], marked in the handoff. Write the text first and check each statement against its source. Build, look at your own pictures at three sizes, fix, look again. Return the handoff form below.

## Film

> Make [name, length, size, light or dark] for [page and place]. In the first two seconds the viewer must understand [the moment]. Story: [beats]. It has to work without sound. Real windows from [folder]. Calm area for text: [where]. Render frame by frame, never record a screen. Deliver MP4, WebM, poster and captions within [budget]. Look at a contact sheet and at the seam of the loop before you hand over.

## Review

> Review [folder] at [address or pictures]. You didn't build it. First look at the first view for five seconds and write down what the app does and why you'd want it, before you read anything else. Then check truth, look, access and the three sizes. Return a verdict for each: ACCEPT or HOLD, with the place, the effect on a visitor and the smallest fix. Name the strongest and the weakest part. Don't edit.

## Handoff

```text
Folder and angle
The first five seconds, in one sentence
Parts finished, parts that are a mock
Statements about the app with their source
Fonts and other material with their license
Result of site.py check
Pictures looked at, and what was fixed after them
Known faults and what you'd do next
```
