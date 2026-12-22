# 07 — Data, settings, AI assistant

Persistence and settings: delivered with connections (phase 1) and preferences (phase 5). AI assistant (§5): later feature, not scheduled.

## 1. Principles

- Everything stays on the machine: no account, no server, no telemetry. Only network traffic: the broker and, if enabled, the assistant provider (§5).
- One JSON file per kind of data, in the MQTT Exploder user data folder:
  - macOS: the app's "Application Support" folder (inside its container, the app being sandboxed);
  - Windows: the user's roaming application data folder, subfolder "MQTT Exploder".
- Each file carries a format version. Unknown field: ignored; missing field: default.
- **Atomic write:** temp file then rename; never a half-written file.
- **Unreadable file:** renamed with a date suffix (backup copy), defaults restored, notification "Some saved data could not be read. A backup copy was kept." with action "Show in folder".
- Read in full at launch, before first paint; writes batched (at most one per 500 ms per file) and flushed on quit.

## 2. Saved data

| Data | Content | Written |
|---|---|---|
| Connection profiles | profile list ([connections](02-connections.md)): fields, subscriptions, certificates (file content, not path), secrets; id of the last used profile | on each valid change, no save button; create, duplicate, delete included |
| Settings | values of §3 | on each change |
| Layout | window position and size; side pane width and open state; composer height and collapsed state; debug panel height and tab; charts panel height and state | at the end of each drag or toggle |
| Per-connection view state | by profile id: ordered chart list with parameters ([charts §1](06-charts.md)), unset parameters omitted | on each list change; deleted with the profile |

**Secrets** (password, client private key, assistant API key):
- while the app is unsigned, they stay in the profiles file (API key: settings file), created readable and writable by the user only;
- once signed (phase 5), they live in the system keychain (macOS Keychain, Windows Credential Manager), per profile and field; migrated automatically on the first signed launch, then deleted from the files;
- a secret never appears in the activity log, the debug panel or a notification.

**First launch:** default profile `test.mosquitto.org` selected ([connections](02-connections.md)), default settings, 1024 × 720 window, centred.

**Never saved:** messages, tree, histories, counters, tree filter, expanded nodes, value card format, composer recent payloads (session only), pause, assistant conversations.

**User files:** saving a payload or exporting history ([details](04-details.md)) and loading a payload from a file ([publish](05-publish.md)) use the system dialogs. Cancel produces no message.

## 3. Settings

Preferences window (⌘, / Ctrl+,): [interface §9](01-interface.md). Labels verbatim, applied immediately.

| Section | Setting | Values | Default |
|---|---|---|---|
| "Appearance" | "Theme" | "System", "Light", "Dark" | "System" |
| "Appearance" | "Time format" | "System" or a locale (each entry shows the current time in that format) | "System" |
| "Topic tree" | "Row density" | "Compact" 22 px, "Default" 26 px, "Touch" 44 px | "Default"; "Touch" on touch devices |
| "Topic tree" | "Topic order" | "Arrival", "A–Z", "Most messages", "Most subtopics" | "Arrival" |
| "Topic tree" | "Show activity" | switch; tooltip "Show a dot when a topic receives a message" | on |
| "Topic tree" | "Select on hover" | switch | off |
| "Details" | "Default value view" | "Value", "Diff" | "Value" |
| "AI assistant" (§5) | "Enable assistant", "Provider", "Model", "API key" | see §5.2 | off |

- "Time format" drives every timestamp: tree, details, history, charts, log. Times stay in tabular figures.
- "Topic order": "Arrival" = first-appearance order; "A–Z" locale-aware, numbers compared by value (`9` before `10`); "Most messages" and "Most subtopics" descending, ties in arrival order. See [tree](03-tree.md).
- "Reset to defaults" button in the window footer, with confirmation; leaves profiles and charts untouched.

## 4. In-memory limits

| Item | Limit |
|---|---|
| Per-topic history | see [details](04-details.md) |
| Chart buffer | 500 messages ([charts §6](06-charts.md)) |
| Assistant conversation | last 10 exchanges sent |

A reached limit is always shown (notice in the panel concerned), never silent.

## 5. AI assistant (later feature)

### 5.1 Role and placement

- Answers questions about the selected topic and proposes messages to publish.
- Collapsible "AI assistant" section of the details pane, under the history, above the counters line ([details](04-details.md)). Collapsed by default; hidden if "Enable assistant" is off.
- One conversation per selected topic: changing topic starts an empty one (display and sent history). Nothing saved.

### 5.2 Providers and models

| Provider | Default model | Call |
|---|---|---|
| OpenAI | `gpt-5-mini` | key in the authorization header |
| Gemini | `gemini-1.5-flash-latest` | key in the dedicated header, never in the URL; system prompt prepended to the first message |

- "Provider": list, default OpenAI. "Model": free field prefilled with the provider default. "API key": masked field with reveal button, secret (§2); "Test" button sends a minimal request and shows "Key works" in ok, or the error.
- Direct call from the app to the provider. Timeout 30 s, 2 retries on network error or 5xx, response capped at 500 tokens, temperature 0.7.

### 5.3 Data sent

Context attached to each question; budget estimated at 4 characters per token:

```
Topic: <full path>
Value: <one-line value, at most 200 tokens, prefixed [TRUNCATED] if cut>
Retained: true                (if retained)
Related topics (N):           (parent, siblings, children, grandchildren, cousins)
  <path>: <preview>
Messages: <count>
Subtopics: <count>
```

- Related topics: parent 30 tokens, grandchildren 30, cousins 25, total budget 500 tokens (adjustable 100–2,000 in preferences).
- User message: `Context:` + context + `User question:` + question. Request = system prompt + last 10 conversation messages.
- **Never sent:** host, port, credentials, certificates, client id, other profiles, topics beyond the listed neighbours.
- **Consent:** on the first question, dialog "Send topic data to <provider>?" summarising the data above; "Send" / "Cancel". The choice is kept per provider.
- No request or response is written to disk; full traffic is viewable on demand in the debug panel, secrets masked.

### 5.4 System prompt

- Role: expert in MQTT, home automation, industrial IoT and data formats.
- Style: concise text answer, 2–3 sentences.
- Action proposals: ` ```proposal ` blocks holding `{ "topic", "payload", "qos", "description" }`.
- Follow-up questions: ` ```question-proposal ` blocks holding `{ "question", "category" }`, categories `analysis`, `control`, `troubleshooting`, `optimization`, 1–3 questions.
- Parsing: a block is kept if `topic`, `description` and `payload` are present, `qos` defaults to 0; invalid JSON → block ignored; blocks stripped from the displayed text. The answer is shown in one piece.

### 5.5 Suggestions

- Local, no provider call, in order: "Explain this data structure", "What does this value mean?" (if a value), "Summarize all subtopics" (if subtopics), "Analyze message patterns" (if more than one message), "What can I do with this topic?".
- After the first answer, up to 3 model follow-up questions are added; 6 chips at most.

### 5.6 Publishing a proposal

- "Proposed action" card: description, "Topic", "Payload" (mono 12), "QoS", button "Open in composer".
- The button fills the composer ([publish](05-publish.md)) with topic, payload and QoS, retain off; sending stays an explicit user action. No session: button disabled, tooltip "Not connected".

### 5.7 Interactions

- Enter sends, Shift+Enter inserts a line break; input 1–3 lines.
- "Send" disabled when the input is empty or a request is running; chips disabled during a request.
- "Clear conversation" (shown when there are messages) empties display and history.

### 5.8 Errors (verbatim)

| Case | Text |
|---|---|
| No key | "Add an API key in Preferences to use the assistant." + action "Open preferences" |
| 401 / 403 | "The API key was rejected." |
| 429 | "Rate limit reached. Try again later." |
| Timeout | "The request timed out. Try again." |
| Empty response | "No answer from the assistant." |
| Other | "The assistant failed: <provider message>" |

Shown as a dismissible error banner atop the section.

### 5.9 Rendering

- Section: card radius 10, line border, background pane. Header 36 px, padding 0 / 12: "sparkles" icon outlined 16 accent, "AI assistant" 13 / 600 ink, "Beta" chip (pill, accentSoft, accent text 11), muted chevron on the right; hover background hover.
- Body: padding 12, vertical spacing 8.
- Suggestions: pill chips, line border, 12 ink text; hover accentSoft. Follow-up questions: same shape, label "<category> · <question>", category muted.
- Thread: max height 320, scrolls. Bubbles: max width 80 %, radius 10 with the sender-side bottom corner at 4, padding 8 / 10, 13 px, line breaks kept. User: right, accent background, onAccent text. Assistant: left, sunken background, ink text. Time under each bubble, 11 faint tabular.
- "Proposed action" card: left indent 24, radius 10, line border, 2 px accent left stroke, background pane.
- Waiting: 16 px accent circular indicator, "Thinking…" muted 12.
- Empty thread: "Ask anything about this topic." muted 13, centred.
- Input: sunken background, line border, accent on focus, placeholder "Ask about this topic…"; primary "Send" button on the right.
