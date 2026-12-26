// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import Foundation

/// The wizard and both libraries use the same IDs. Examples are local illustrations.
public enum PaperNestCatalog {
    private static let builtInKeys = [
        "terminal": "terminalLayout", "color": "colorFormat", "trim": "trimWhitespace",
        "plain": "stripRichText", "quotes": "straightQuotes", "pretty": "jsonPretty",
        "minify": "jsonMinify", "b64": "base64Encode", "unb64": "base64Decode", "url": "urlDecode"
    ]

    public static func key(for id: TransformID) -> String {
        guard id.rawValue.hasPrefix("builtin.") else { return id.rawValue }
        let name = String(id.rawValue.dropFirst(8))
        return builtInKeys.first { $0.value == name }?.key ?? name
    }

    private static let suggestions: [SetupActivity] = [
        SetupActivity(choice: .init(id: "basic", name: "Basic", description: "The current CopyFrost experience. Sort by type and keep the familiar Transform menu.",
                  symbol: "list.clipboard", sample: "Review notes", matches: ["text"]),
                      filters: ["proxies","text","link","image","code","data","secret","personal","file","color","video","audio"],
                      transforms: ["terminal","color","trim","plain","quotes","pretty","minify","b64","unb64","url"]),
        SetupActivity(choice: .init(id: "code", name: "Code", description: "Group snippets, structured data and Terminal output. Clean up code before pasting.",
                  symbol: "chevron.left.forwardslash.chevron.right", sample: "let title = \"CopyFrost\"", matches: ["code"]),
                      filters: ["code","json","data","terminal","trace","patch","link"],
                      transforms: ["pretty","minify","terminal","fence","ansi","url"]),
        SetupActivity(choice: .init(id: "ai", name: "AI & prompts", description: "Collect prompts, replies and code blocks using local rules. Nothing goes to an AI service.",
                  symbol: "sparkle", sample: "Prompt: Write a short summary", matches: ["prompt","text"]),
                      filters: ["prompt","response","fences","markdown","json","link"],
                      transforms: ["prompt","context","extract","cleanmd","pretty","plain"]),
        SetupActivity(choice: .init(id: "docs", name: "Documents", description: "Keep PDFs, office files and text documents close. Prepare readable excerpts and citations.",
                  symbol: "doc", sample: "Release notes.pdf", matches: ["pdf","documents","file"]),
                      filters: ["documents","pdf","word","slides","sheets","markdown","file"],
                      transforms: ["fileName","cite","unwrap","hyphens","plain","bullets"]),
        SetupActivity(choice: .init(id: "writing", name: "Writing", description: "Separate drafts, links and quotes. Tidy line breaks and turn notes into usable lists.",
                  symbol: "pencil", sample: "Notes for the next review", matches: ["notes","text"]),
                      filters: ["notes","markdown","link","quotes","todo","personal"],
                      transforms: ["trim","quotes","unwrap","bullets","quote","linkmd"]),
        SetupActivity(choice: .init(id: "data", name: "Data", description: "Work with JSON, tables and configuration files. Reformat values and remove duplicate lines.",
                  symbol: "ellipsis.curlybraces", sample: "{\"section\":\"History\",\"items\":12}", matches: ["json","data"]),
                      filters: ["data","json","tables","yaml","xml","sheets"],
                      transforms: ["pretty","minify","dedupe","csv","tablemd","sort"]),
        SetupActivity(choice: .init(id: "design", name: "Design", description: "Find images, screenshots and colors quickly. Move values between a mockup and CSS.",
                  symbol: "paintpalette", sample: "#0A84FF", matches: ["hex","color"]),
                      filters: ["image","screenshot","color","svg","pdf","hex"],
                      transforms: ["color","cssToken","dimensions","imageMd","fileName"]),
        SetupActivity(choice: .init(id: "video", name: "Video", description: "Find footage, recordings and subtitle files. Save a frame or convert captions.",
                  symbol: "video", sample: "Harbor cut.mp4", matches: ["video","proxies"]),
                      filters: ["video","recordings","subtitles","timestamps","proxies","missing"],
                      transforms: ["frame","mediaInfo","timecode","srt","fileName"]),
        SetupActivity(choice: .init(id: "audio", name: "Audio", description: "Organize tracks, lossless audio, transcripts and cue times. Prepare notes from a recording.",
                  symbol: "music.quarternote.3", sample: "Morning notes.m4a", matches: ["audio","media"]),
                      filters: ["audio","lossless","transcript","timestamps","proxies"],
                      transforms: ["duration","mediaInfo","untimed","cueList","fileName"]),
        SetupActivity(choice: .init(id: "media", name: "Media", description: "Video and audio in one filter. Check media details and find missing originals.",
                  symbol: "play.fill", sample: "Harbor cut.mp4", matches: ["video","media","proxies"]),
                      filters: ["media","video","audio","subtitles","timestamps","proxies","missing"],
                      transforms: ["mediaInfo","duration","fileName","frame","untimed"])
    ]

    /// Settings describes a built-in filter in the words of the catalog that does the matching.
    private static func rule(_ id: String) -> String {
        ActivityFilterCatalog.builtIns.first { $0.id == id }?.description ?? ""
    }

    public static let filters: [SetupChoice] = [
        .init(id: "proxies", name: "Proxies", description: rule("proxies"),
                  symbol: "arrow.up.forward.square", sample: "Lake at dusk.png", matches: ["proxies"]),
        .init(id: "text", name: "Text", description: rule("text"),
                  symbol: "textformat", sample: "Notes for tomorrow", matches: ["text"]),
        .init(id: "link", name: "Links", description: rule("link"),
                  symbol: "link", sample: "https://example.org/notes", matches: ["link"]),
        .init(id: "image", name: "Images", description: rule("image"),
                  symbol: "photo", sample: "Lake at dusk.png", matches: ["image"]),
        .init(id: "code", name: "Code", description: rule("code"),
                  symbol: "chevron.left.forwardslash.chevron.right", sample: "let title = \"CopyFrost\"", matches: ["code"]),
        .init(id: "data", name: "Data", description: rule("data"),
                  symbol: "curlybraces", sample: "{\"section\":\"History\",\"items\":12}", matches: ["data"]),
        .init(id: "secret", name: "Secrets", description: rule("secret"),
                  symbol: "lock", sample: "••••••••", matches: ["secret"]),
        .init(id: "personal", name: "Personal", description: rule("personal"),
                  symbol: "person", sample: "Contact details", matches: ["personal"]),
        .init(id: "file", name: "Files", description: rule("file"),
                  symbol: "doc", sample: "Design review.txt", matches: ["file"]),
        .init(id: "color", name: "Colors", description: rule("color"),
                  symbol: "paintpalette", sample: "#0A84FF", matches: ["color"]),
        .init(id: "video", name: "Video", description: rule("video"),
                  symbol: "video", sample: "Harbor cut.mp4", matches: ["video"]),
        .init(id: "audio", name: "Music", description: rule("audio"),
                  symbol: "music.note", sample: "Morning notes.m4a", matches: ["audio"]),
        .init(id: "pinned", name: "Pinned", description: rule("pinned"),
                  symbol: "pin", sample: "Release checklist", matches: ["pinned"]),
        .init(id: "recent", name: "Last hour", description: rule("recent"),
                  symbol: "clock", sample: "Copied a moment ago", matches: ["recent"]),
        .init(id: "missing", name: "Missing originals", description: rule("missing"),
                  symbol: "exclamationmark.triangle", sample: "Archive.zip", matches: ["missing"]),
        .init(id: "media", name: "Media", description: rule("media"),
                  symbol: "play.fill", sample: "Harbor cut.mp4", matches: ["video","media","proxies"]),
        .init(id: "recordings", name: "Recordings", description: rule("recordings"),
                  symbol: "video", sample: "Screen Recording.mov", matches: ["recordings"]),
        .init(id: "lossless", name: "Lossless audio", description: rule("lossless"),
                  symbol: "music.note", sample: "Session.flac", matches: ["lossless"]),
        .init(id: "subtitles", name: "Captions", description: rule("subtitles"),
                  symbol: "text.alignleft", sample: "00:00:02,400 --> 00:00:06,500", matches: ["subtitles"]),
        .init(id: "transcript", name: "Transcripts", description: rule("transcript"),
                  symbol: "list.bullet", sample: "Speaker 1: Welcome back.", matches: ["transcript"]),
        .init(id: "timestamps", name: "Timecodes", description: rule("timestamps"),
                  symbol: "square.stack", sample: "00:02:45", matches: ["timestamps"]),
        .init(id: "screenshot", name: "Screenshots", description: rule("screenshot"),
                  symbol: "photo", sample: "Screenshot 2026-12-22.png", matches: ["screenshot"]),
        .init(id: "documents", name: "Documents", description: rule("documents"),
                  symbol: "doc.text", sample: "Release notes.pdf", matches: ["documents"]),
        .init(id: "pdf", name: "PDFs", description: rule("pdf"),
                  symbol: "doc.text", sample: "Release notes.pdf", matches: ["pdf"]),
        .init(id: "word", name: "Word processing", description: rule("word"),
                  symbol: "doc", sample: "Draft.docx", matches: ["word"]),
        .init(id: "slides", name: "Presentations", description: rule("slides"),
                  symbol: "square.stack", sample: "Overview.key", matches: ["slides"]),
        .init(id: "sheets", name: "Spreadsheets", description: rule("sheets"),
                  symbol: "tablecells", sample: "Expenses.xlsx", matches: ["sheets"]),
        .init(id: "notes", name: "Notes", description: rule("notes"),
                  symbol: "pencil", sample: "Notes for the next review", matches: ["notes"]),
        .init(id: "quotes", name: "Quotes", description: rule("quotes"),
                  symbol: "text.alignleft", sample: "“See you tomorrow.”", matches: ["quotes"]),
        .init(id: "todo", name: "To-dos", description: rule("todo"),
                  symbol: "checkmark.circle", sample: "- [ ] Send feedback", matches: ["todo"]),
        .init(id: "markdown", name: "Markdown", description: rule("markdown"),
                  symbol: "text.alignleft", sample: "## Review notes", matches: ["markdown"]),
        .init(id: "prompt", name: "Prompts", description: rule("prompt"),
                  symbol: "sparkle", sample: "Prompt: Write a short summary", matches: ["prompt"]),
        .init(id: "response", name: "AI replies", description: rule("response"),
                  symbol: "sparkle", sample: "Here’s the revised paragraph.", matches: ["response"]),
        .init(id: "fences", name: "Code blocks", description: rule("fences"),
                  symbol: "chevron.left.forwardslash.chevron.right", sample: "```swift\nlet x = 1\n```", matches: ["fences"]),
        .init(id: "terminal", name: "Terminal", description: rule("terminal"),
                  symbol: "terminal", sample: "$ swift build\nBuild complete!", matches: ["terminal"]),
        .init(id: "trace", name: "Errors & traces", description: rule("trace"),
                  symbol: "exclamationmark.triangle", sample: "at openDocument (Editor.swift:42)", matches: ["trace"]),
        .init(id: "patch", name: "Diffs", description: rule("patch"),
                  symbol: "square.stack", sample: "@@ -1 +1 @@\n+ Updated", matches: ["patch"]),
        .init(id: "json", name: "JSON", description: rule("json"),
                  symbol: "curlybraces", sample: "{\"section\":\"History\",\"items\":12}", matches: ["json","data"]),
        .init(id: "tables", name: "Tables", description: rule("tables"),
                  symbol: "tablecells", sample: "title,count\nDraft,12", matches: ["tables"]),
        .init(id: "yaml", name: "YAML", description: rule("yaml"),
                  symbol: "curlybraces", sample: "title: Draft\ncount: 12", matches: ["yaml"]),
        .init(id: "xml", name: "XML", description: rule("xml"),
                  symbol: "chevron.left.forwardslash.chevron.right", sample: "<title>Draft</title>", matches: ["xml"]),
        .init(id: "svg", name: "SVG", description: rule("svg"),
                  symbol: "pencil.tip", sample: "<svg width=\"48\" height=\"48\"/>", matches: ["svg"]),
        .init(id: "hex", name: "Hex colors", description: rule("hex"),
                  symbol: "paintpalette", sample: "#007AFF", matches: ["hex"])
    ]

    /// Setup explains a filter to someone who sees it for the first time. Settings keeps the exact rule.
    private static let filterGuides = [
        "proxies": "Files saved as links to their originals.",
        "text": "Plain and formatted writing.",
        "link": "Web addresses you can open again.",
        "image": "Pictures and screenshots.",
        "code": "Source code, such as Swift or Python.",
        "data": "Structured data, such as JSON or tables.",
        "secret": "Protected copies hidden until you reveal them.",
        "personal": "Contact details and other personal information.",
        "file": "Documents and other files copied in Finder.",
        "color": "Color values copied from a design or text.",
        "video": "Movie clips and screen recordings.",
        "audio": "Songs, voice notes and other sound files.",
        "pinned": "Items you pinned to keep close at hand.",
        "recent": "Copies from the last 60 minutes.",
        "missing": "Files you need to restore, locate or reconnect.",
        "media": "Video and audio in one place.",
        "recordings": "Videos identified as screen recordings.",
        "lossless": "Audio in WAV, AIFF, FLAC or ALAC format.",
        "subtitles": "Subtitle files and text in SRT or WebVTT.",
        "transcript": "Speech divided by speaker or time.",
        "timestamps": "Time markers in captions or notes.",
        "screenshot": "Screen captures from a tool or watched folder.",
        "documents": "PDFs, slides, spreadsheets and written work.",
        "pdf": "PDF files and copied PDF content.",
        "word": "Documents from Word, Pages and similar apps.",
        "slides": "Slides from Keynote, PowerPoint or Impress.",
        "sheets": "Spreadsheet files and rows of table data.",
        "notes": "Writing from notes or chat apps.",
        "quotes": "Quoted passages and block quotes.",
        "todo": "Text with TODO or an unchecked task.",
        "markdown": "Formatted text with Markdown markers.",
        "prompt": "Prompts and text marked as instructions.",
        "response": "Replies from assistant apps you select.",
        "fences": "Code enclosed in Markdown fences.",
        "terminal": "Commands and output copied from a terminal.",
        "trace": "Error messages and stack traces.",
        "patch": "Lines added or removed in a code change.",
        "json": "JSON objects and lists.",
        "tables": "Rows separated by commas or tabs.",
        "yaml": "Settings written in YAML.",
        "xml": "Structured text with XML tags.",
        "svg": "Vector images and their SVG code.",
        "hex": "Colors written as hexadecimal values."
    ]

    static func guide(for item: SetupChoice, in library: SetupLibrary) -> String {
        library == .filters && !item.isCustom ? filterGuides[item.id] ?? item.description : item.description
    }

    private static let actions: [SetupChoice] = [
        .init(id: "terminal", name: "Restore terminal layout", description: "Rebuild line breaks in pasted console output.",
                  symbol: "terminal", sample: "One line of a long paragraph\nwith a soft wrap.", result: "One line of a long paragraph with a soft wrap."),
        .init(id: "color", name: "Color format…", description: "Review HEX, RGB, HSL, HSV or CMYK values.",
                  symbol: "paintpalette", sample: "#0A84FF", result: "rgb(10, 132, 255)"),
        .init(id: "trim", name: "Trim & collapse whitespace", description: "Trim edges and collapse runs of spaces.",
                  symbol: "text.alignleft", sample: "  two    words  ", result: "two words"),
        .init(id: "plain", name: "Strip rich text (plain text)", description: "Use just the unformatted text.",
                  symbol: "doc.text", sample: "Formatted text", result: "Formatted text"),
        .init(id: "quotes", name: "Smart → straight quotes", description: "Replace curly quotes with simple quotes.",
                  symbol: "text.alignleft", sample: "“Hello”", result: "\"Hello\""),
        .init(id: "pretty", name: "JSON pretty-print", description: "Indent valid JSON for reading.",
                  symbol: "curlybraces", sample: "{\"n\":1}", result: "{\n  \"n\": 1\n}"),
        .init(id: "minify", name: "JSON minify", description: "Remove optional whitespace from JSON.",
                  symbol: "curlybraces", sample: "{ \"n\": 1 }", result: "{\"n\":1}"),
        .init(id: "b64", name: "Base64 encode", description: "Encode UTF-8 text.",
                  symbol: "keyboard", sample: "Hello", result: "SGVsbG8="),
        .init(id: "unb64", name: "Base64 decode", description: "Decode a Base64 string to text.",
                  symbol: "keyboard", sample: "SGVsbG8=", result: "Hello"),
        .init(id: "url", name: "URL decode", description: "Read percent-encoded text.",
                  symbol: "link", sample: "Hello%20world", result: "Hello world"),
        .init(id: "fence", name: "Wrap as a code block", description: "Add a fenced Markdown block around a snippet.",
                  symbol: "chevron.left.forwardslash.chevron.right", sample: "let x = 1", result: "```\nlet x = 1\n```"),
        .init(id: "ansi", name: "Remove terminal colors", description: "Remove ANSI styling from console text.",
                  symbol: "terminal", sample: "Colored output", result: "Output without color codes"),
        .init(id: "prompt", name: "Prepare a prompt", description: "Separate instructions, context and expected output.",
                  symbol: "sparkle", sample: "  Summarize this  ", result: "Summarize this"),
        .init(id: "context", name: "Wrap as context", description: "Mark copied text clearly as reference material.",
                  symbol: "doc.text", sample: "Context", result: "<context>\nContext\n</context>"),
        .init(id: "extract", name: "Extract code blocks", description: "Keep the contents of fenced code blocks.",
                  symbol: "chevron.left.forwardslash.chevron.right", sample: "```\nlet x = 1\n```", result: "let x = 1"),
        .init(id: "cleanmd", name: "Markdown to plain text", description: "Remove heading and emphasis markers.",
                  symbol: "text.alignleft", sample: "**Text**", result: "Text"),
        .init(id: "unwrap", name: "Join wrapped lines", description: "Keep paragraph breaks and join soft wraps.",
                  symbol: "list.bullet", sample: "A short\nline.", result: "A short line."),
        .init(id: "hyphens", name: "Repair split words", description: "Rejoin words split at line-ending hyphens.",
                  symbol: "text.alignleft", sample: "pre-\nview", result: "preview"),
        .init(id: "bullets", name: "Make a bullet list", description: "Turn each nonempty line into a bullet.",
                  symbol: "list.bullet", sample: "Draft\nReview", result: "- Draft\n- Review"),
        .init(id: "quote", name: "Quote as Markdown", description: "Prefix each line with a quote marker.",
                  symbol: "text.alignleft", sample: "Design notes", result: "> Design notes"),
        .init(id: "linkmd", name: "Link as Markdown", description: "Wrap a URL with a readable link label.",
                  symbol: "link", sample: "https://example.org", result: "[example.org](https://example.org)"),
        .init(id: "cite", name: "Format citation", description: "Create a reference from a document name or URL.",
                  symbol: "doc.text", sample: "Release notes", result: "“Release notes”"),
        .init(id: "dedupe", name: "Remove duplicate lines", description: "Keep the first occurrence of each line.",
                  symbol: "list.bullet", sample: "red\nblue\nred", result: "red\nblue"),
        .init(id: "sort", name: "Sort lines", description: "Sort lines alphabetically.",
                  symbol: "list.bullet", sample: "Zinc\nAmber", result: "Amber\nZinc"),
        .init(id: "csv", name: "Table to CSV", description: "Convert tab-separated rows to comma-separated values.",
                  symbol: "tablecells", sample: "title\tcount", result: "title,count"),
        .init(id: "tablemd", name: "Table to Markdown", description: "Make a Markdown table with a header.",
                  symbol: "tablecells", sample: "A\tB\n1\t2", result: "| A | B |\n| --- | --- |\n| 1 | 2 |"),
        .init(id: "cssToken", name: "Make CSS variable", description: "Write a color token for a style sheet.",
                  symbol: "paintpalette", sample: "#0A84FF", result: "--color: #0A84FF;"),
        .init(id: "dimensions", name: "Image dimensions", description: "Turn the pixel dimensions into text.",
                  symbol: "photo", sample: "Lake.png", result: "1,920 × 1,080"),
        .init(id: "imageMd", name: "Image as Markdown", description: "Use a display name to create image markup.",
                  symbol: "photo", sample: "Lake.png", result: "![Lake](Lake.png)"),
        .init(id: "fileName", name: "File name only", description: "Use the base name without its folder path.",
                  symbol: "doc", sample: "Notes/Review.txt", result: "Review.txt"),
        .init(id: "mediaInfo", name: "Media summary", description: "Turn format, resolution and duration into text.",
                  symbol: "square.stack", sample: "Clip.mov", result: "1920 × 1080 · 24 fps"),
        .init(id: "duration", name: "Duration as timecode", description: "Return the duration as hours, minutes and seconds.",
                  symbol: "square.stack", sample: "65", result: "00:01:05"),
        .init(id: "frame", name: "Save frame as PNG…", description: "Choose a movie frame to save as a new image.",
                  symbol: "photo", sample: "Harbor cut.mp4", result: "Harbor frame.png"),
        .init(id: "timecode", name: "Timecode to seconds", description: "Convert the first timecode to decimal seconds.",
                  symbol: "clock", sample: "00:01:05", result: "65"),
        .init(id: "srt", name: "SRT to WebVTT", description: "Reformat SubRip captions for the web.",
                  symbol: "film", sample: "00:00:01,000 --> 00:00:02,500", result: "00:00:01.000 --> 00:00:02.500"),
        .init(id: "untimed", name: "Remove timestamps", description: "Keep transcript lines without cue numbers or times.",
                  symbol: "music.note", sample: "[00:02] Welcome", result: "Welcome"),
        .init(id: "cueList", name: "Create cue list", description: "Extract cue start times and titles.",
                  symbol: "music.note", sample: "00:02 Welcome", result: "00:02 · Welcome")
    ]

    public static func make(available: [Transform], custom: [SetupChoice] = []) -> SetupCatalog {
        let map = Dictionary(available.map { (key(for: $0.id), $0) }, uniquingKeysWith: { first, _ in first })
        let mediaOnly: Set<String> = ["dimensions", "mediaInfo", "frame"]
        let enabled = actions.filter { map[$0.id] != nil || mediaOnly.contains($0.id) }
        let customActions = available.compactMap { action -> SetupChoice? in
            let id = key(for: action.id)
            guard !actions.contains(where: { $0.id == id }) else { return nil }
            return .init(id: id, name: action.displayTitle, description: "Your saved transform",
                         symbol: "wand.and.stars", sample: "Run an example in Transforms", isCustom: true)
        }
        let valid = Set(enabled.map(\.id))
        let choices = suggestions.map {
            SetupActivity(choice: $0.choice, filters: $0.filters, transforms: $0.transforms.filter(valid.contains))
        }
        return SetupCatalog(basic: choices[0], activities: Array(choices.dropFirst()),
                            filters: filters + custom, transforms: enabled + customActions)
    }
}
#endif
