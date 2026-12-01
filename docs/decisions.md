# Decisions log

Prototype scope: PRD M0 (foundations) through M3 (rabbit holes and curiosity map), local-first, no backend.
Each entry: what was chosen, why.

- **Single app target, folders instead of Swift packages.** The PRD's six packages (5.1) add build plumbing without helping a prototype. Folders match the intended layers: `Core`, `AI`, `Vault`, `UI`, `App`. Split into packages before M4.
- **No third-party dependencies.** No supabase-swift, RevenueCat, Sentry, PostHog, swift-markdown or SwiftMath yet. Math blocks render as monospaced italic LaTeX source.
- **AI is called straight from the device** (`OpenRouterStreamer`), key stored in the Keychain via Settings. This breaks PRD 5.3 (key only on the server) and is for development only. The `LessonStreaming` protocol is the seam: swap in an `llm-proxy` client at M4. Prompt assembly (`PromptBuilder`) is client-side for now and moves into the Edge Function.
- **Offline demo writer** (`MockStreamer`) emits the real tagged stream so every feature works with no key. Settings shows "Demo mode" when no key is set.
- **Vault is one-way** (app to Markdown) and rebuilt per notebook, debounced 400 ms. Two-way edit sync (NSFilePresenter, hash compare, marker matching) is not done; the block marker comments are already written so it can be added.
- **Text selection menu replaced by a long-press block menu** ("Ask about this", "Explain simpler"). SwiftUI `Text` has no public hook for custom selection-menu items. A UITextView-backed renderer is the path if selection-level actions are required.
- **Mic button omitted from the chat pill**; the system keyboard already has dictation.
- **Edge swipe opens the sidebar only on the home screen and top-level pages.** On deeper pages the left edge belongs to the system back swipe. The sidebar button always works.
- **Zoom transition** uses subtopic chips as the source. Inline text links have no view to anchor a matched transition to.
- **Not built (outside prototype scope):** sign in, sync, paywall, sharing and remix, onboarding carousel, move and reorder in the sidebar, streaming per-word TextRenderer animation (new text uses blur-replace and fade), App Attest, telemetry.
- **Platforms:** project converted from the multiplatform template to iPhone and iPad only, deployment target iOS 26.0, Swift 6 language mode.
- **Debug launch flags** (`-LindyTopic`, `-LindyDeeper`, `-LindyJump`, `-LindyAsk`, `-LindySidebar`, `-LindyMap`, `-LindyChat`, `-LindyFresh`) exist in DEBUG builds only, for screenshot-driven checks.
