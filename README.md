# Lindy

Learn anything by following your curiosity. Chat with an AI while a living textbook page writes itself; every tangent can become its own subtopic page. Everything is saved as Markdown that Obsidian can open.

Prototype status and scope: see `docs/decisions.md`. Full spec: the Lindy PRD (v1).

## Run

1. Open `Lindyv1.xcodeproj` in Xcode 27, pick an iPhone simulator, Run.
2. With no key the app runs in **demo mode** (offline writer). Try "Why is the sky blue?", then tap an underlined term.
3. For real lessons: Settings > paste an OpenRouter key.

Notebook files appear in the app's Documents/Lindy folder (Files app > Lindy).

## Checks

    swiftc -parse-as-library tests/ParserCheck.swift Lindyv1/AI/BlockStreamParser.swift -o /tmp/pc && /tmp/pc
