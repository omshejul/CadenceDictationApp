# Cadence for macOS — Product Requirements Document

**Status:** Draft for implementation  
**Working title:** Cadence (final brand TBD)  
**Platform:** macOS 14.4+  
**Document owner:** Product / Engineering  
**Last updated:** 2026-08-28
**Release target:** Polished public beta followed by production GA  

> Cadence is an original, native macOS voice-writing product inspired by the category that Wispr Flow helped establish. It will not copy Wispr's name, proprietary code, artwork, copy, or distinctive branded assets.

## 1. Executive summary

Cadence lets a person hold a system-wide shortcut, speak naturally, and receive clean, context-appropriate text in whichever macOS app currently has focus. It removes filler words, false starts, and repetitions; applies punctuation and structure; recognizes personal vocabulary; adapts style to the destination app; and makes every AI edit inspectable and reversible.

The product should feel like an input method, not a transcription utility. It must be available instantly, stay out of the way, preserve the user's meaning, and never lose a completed thought because a target app rejects text insertion.

The initial product is a polished, near-feature-complete macOS release rather than an MVP. It includes system-wide push-to-talk and hands-free dictation, streaming feedback, automatic cleanup, robust text insertion, command-based rewriting, transforms, personalized styles, a dictionary, snippets, history, a scratchpad, usage insights, multilingual controls, and privacy controls.

## 2. Research snapshot

Research was conducted on 2026-07-20. The competitive baseline below is based primarily on current official product documentation; community reports are treated as directional signals, not statistically representative evidence.

### 2.1 Category baseline

Current Wispr Flow documentation describes a desktop product with two primary surfaces: a full Hub and a floating Flow Bar. The Hub includes history, dictionary, snippets, styles, scratchpad, and settings; the menu bar exposes quick actions such as paste-last-transcript, microphone, language, and shortcuts ([Wispr Flow navigation](https://docs.wisprflow.ai/articles/5096240724-navigating-the-wispr-flow-app-desktop-ios-and-android)).

Important parity expectations include:

- Push-to-talk and hands-free dictation with customizable global shortcuts ([hands-free dictation](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free), [shortcut behavior](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts)).
- App-aware formatting using the active app and nearby cursor context ([Context Awareness](https://docs.wisprflow.ai/articles/4678293671-feature-context-awareness)).
- Spoken snippets, custom vocabulary, and per-app-category writing styles ([snippets](https://docs.wisprflow.ai/articles/5784437944-create-and-use-snippets), [dictionary](https://docs.wisprflow.ai/articles/4052411709-teach-flow-your-words-with-the-dictionary), [styles](https://docs.wisprflow.ai/articles/2368263928-how-to-setup-flow-styles)).
- Voice commands and selection-based AI transforms ([Command Mode](https://docs.wisprflow.ai/articles/4816967992-how-to-use-command-mode), [Transforms](https://docs.wisprflow.ai/articles/8068950331-how-to-use-transforms-beta)).
- Language selection and automatic detection across a broad set of languages ([multiple languages](https://docs.wisprflow.ai/articles/3191899797-use-flow-with-multiple-languages)).
- Local history controls and independent controls for model training and cloud storage ([privacy controls](https://docs.wisprflow.ai/articles/4709791908-understanding-privacy-mode-and-cloud-sync), [history deletion](https://docs.wisprflow.ai/articles/4465314211-delete-transcripts-and-history-in-wispr-flow)).
- Keyboard navigation, screen-reader labels, visible focus, and reduced-motion behavior ([accessibility](https://docs.wisprflow.ai/articles/3941699399-keyboard-and-screen-reader-accessibility-in-wispr-flow)).

### 2.2 Customer pain signals and opportunities

Directional community feedback repeatedly highlights:

- Concern about sending personal dictation to a cloud service and a desire for clearer privacy behavior ([example discussion](https://www.reddit.com/r/macapps/comments/1uobt7v/os_enviouswispr_wispr_flow_but_free_opensource/)).
- Accuracy or latency regressions that make the product difficult to trust as a daily input method ([example discussion](https://www.reddit.com/r/WisprFlow/comments/1ufwwt9/is_wisprflow_still_having_problems_seems_like_my/)).
- Resource and battery usage concerns associated with non-native desktop implementations ([example discussion](https://www.reddit.com/r/ProductivityApps/comments/1owpzkr/warning_wispr_flow_is_a_clunky_electron_resource/)).
- Correct transcription followed by failed insertion into the destination app, especially after OS changes ([example discussion](https://www.reddit.com/r/appledevelopers/comments/1uyxxdw/wispr_flow_broke_after_the_macos_154_update_took/)).

Cadence will compete on trust and reliability rather than feature count alone: native efficiency, redundant insertion paths, no-content telemetry, explicit state feedback, and a recovery queue for every completed transcription.

### 2.3 OpenAI platform fit

OpenAI's current Realtime transcription API streams transcript deltas as audio arrives and returns a completed transcript when the application commits the audio turn. The official guidance recommends `gpt-live-transcribe` for low-latency microphone transcription and recommends validating it against representative microphones, accents, noise, domain vocabulary, and languages ([Realtime transcription guide](https://developers.openai.com/api/docs/guides/realtime-transcription)).

Cadence will use:

- `gpt-live-transcribe` for low-latency streaming text, then `gpt-transcribe` for the committed turn on the same Realtime connection. Cadence waits for each session-update acknowledgement before sending audio or committing, avoiding a second upload while preserving the completed final transcript.
- A configurable low-latency OpenAI text model for semantic-preserving cleanup and transforms.
- The user's own API key for the first production release (BYOK).
- A provider abstraction so model names and endpoint details can change without altering product behavior.

## 3. Product vision

**One sentence:** Speak anywhere on your Mac and get writing that sounds like you, with the speed of a keyboard and the safety of Undo.

### 3.1 Product principles

1. **Instant:** Input feedback starts immediately when the shortcut is pressed.
2. **Faithful:** Cleanup improves expression but does not invent, omit, or reinterpret facts.
3. **Invisible when idle:** The product occupies almost no attention until invoked.
4. **Never lose the thought:** A completed transcript remains recoverable even if insertion fails.
5. **Reversible:** Insertions and transforms behave as one undoable action whenever the destination app permits it.
6. **Private by design:** Content telemetry is off, secrets live in Keychain, and retention is understandable.
7. **Native:** UI, performance, accessibility, permissions, and system integration should feel built for macOS.

## 4. Goals and non-goals

### 4.1 Goals

- Make voice a dependable system-wide text input method on macOS.
- Produce clean text from conversational speech without changing meaning.
- Insert text successfully across the apps customers use most.
- Achieve a premium, original, accessible UI with low CPU, memory, and battery impact.
- Support personal vocabulary, reusable snippets, app-specific styles, and multilingual dictation.
- Make failures legible and recoverable without requiring technical knowledge.
- Establish an architecture suitable for signing, notarization, auto-update, and future paid distribution.

### 4.2 Non-goals for macOS GA

- Windows, iOS, Android, Linux, or browser extensions.
- A Wispr Flow-compatible account, migration, or API.
- Copying competitor visual identity, product copy, assets, or proprietary behavior pixel-for-pixel.
- Team administration, SSO, SCIM, enterprise policy management, billing, or shared libraries.
- A hosted shared OpenAI key. Commercial distribution must use BYOK or a later authenticated backend proxy.
- Meeting recording, system-audio capture, diarization, calendar agents, reminders, or task management.
- Full offline speech recognition in GA. The architecture should allow a local provider later.

## 5. Target customers

### 5.1 Primary persona: high-volume knowledge worker

Writes email, chat, documents, and AI prompts throughout the day. Values speed and tone but will abandon the product after a few lost or malformed dictations.

### 5.2 Secondary persona: developer or technical operator

Dictates prompts, issue descriptions, comments, documentation, and commit text. Needs accurate technical terms, symbol recognition, code-friendly formatting, and predictable behavior in IDEs and terminals.

### 5.3 Secondary persona: accessibility and ergonomic user

Uses voice to reduce typing because of fatigue, repetitive strain, mobility, or preference. Needs complete keyboard and VoiceOver support, low cognitive load, and reliable recovery.

## 6. Jobs to be done

- When I am writing anywhere on my Mac, let me speak a thought and insert a polished version without changing what I meant.
- When I switch from Slack to Mail or an IDE, adapt the formatting without making me change modes manually.
- When the model mishears a name or term, let me fix it once so future dictations improve.
- When I repeatedly enter an address, signature, link, or template, let me speak a short trigger.
- When text already exists, let me select it and speak how I want it changed.
- When insertion or the network fails, preserve my text and make recovery one click or one shortcut away.
- When I dictate sensitive information, make it obvious what leaves the device and what is retained.

## 7. Scope and prioritization

### 7.1 P0 — required for public beta

- Native menu-bar app and settings Hub.
- Guided onboarding for microphone, Accessibility, API key, and first dictation.
- Push-to-talk and hands-free dictation.
- Floating status capsule with idle, listening, processing, success, and failure states.
- Streaming transcript preview.
- Automatic cleanup with literal mode and adjustable intensity.
- Active-app detection and cursor-context formatting.
- Reliable multi-path text insertion and clipboard fallback.
- Cancel, undo guidance, paste-last, and recovery queue.
- Microphone and language selection.
- Dictionary and spoken snippets.
- Local transcript history, search, copy, retry, and delete.
- Keychain storage for API credentials.
- No-content telemetry and local retention controls.
- VoiceOver, keyboard navigation, high contrast, and Reduce Motion.

### 7.2 P1 — required for GA

- Per-category writing styles and custom cleanup instructions.
- Command Mode for selected text and inline generation.
- Preset and custom transforms with before/after diff.
- Scratchpad with multiple tabs and auto-save.
- Usage insights: words, time saved, estimated WPM, streak, and app mix.
- Dictionary suggestions based on repeated corrections, requiring confirmation.
- Snippet import/export and collision validation.
- App-specific insertion adapters and compatibility matrix.
- Launch at login, update channel, diagnostics export, and reset/repair tools.
- Universal binary, hardened runtime, signing, notarization, and update mechanism.

### 7.3 P2 — post-GA candidates

- Optional fully local transcription and cleanup.
- Encrypted device-to-device sync.
- Team dictionaries and snippets.
- Meeting capture and notes.
- File transcription.
- Custom modes and programmable workflows.
- Calendar and reminder read/write integrations.

## 8. Core experience

### 8.1 First-run onboarding

The onboarding should finish in under three minutes for a customer who has an API key.

1. **Welcome:** concise value proposition and 20-second interactive preview.
2. **Microphone:** explain why access is needed, request permission only after the customer clicks Continue, show live input level, and allow device selection.
3. **Accessibility:** explain that permission is used to read limited cursor context and insert text. Deep-link to System Settings and verify status live.
4. **OpenAI key:** provide a secure paste field where each customer supplies their own key. Validate it with a minimal request, store it in that customer's macOS Keychain, clear the paste field's transient value, and expose Replace and Remove actions in Settings. The key is never included in Cadence sync, history, analytics, or diagnostics. Internal debug builds may instead use the developer's process-level `OPENAI_API_KEY` without showing it in the UI.
5. **Shortcut:** default to hold `Fn` for push-to-talk and `Fn+Space` for hands-free when available; detect conflicts and offer an alternative.
6. **Practice:** customer dictates into a real text field, sees cleanup, and can compare raw versus cleaned text.
7. **Ready:** present three discoverable actions: dictate anywhere, paste last transcript, and open history.

Permission denial must not dead-end onboarding. Each permission screen provides a plain-language explanation, current status, Open Settings action, Retry, and a limited-mode path where possible.

### 8.2 Push-to-talk flow

1. Customer focuses an editable field.
2. Customer presses and holds the configured shortcut.
3. Within 120 ms, the floating capsule enters Listening and shows an audio-reactive waveform.
4. Audio streams to transcription while partial text appears in the expanded capsule.
5. Customer releases the shortcut.
6. Cadence finalizes transcription, applies cleanup and destination-aware formatting, then inserts the text.
7. Capsule briefly confirms insertion and collapses.

If no editable target exists, the final text is placed on the clipboard and shown in a recoverable notification with Copy and Open Scratchpad actions.

### 8.3 Hands-free flow

- Toggle using the dedicated shortcut or a double-tap of push-to-talk.
- Remain active until toggled off, Escape is pressed, the maximum session duration is reached, the microphone disappears, or a fatal error occurs.
- Show a persistent but unobtrusive recording indication at all times.
- Insert on manually confirmed pauses or on stop, based on user preference.
- Warn at 19 minutes and stop at 20 minutes for the initial release.

### 8.4 Automatic cleanup

Cleanup runs after final transcription and before insertion. The pipeline is:

1. Normalize transcription encoding and whitespace.
2. Protect recognized dictionary terms, URLs, code tokens, and snippet candidates.
3. Remove filler words, repeated fragments, and clearly abandoned false starts.
4. Add punctuation, capitalization, paragraph breaks, and list structure.
5. Apply selected style and limited active-app context.
6. Expand snippets and apply exact dictionary replacements.
7. Format the boundary against nearby text: casing, leading/trailing spaces, and punctuation.
8. Run semantic-preservation checks before insertion.

Cleanup modes:

- **Literal:** punctuation and casing only.
- **Balanced (default):** remove disfluencies and lightly restructure while preserving voice.
- **Polished:** improve clarity and organization without introducing facts.

The cleanup system must:

- Preserve names, numbers, dates, URLs, code, quoted speech, negation, uncertainty, and intent.
- Never fabricate an answer or silently complete an unfinished thought.
- Avoid changing technical identifiers unless a dictionary rule explicitly maps them.
- Return the raw transcript if cleanup fails, times out, or fails validation.
- Record raw and cleaned text locally only when history retention permits.

### 8.5 Context awareness

Cadence may inspect only the minimum context needed:

- Active application bundle ID and localized name.
- Browser domain when available through accessibility metadata.
- Editable control role and whether it is a secure field.
- Up to 500 characters before and 200 characters after the selection/cursor.
- Selected text for Command Mode or transforms.
- Window title only when enabled, with obvious disclosure.

App categories:

- Personal messaging.
- Work messaging.
- Email.
- Long-form writing.
- AI chat/prompting.
- Code and terminal.
- Other.

Context awareness is disabled in password, secure, financial, and explicitly excluded applications. Customers can disable it globally or per app.

### 8.6 Text insertion and recovery

Insertion reliability is a defining requirement. Cadence uses a strategy chain:

1. Set selected text through the macOS Accessibility API when supported.
2. Use a verified keyboard-paste operation with the current clipboard snapshot.
3. Restore the previous clipboard after insertion when it is safe to do so.
4. If both paths fail, retain the result in the recovery queue, copy it to the clipboard, and display an actionable notification.

Requirements:

- Revalidate the focused element immediately before insertion.
- Do not insert into a different field if focus changed during processing; ask the customer to confirm or copy instead.
- Treat the insertion as one undoable action where the target app allows it.
- Never replace selected content unless the user initiated Command Mode or a transform.
- Detect whether insertion succeeded using accessible value changes where possible.
- Maintain app-specific adapters and feature flags so a broken strategy can be disabled remotely in a later backend-enabled release or locally through configuration.
- Preserve the last 20 completed but unconfirmed insertions in an encrypted recovery queue for up to 24 hours, subject to retention settings.

### 8.7 Command Mode

Command Mode is invoked with its own hold shortcut.

- With selected text, the spoken command transforms and replaces that selection.
- Without selected text, it generates an inline answer or draft.
- The floating UI shows the interpreted instruction before destructive replacement when confidence is low.
- Selection transforms support Cancel and a diff view.
- Maximum initial selection: 10,000 characters.
- Transform results must be one-step undoable where supported.
- Changes to persistent settings proposed by voice always require explicit confirmation.

Built-in examples:

- “Make this shorter.”
- “Turn this into bullets.”
- “Make this warmer but still professional.”
- “Translate this to Hindi.”
- “Fix the grammar but keep my wording.”

### 8.8 Transforms

Default transforms:

- Polish.
- Concise.
- Friendly.
- Professional.
- Turn into bullets.
- Prompt engineer.
- Translate.

Customers can create up to eight custom transforms with a name, instruction, optional shortcut, and app allowlist. The diff viewer highlights additions, removals, and modified lines and supports Accept, Copy, Retry, and Revert.

### 8.9 Dictionary

- Add a spoken or commonly misheard form and its desired output.
- Search, sort, edit, delete, enable/disable, import, and export entries.
- Matching is case-insensitive; output casing follows the stored replacement unless a casing option is selected.
- Detect collisions with snippets and explain the conflict before saving.
- Suggest additions only after repeated corrections and never auto-save them.
- Support up to 10,000 local entries without degraded activation latency.

### 8.10 Snippets

- A spoken trigger expands into up to 4,000 characters.
- Triggers match whole phrases, case-insensitively.
- Expansion preserves exact whitespace and line breaks.
- Support variables: `{date}`, `{time}`, `{clipboard}`, and `{cursor}`.
- Preview expansion before saving.
- Search, sort, duplicate, enable/disable, import, and export.
- Require confirmation before inserting a snippet containing a secret-like value for the first time in a new app category.

### 8.11 History and recovery

History groups dictations by day and includes:

- Cleaned text, with optional raw transcript.
- Timestamp, duration, language, destination app, and status.
- Word count and measured end-to-insert latency.
- Copy, paste again, retry cleanup, open diff, add term to dictionary, create snippet, and delete.

History search is entirely local. Audio is not retained by default. When recovery recording is enabled, encrypted temporary audio is deleted immediately after a confirmed final transcript or after the configured expiry.

Retention choices:

- Keep locally until deleted (default for text only).
- Delete after 24 hours.
- Never keep history.

Changing to a stricter policy explains what will be deleted and requires confirmation.

### 8.12 Scratchpad

- Quick global shortcut opens a lightweight floating writing surface.
- Multiple named tabs with plain text and Markdown-friendly formatting.
- Type or dictate directly.
- Auto-save locally after every edit with crash recovery.
- Search, duplicate, export, copy, and delete.
- No cloud sync in the first release.

### 8.13 Usage insights

Show value without becoming gamified or invasive:

- Words dictated today, this week, and all time.
- Estimated time saved, with the formula disclosed.
- Average dictated WPM.
- Dictation days and optional streak.
- Most-used app categories, never document titles or content.
- Cleanup actions by category: filler removal, repetition removal, formatting, dictionary, and snippets.

All analytics derive locally. Product telemetry sends only opted-in, content-free aggregate events.

## 9. UX and visual design requirements

### 9.1 Design direction

The visual language should be quiet, precise, and warm. It should feel like a first-party macOS utility with a distinct identity, not a browser app or a copy of a competitor.

- Use native materials, vibrancy, typography, menus, keyboard behavior, and window conventions.
- Default to neutral graphite surfaces with one warm spectral accent that responds subtly to voice energy.
- Prefer spatial continuity over modal dialogs.
- Use plain language and show the next recovery action in every error state.
- Avoid decorative dashboards, excessive gradients, and continuous idle animation.

### 9.2 Floating capsule

Placement defaults to bottom-center of the active display, 24 points above the safe edge. Customers can drag it to another edge; position persists per display arrangement.

States:

| State | Visual treatment | Primary behavior |
|---|---|---|
| Idle | Small, low-contrast capsule | Click opens quick menu |
| Armed | Accent ring and shortcut hint | Waiting for audio device |
| Listening | Live waveform and elapsed time | Stream partial transcript |
| Hands-free | Persistent recording mark | Tap stops and processes |
| Processing | Calm progress sweep | Escape cancels if safe |
| Inserted | Brief check and word count | Collapse after 700 ms |
| Needs action | Amber status and action | Copy, Retry, or Fix permission |
| Error | Red semantic icon, no alarming motion | Preserve transcript and explain recovery |

The capsule expands only when information or action is useful. It never steals keyboard focus from the destination app.

### 9.3 Hub information architecture

Sidebar:

1. Home
2. History
3. Scratchpad
4. Dictionary
5. Snippets
6. Styles
7. Transforms
8. Insights
9. Settings

Settings groups:

- General: launch, menu bar, floating capsule, sounds.
- Dictation: shortcut, hands-free, microphone, language, cleanup.
- Personalization: styles, context awareness, excluded apps.
- Shortcuts: all actions with conflict detection.
- Data & Privacy: retention, API key, context scope, analytics.
- Advanced: provider, latency/accuracy setting, diagnostics, reset.

### 9.4 Motion and sound

- State transitions: 120–220 ms, interruptible.
- Success confirmation: no more than 700 ms.
- Waveform must remain smooth at 60 Hz without coupling UI rendering to the realtime audio thread.
- Respect Reduce Motion by replacing scale/morph effects with crossfades.
- Sounds are short, distinct, independently toggleable, and obey system output routing.
- Visual status is always sufficient; sound is never the only state cue.

### 9.5 Accessibility

- Full VoiceOver labels, values, actions, and state announcements.
- Complete keyboard navigation and visible focus rings.
- Text meets WCAG AA contrast; critical icons never rely on color alone.
- Dynamic Type-equivalent scaling within practical macOS layout limits.
- Reduce Motion, Increase Contrast, and Reduce Transparency support.
- Dictation remains operable without using a mouse.
- Do not intercept standard assistive-technology shortcuts.

## 10. Functional requirements

| ID | Requirement | Priority | Acceptance summary |
|---|---|---:|---|
| FR-001 | System-wide push-to-talk | P0 | Starts/stops from supported apps without focusing Cadence |
| FR-002 | Hands-free dictation | P0 | Toggle, visible recording state, 20-minute cap, safe cancellation |
| FR-003 | Streaming transcription | P0 | Partial deltas render and reconcile to final text without duplication |
| FR-004 | Automatic cleanup | P0 | Three modes; preserves semantic-critical entities and falls back to raw |
| FR-005 | Destination context | P0 | App category and bounded nearby text influence formatting; secure fields blocked |
| FR-006 | Resilient insertion | P0 | Accessibility, paste, and clipboard-recovery chain; focus-change protection |
| FR-007 | Recovery queue | P0 | Every completed unconfirmed insertion can be copied or retried |
| FR-008 | Configurable shortcuts | P0 | Detects OS/app conflicts and prevents ambiguous bindings |
| FR-009 | Floating capsule | P0 | Never steals focus; exposes every dictation state accessibly |
| FR-010 | Credential management | P0 | Validated key stored in Keychain; never persisted in logs or preferences |
| FR-011 | Dictionary | P0 | CRUD, search, enable/disable, collision detection, 10k entries |
| FR-012 | Snippets | P0 | Whole-phrase spoken triggers, variables, import/export, collision detection |
| FR-013 | Local history | P0 | Search, copy, retry, delete, configurable retention |
| FR-014 | Multilingual controls | P0 | Explicit language and auto-detect; clear accuracy guidance |
| FR-015 | Command Mode | P1 | Selected-text transform and cursor generation with safe replacement |
| FR-016 | Transforms and diff | P1 | Presets/custom transforms, shortcut support, accept/revert workflow |
| FR-017 | Styles | P1 | Category defaults plus per-app override and custom instructions |
| FR-018 | Scratchpad | P1 | Multi-tab local editor, auto-save, search, export, crash recovery |
| FR-019 | Insights | P1 | Local, content-free usage statistics with disclosed formulas |
| FR-020 | Diagnostics | P1 | Export redacted logs and compatibility data without transcript content |
| FR-021 | Updates | P1 | Signed update verification, stable/beta channel, rollback-safe migration |

## 11. Non-functional requirements

### 11.1 Performance budgets

- Shortcut-to-visible-listening feedback: p50 < 80 ms; p95 < 120 ms.
- First transcript delta under healthy network: p50 < 650 ms; p95 < 1,200 ms.
- Final-audio-to-insertion for a 5–30 second English dictation: p50 < 1,200 ms; p95 < 2,500 ms.
- Idle CPU: < 1% average on Apple Silicon.
- Active non-model UI CPU overhead: < 8% average, excluding system audio capture and network encoding.
- Idle memory: < 100 MB; active target: < 220 MB.
- Hub cold open: < 500 ms on an M1 Mac.
- Floating UI: 60 fps on supported hardware.

### 11.2 Reliability targets

- Crash-free sessions: ≥ 99.9%.
- Confirmed text insertion success: ≥ 99.5% across the supported-app test matrix.
- Completed transcription recoverability: 100% unless the user selected never-retain and the process terminates before completion.
- No duplicate insertion from retry, delayed completion, or reconnection.
- Network reconnection with exponential backoff and explicit offline state.

### 11.3 Compatibility matrix

Every release candidate must test at minimum:

- Apple Notes, Mail, Messages, Pages, TextEdit, and Safari.
- Chrome and Firefox web text fields.
- Slack, Discord, Microsoft Teams, and Notion.
- Google Docs, Gmail, and common content-editable editors.
- VS Code, Cursor, Xcode, Terminal, and iTerm2.
- Microsoft Word and Outlook where installed.
- Single- and multi-display setups, Spaces, full-screen apps, and Stage Manager.
- Built-in, Bluetooth, USB, and display microphones.
- Apple Silicon; Intel is not required for the first GA.

### 11.4 Quality evaluation

Maintain a consented, de-identified internal evaluation set covering:

- Quiet and noisy environments.
- Built-in, headset, and Bluetooth microphones.
- Accents represented in the target customer base.
- Short commands, long paragraphs, false starts, self-corrections, and whisper-level speech.
- Names, emails, dates, numbers, currencies, URLs, product names, and technical identifiers.
- All supported launch languages.

Track:

- Word error rate for raw transcription.
- Semantic error rate after cleanup.
- Critical-entity preservation rate.
- Empty, truncated, duplicated, or delayed transcripts.
- End-to-end latency by stage.
- Insertion success by application and strategy.

## 12. Technical architecture

### 12.1 Client stack

- Swift 6 with strict concurrency checks.
- SwiftUI for the Hub and settings; AppKit where window, menu-bar, focus, and floating-panel control require it.
- `NSPanel` configured as a non-activating panel for the floating capsule.
- `AVAudioEngine` for microphone capture and metering.
- Core Graphics event taps for approved global-shortcut handling, with secure-input detection.
- macOS Accessibility (`AXUIElement`) for focused-element inspection, selection access, and primary insertion.
- `NSPasteboard` plus synthesized paste as the fallback insertion strategy.
- `URLSessionWebSocketTask` for the Realtime transcription connection.
- SQLite-backed local persistence with explicit migrations; large blobs and temporary audio stored separately.
- Security framework / Keychain Services for API keys and local encryption keys.

Apple documents `AXUIElement` as the API through which assistive applications communicate with and control accessible macOS UI elements ([Apple AXUIElement documentation](https://developer.apple.com/documentation/applicationservices/axuielement_h)). Apple recommends Keychain Services for small secrets stored in an encrypted database ([Apple Keychain Services](https://developer.apple.com/documentation/security/keychain-services)).

### 12.2 Module boundaries

- **AppShell:** lifecycle, menu bar, windows, deep links, launch at login.
- **PermissionCenter:** microphone, Accessibility, notifications, and diagnostics.
- **ShortcutEngine:** global shortcuts, conflict detection, secure-input behavior.
- **AudioEngine:** capture, device changes, resampling, metering, buffering.
- **TranscriptionProvider:** streaming provider protocol and OpenAI implementation.
- **CleanupEngine:** prompts, protected tokens, styles, semantic checks, fallbacks.
- **ContextEngine:** active app, field role, selection, bounded nearby text, exclusions.
- **InsertionEngine:** strategy selection, clipboard preservation, verification, recovery.
- **PersonalizationStore:** dictionary, snippets, styles, transforms.
- **HistoryStore:** encrypted persistence, retention, search, migrations.
- **Telemetry:** content-free performance, error, and product events.
- **UIFoundation:** design tokens, capsule, notifications, accessibility helpers.

### 12.3 Data flow

```mermaid
flowchart LR
    A["Global shortcut"] --> B["Capture microphone audio"]
    B --> C["OpenAI Realtime transcription"]
    C --> D["Partial transcript UI"]
    C --> E["Committed final transcript"]
    E --> F["Dictionary and protected tokens"]
    F --> G["Semantic-preserving cleanup"]
    G --> H["App-aware boundary formatting"]
    H --> I{"Focused target unchanged?"}
    I -->|Yes| J["Accessibility insertion"]
    J -->|Unsupported| K["Paste fallback"]
    I -->|No| L["Recovery queue"]
    K -->|Failure| L
    J -->|Confirmed| M["History and local metrics"]
    K -->|Confirmed| M
```

### 12.4 Model and prompt strategy

- Keep provider model identifiers in remotely overridable local configuration, not scattered through UI code.
- Treat raw transcription and cleanup as separate stages so either can be benchmarked or replaced.
- Use explicit prompt contracts: preserve meaning and critical entities, return only transformed text, and do not answer the content.
- Protect dictionary values, snippets, code tokens, URLs, emails, numbers, and quoted text before cleanup.
- Apply deterministic post-processing for whitespace and cursor boundaries.
- Run automatic regression fixtures for every prompt change.
- Never send more cursor context than the configured bound.

### 12.5 API-key behavior

- Local development and automated tests are authorized to use the developer's `OPENAI_API_KEY` from `.zshenv`.
- Development tooling may copy the key into a process environment or an untracked local Xcode scheme for execution, but never into source-controlled files, shared schemes, app resources, build artifacts, shell output, or logs.
- A Finder-launched macOS app must not assume `.zshenv` is inherited; shell-key discovery is strictly a development convenience.
- Production builds always ask each user to paste their own OpenAI API key and store it as an app-scoped generic password in that user's macOS Keychain.
- The key field uses secure text entry, supports Paste, Show/Hide, Validate, Replace, and Remove, and never reveals the complete saved value after storage.
- Removing or replacing a key cancels active API sessions and clears any in-memory copies before the next request.
- The key is redacted from diagnostics, crash metadata, memory dumps under app control, and UI snapshots.
- Do not ship a developer key in the app bundle, build settings, source, fixtures, or update feed.

## 13. Data model

Core local entities:

- `DictationSession`: ID, timestamps, state, duration, language, app category, bundle ID, raw text, final text, insertion strategy, error code, latency metrics.
- `RecoveryItem`: session ID, final text, encrypted temporary audio reference if enabled, expiry, retry count.
- `DictionaryEntry`: spoken form, output, casing policy, enabled, created/updated timestamps.
- `Snippet`: trigger, expansion, variables, sensitivity flag, enabled, timestamps.
- `StyleProfile`: category, tone, punctuation preference, custom instructions.
- `Transform`: name, instruction, shortcut, app allowlist, enabled.
- `ScratchpadDocument`: title, content, order, timestamps.
- `AppPreference`: bundle ID, category override, context enabled, preferred cleanup mode, insertion strategy override.
- `UsageAggregate`: date bucket, words, duration, latency, correction categories, app category.

Content columns are excluded entirely when Never keep history is enabled. Retention enforcement runs at startup, after each completed session, and on settings change.

## 14. Privacy, security, and safety

### 14.1 Customer promises

- Dictation content is never used for Cadence analytics.
- No audio is retained after successful transcription by default.
- API credentials remain in Keychain and are never synced by Cadence.
- Customers can see and control what context is read.
- Customers can exclude apps and disable context awareness globally.
- Secure text fields are never read, transcribed into, or included in context.
- “Delete” means removal from the local database and associated temporary files.

### 14.2 Telemetry

Allowed only with opt-in:

- App version, macOS version, hardware class.
- Feature invocation counts.
- Latency buckets and non-content error codes.
- Destination app category; raw bundle ID only when necessary for compatibility diagnostics and explicitly enabled.
- Insertion strategy and verified success/failure.

Never collect:

- Audio, transcripts, selected text, nearby text, clipboard content, snippet expansion, dictionary values, scratchpad text, API keys, window titles, filenames, URLs, or contacts.

### 14.3 Threat and failure cases

- Clipboard changed by another app during fallback insertion.
- Focus changes between capture and insertion.
- Malicious text in the active field attempts prompt injection.
- Model returns explanation, markdown fencing, or content not grounded in speech.
- Network disconnect occurs after audio capture but before final transcript.
- Duplicate WebSocket completion events arrive out of order.
- Accessibility API hangs or target app is unresponsive.
- Shortcut fires while Secure Keyboard Entry is active.
- Local database or migration fails.

Mitigations include focus snapshots, clipboard change counts, strict cleanup delimiters, bounded context treated as untrusted data, timeouts, idempotent session IDs, encrypted recovery, and safe-mode startup.

## 15. Analytics and success metrics

### 15.1 North-star metric

**Confirmed inserted words per weekly active customer.**

This measures delivered value and excludes transcripts that never reached a destination or recovery action.

### 15.2 Supporting metrics

- Activation: customer completes first successful external-app insertion.
- Time to first successful dictation.
- Dictation sessions per active day.
- Seven- and 30-day retained dictators.
- Median dictated words per session.
- Insert success and recovery-use rates.
- Undo within 30 seconds of insertion as a cleanup-quality warning signal; no content is collected.
- Cleanup retry and literal-mode fallback rates.
- Dictionary/snippet adoption.
- Crash-free and error-free sessions.
- p50/p95 activation, first-delta, finalization, cleanup, and insertion latency.

## 16. Error experience

Every error must answer three questions: what happened, whether the words are safe, and what the customer can do next.

| Failure | User message | Recovery |
|---|---|---|
| No microphone permission | “Cadence can’t hear you yet.” | Open System Settings / Retry |
| Accessibility missing | “Your words are ready, but Cadence can’t type here.” | Copy / Open Settings |
| No editable target | “Your words are ready to paste.” | Copy / Scratchpad |
| Network unavailable | “You’re offline. Audio is held securely for retry.” | Retry / Delete |
| Invalid API key | “OpenAI rejected this API key.” | Update key / Copy raw if available |
| Cleanup timeout | “Cleanup took too long, so the faithful transcript was inserted.” | View / Retry cleanup |
| Focus changed | “The text field changed while Cadence was processing.” | Insert here / Copy / Cancel |
| Insertion unconfirmed | “Your words are safe, but this app may have rejected them.” | Paste / Copy / Report compatibility |

Errors use stable, redacted diagnostic codes that customers can include in support reports.

## 17. Release plan

### Phase 0 — technical foundations

- App shell, signing setup, design system, permissions, global shortcuts.
- Audio capture and OpenAI Realtime spike.
- Accessibility context and insertion matrix spike.
- Keychain and persistence foundations.
- Automated secret scanning and redacted logging.

**Exit:** One internal build can dictate into the top ten apps with recovery on failure.

### Phase 1 — core alpha

- Push-to-talk, hands-free, capsule states, partial transcript.
- Cleanup modes, history, recovery queue, language and microphone selection.
- First-run onboarding and diagnostics.

**Exit:** Team uses Cadence as the default dictation tool for five consecutive working days with no lost completed transcript.

### Phase 2 — product-complete beta

- Dictionary, snippets, styles, Command Mode, transforms, diff, scratchpad, insights.
- Full app adapters, accessibility pass, performance tuning, retention controls.
- External beta distribution and compatibility reporting.

**Exit:** Meets latency, insertion, accessibility, and crash-free beta thresholds.

### Phase 3 — GA hardening

- Universal release packaging, notarization, update feed, migration and rollback tests.
- Privacy review, threat-model review, support playbooks, and launch documentation.
- Final naming, identity, icon, website, licensing, and commercial terms.

**Exit:** All P0/P1 acceptance criteria pass; no open severity-0/1 defects.

## 18. Definition of done and acceptance gates

The product is ready for GA when:

- All P0 and P1 requirements are implemented and documented.
- A customer can install, grant permissions, configure a key, and complete a first dictation without developer help.
- The supported-app matrix meets the 99.5% confirmed insertion target across automated and manual runs.
- No test containing names, numbers, dates, negation, uncertainty, URLs, or code identifiers shows an unflagged semantic change from cleanup.
- Every completed transcription is inserted, copied, or visible in recovery.
- Permissions and API-key failure paths have been tested from clean macOS accounts.
- VoiceOver, keyboard-only operation, Reduce Motion, contrast, and focus behavior pass review.
- Idle/active CPU and memory budgets pass on baseline hardware.
- Secrets do not appear in the bundle, repository, logs, diagnostics, crash reports, or analytics.
- Database migrations, retention deletion, update signing, and rollback behavior pass destructive-test fixtures.
- The app is signed, notarized, and verified on a clean Mac.

## 19. Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Accessibility behavior varies by app | Failed or misplaced text | Adapter matrix, strategy chain, focus validation, clipboard recovery |
| Cloud latency or outage | Broken feeling and lost momentum | Partial feedback, timeouts, raw fallback, encrypted retry queue, future local provider |
| Cleanup changes meaning | Loss of trust | Protected entities, constrained prompts, semantic evals, visible diff/history, literal fallback |
| API model changes | Behavior or availability regression | Provider abstraction, pinned configuration, eval-gated upgrades |
| BYOK onboarding friction | Lower activation | Inline key validation, Keychain storage, precise help, future backend option |
| Privacy concern | Adoption and retention loss | Data map in-product, no-content telemetry, local retention, app exclusions |
| Shortcut conflicts / Secure Input | Invocation failure | Conflict detection, alternate shortcuts, visible diagnosis, menu-bar activation |
| Native UI scope expands schedule | Delayed release | Reusable UI foundation and strict P0/P1 gates; defer adjacent products |

## 20. Open product decisions

These do not block technical foundation work but must be resolved before external beta:

1. Final product name, visual identity, and icon.
2. BYOK-only launch versus an authenticated Cadence backend with bundled usage.
3. Pricing and whether a free usage tier exists.
4. Exact launch-language list after accuracy evaluation.
5. Whether Intel Macs are supported after performance measurement.
6. Whether recovery audio is opt-in or disabled entirely for GA.
7. Distribution through direct download only or also the Mac App Store; Accessibility-driven insertion may make direct distribution the primary route.

## 21. Source index

### Primary sources

- [Wispr Flow desktop navigation](https://docs.wisprflow.ai/articles/5096240724-navigating-the-wispr-flow-app-desktop-ios-and-android)
- [Wispr Flow hands-free behavior](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free)
- [Wispr Flow shortcuts](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts)
- [Wispr Flow Context Awareness](https://docs.wisprflow.ai/articles/4678293671-feature-context-awareness)
- [Wispr Flow Command Mode](https://docs.wisprflow.ai/articles/4816967992-how-to-use-command-mode)
- [Wispr Flow Transforms](https://docs.wisprflow.ai/articles/8068950331-how-to-use-transforms-beta)
- [Wispr Flow snippets](https://docs.wisprflow.ai/articles/5784437944-create-and-use-snippets)
- [Wispr Flow styles](https://docs.wisprflow.ai/articles/2368263928-how-to-setup-flow-styles)
- [Wispr Flow languages](https://docs.wisprflow.ai/articles/3191899797-use-flow-with-multiple-languages)
- [Wispr Flow privacy controls](https://docs.wisprflow.ai/articles/4709791908-understanding-privacy-mode-and-cloud-sync)
- [Wispr Flow accessibility](https://docs.wisprflow.ai/articles/3941699399-keyboard-and-screen-reader-accessibility-in-wispr-flow)
- [OpenAI Realtime transcription](https://developers.openai.com/api/docs/guides/realtime-transcription)
- [Apple AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement_h)
- [Apple Keychain Services](https://developer.apple.com/documentation/security/keychain-services)

### Directional community evidence

- [Privacy and local-processing discussion](https://www.reddit.com/r/macapps/comments/1uobt7v/os_enviouswispr_wispr_flow_but_free_opensource/)
- [Accuracy and latency regression discussion](https://www.reddit.com/r/WisprFlow/comments/1ufwwt9/is_wisprflow_still_having_problems_seems_like_my/)
- [Resource usage discussion](https://www.reddit.com/r/ProductivityApps/comments/1owpzkr/warning_wispr_flow_is_a_clunky_electron_resource/)
- [Insertion reliability discussion](https://www.reddit.com/r/appledevelopers/comments/1uyxxdw/wispr_flow_broke_after_the_macos_154_update_took/)
