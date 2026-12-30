---
name: copyfrost-site-music
description: >-
  Write, change, render or check the songs and small sounds for the films of the CopyFrost website, let the owner listen to them, and put a chosen song under a film. Use for "music", "song", "sound", "melody", "harmony", "audio", "instruments" and "put the song under the video".
---

Read [the shared skill](../../../.agents/skills/copyfrost-site-music/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Change a note or a chord yourself. A new song belongs to a `copyfrost-site-film` agent whose brief says that it owns the sound, or to the Codex session for sounds in the herdr tab `cl_media` when it runs. Give it a brief file and reach it by message.
- Several songs at once: one agent for each, and each one writes only its own file in `website/music/songs/`.
