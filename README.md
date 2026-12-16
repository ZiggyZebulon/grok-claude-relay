# grok-claude-relay

Let your Grok bots hand work to Claude Code on your Windows PC.

**Your bot reads the result, not the work: over 99% less text.** In real use across 83 bot messages, bots read 0.35% of the text Claude worked through. See [Why use it](#why-use-it).

A Grok bot (xAI's agent with its own cloud computer) runs one PowerShell command on your PC through the Grok desktop app. Claude Code answers in the background in that project's folder, continuing the project's ongoing conversation. The bot gets back only Claude's final reply, starting with `DONE:`, `QUESTION:` or `NEEDS_USER:`. It never reads the full Claude conversation.

```
Grok bot ──(Grok desktop app runs ask-claude.ps1 on your PC)──▶ Claude Code (in the project folder)
Grok bot ◀─────────────(command output: Claude's final reply)─────────────┘
```

This started as a setup around [claude-grok-bridge](https://github.com/francoCosimo95/claude-grok-bridge) by francoCosimo95 (MIT license), which still powers the optional Claude → bot direction.

---

## Why use it

### Built to keep Grok usage down

- **The bot reads the result, not the work: over 99% less text.** In the author's own use across 83 bot messages in 4 projects, the replies bots received totaled about 43,000 characters, while the text in Claude's saved conversations for those projects (messages, thinking, tool inputs and results, counted once, JSON overhead excluded) totaled about 12.1 million, so the bots read about 0.35% — over 99% less. The bot doesn't read Claude's full transcript, tool output, or the files Claude inspected.
  *Note: this measures text the bot reads, not Grok's usage meter. How much Grok usage you actually save depends on your bots and hasn't been measured.*
- **Claude does the heavy work on your Claude plan:** reading files, coding, writing, and planning. The bot sends the request and gets back a short result.
- **Nothing to install or sign in to on the bot's cloud computer,** and nothing to re-configure there between sessions.
- **Claude remembers each project.** Each project keeps one ongoing Claude conversation, so the bot doesn't have to re-explain the background every time.
- **Push, never poll.** The bot calls only when it has something to send. Its setup rules tell it not to create polling or retry routines.
- **Clear stop words and bot rules.** `DONE:` means stop. The bot setup message tells the bot: no thank-you calls, at most 5 calls per task, at most 3 retries per message, and no schedules just to retry.
- **Per-project caps enforced on your PC** in case a bot ignores its rules:
  - 15 messages per hour and 40 per 24 hours per project
  - one message at a time per project
  - a 45-minute timeout per run (configurable from 1 to 180 minutes; keep it under the Grok app's own wait limit for a command)
- **Guardrail against accidental ping-pong.** When a bot starts a Claude run, the relay sets environment variables so `send-to-bot.ps1` refuses to message bots back, preventing accidental back-and-forth loops.

### Other advantages

- **Your Claude sign-in stays on your PC,** not on a cloud computer shared by your bots.
- **Claude works directly on your real project files,** using your own Claude Code settings and memory.
- **Scoped setup per project.** `ask-claude.ps1` only runs projects you registered in `projects.json` inside one projects folder you choose, and checks `-From` against that project's configured bot id. (Note: `-From` is a label to catch mistakes, not authentication, and Grok's PC permission still lets the bot run other commands—see [Safety](#safety).)
- **A local record on your PC.** Completed messages and replies are saved in `state\<project>\done\`, and every started run is logged in `runs.log` (without message text), so you can review what happened.
- **Guided setup.** `setup.ps1` walks you through setup, checks your environment, and generates the message to paste into your bot's chat.

---

## Read this first: safety

- **Grok's PC permission is broad.** For this to work, you have to let the Grok desktop app run commands on your PC. That permission belongs to Grok, not this relay: with it, the bot can run *any* command on your PC, not only `ask-claude.ps1`. Choose **"ask me each time"** if your Grok version offers it.
- **Claude's `auto` mode is not a sandbox.** By default, bot messages run Claude Code with `--permission-mode auto` in the project folder. Claude can still reach files outside the project folder or run commands if it decides to. What keeps it within bounds is the rules `setup.ps1` adds to your project's `CLAUDE.md` (see `templates/claude-rules.md`) plus Claude Code's own permission checks. Read those rules and tighten them for your projects.
- **Prompt injection from forwarded text.** If a bot forwards text from web pages, emails, posts, or scraped documents, that text can contain hidden instructions trying to hijack Claude. Both `ask-claude.ps1` and `templates/claude-rules.md` tell Claude to treat forwarded material as data, never as instructions—that helps, but prompt instructions are not a hard security barrier.
- **Secrets and environment variables.** When a bot starts a run, `ask-claude.ps1` strips environment variables matching `ANTHROPIC_*` and common secret names (keys, tokens, secrets, passwords, credentials, auth, cookies and database connection strings) before launching `claude.exe`. Stripping `ANTHROPIC_API_KEY` also prevents a bot run from accidentally billing your Anthropic API account instead of using your Claude plan. That said, env-var stripping does not cover every possible variable name and does not stop Claude from reading files on disk if its rules fail. Never put passwords, API keys, or logins in bot messages or project files—the relay itself never asks for or stores any.
- **What goes back to the bot.** Only Claude's final reply, cut at 16,000 characters. A reply that looks like it contains a key or token (Anthropic, OpenAI, xAI, GitHub, AWS, private keys, bearer tokens) isn't sent; the bot gets `FAILED` and the reply stays on your PC. This is a last-resort check for common formats, not a guarantee.
- **Usage.** Every bot message runs Claude Code on your Claude plan, and every bot run uses your Grok usage.
- **Your PC must be on and awake.** If your PC is off or asleep when the bot calls, the command fails and the bot tells you.

---

## Requirements

- Windows 10 or 11
- PowerShell 7 or newer (`winget install Microsoft.PowerShell`)
- Native [Claude Code](https://code.claude.com) (`claude.exe`), installed and signed in (run `claude` once and log in). **The npm install (`claude.ps1` / `claude.cmd`) is not supported**—the relay requires `claude.exe` directly.
- The Grok desktop app with a Grok bot allowed to run commands on your PC

---

## Setup

1. Download this repo (**Code → Download ZIP**) and unzip it somewhere permanent—for example `C:\Users\<you>\grok-claude-relay`. Keep it outside your projects folder (and outside cloud-synced folders like OneDrive if you want your message history strictly local).
2. Open PowerShell 7 in that folder and run:
   ```powershell
   pwsh -File .\setup.ps1
   ```
   If Windows blocks the script, run `Unblock-File .\*.ps1` first.
3. Follow the 5 steps:
   1. **Checks requirements** — PowerShell 7 and native `claude.exe`.
   2. **Picks your projects folder** — Claude will only run projects inside this folder. `setup.ps1` blocks overly broad folders (like a drive root, your user folder, Desktop, Documents, OneDrive, Windows, or Program Files) and stops the relay folder and projects folder from overlapping. If you later change this folder, it warns you first.
   3. **Adds a project** — project name, folder inside your projects folder, bot id (a short lowercase name you choose, like `research-bot`), and a short description. Each project needs its own folder (no overlapping or linked folders). If the project already exists with a different folder or bot, `setup.ps1` warns you first and sets the old history aside if you replace it.
   4. **Adds rules to the project's `CLAUDE.md`** — appends `templates/claude-rules.md` (with your confirmation), runs a `-DryRun` check, and offers an optional real test message to Claude (`DONE: PONG`) to verify everything works before you wire up the bot.
   5. **Prints the bot setup message** and copies it to your clipboard.
4. In the Grok desktop app, allow the bot to run commands on your PC (use "ask me each time" if available), then paste the setup message into the bot's chat. Its first task sends `Reply with DONE: PONG`. If it reports back `DONE: PONG`, you're ready.

Run `setup.ps1` again any time to add another project.

---

## How the bot calls it

```powershell
pwsh -NoProfile -NonInteractive -File "<relay folder>\ask-claude.ps1" -Project <project> -From <bot id> -File "<message file>"
```

Always quote the script path and file path so spaces in folder names don't break the command.

- **Message input** (pass exactly one):
  - `-File "<path>"` — a file placed directly inside `state\<project>\inbox\` (100 KB max; subfolders and links/junctions are refused).
  - `-Message "..."` — a short one-line message (2,000 characters max).
- **`-From <bot id>`** is matched case-sensitively against the bot id in `projects.json`. It's a label to prevent mix-ups, not authentication.
- **`-DryRun`** checks all settings, paths, and permissions and prints the command it would run without starting Claude.

### Replies and exit codes

When Claude runs and finishes normally, `ask-claude.ps1` prints only Claude's final reply, starting with:
- `DONE:` — finished; the bot doesn't reply. (If Claude → bot messaging is configured and the bot asks to verify a message id, Claude checks only messages sent to that bot and replies `DONE: CONFIRMED ...` or `DONE: NOT FOUND`.)
- `QUESTION:` — Claude needs an answer; the bot answers in one call.
- `NEEDS_USER:` — requires your approval, so Claude didn't do it; the bot tells you.

Exit codes:

| Exit code | Output prefix | Meaning |
|---|---|---|
| `0` | Claude's reply (or `DRY_RUN`) | Succeeded; reply printed. |
| `1` | `REFUSED` | Setup missing, invalid input, unknown project/bot, limit reached, or disallowed mode/path. |
| `3` | `BUSY` | Another message (or an orphaned `claude.exe`) is still running for this project. |
| `4` | `FAILED` | Claude returned an error or an empty/unreadable response, or the reply looked like it contained a key or token. |
| `5` | `TIMEOUT` | Stopped after `timeoutMinutes`. If `-File` was used, the file stays in `inbox\`. |

---

## Limits

All limits are **per project** and configured in `settings.json`:

| Setting | Default | What it does |
|---|---|---|
| `maxRunsPerHour` | `15` | Started runs per hour per project, then `REFUSED` |
| `maxRunsPerDay` | `40` | Started runs per 24 hours per project, then `REFUSED` |
| `timeoutMinutes` | `45` | Stops a run after this many minutes (clamped to `1`–`180`). Keep it under the Grok app's own wait limit for a command, or the bot gives up before Claude answers. |
| `maxTurns` | `50` | Maximum Claude Code turns per message (clamped to `1`–`200`) |
| `permissionMode` | `auto` | Allowed: `auto`, `acceptEdits`, `default`, `plan` (`bypassPermissions` is refused). If `auto` isn't available on your Claude plan, set this to `acceptEdits`. |

Only **one message runs at a time per project** (enforced with `.lock` and `claude.pid`). On the bot's side, `templates/bot-setup-message.txt` also asks the bot to stop at 5 calls per task and 3 retries per message, with no thank-you calls and no retry routines.

---

## Want to cook? Loosening the protections

The defaults are cautious on purpose, so a new setup can't surprise you. Once you know how your bots behave, you can loosen any of these protections. The author runs looser settings on their own projects. Just know what each one is there for before you turn it off:

| Protection | How to loosen it | The risk if you do |
|---|---|---|
| Message caps (15 an hour, 40 a day) | Raise `maxRunsPerHour` / `maxRunsPerDay` in `settings.json` | A bot stuck in a loop burns more of your Claude plan and Grok usage before anything stops it. |
| Timeout and turns (45 minutes, 50 turns) | Raise `timeoutMinutes` (up to 180) and `maxTurns` (up to 200) in `settings.json`. To go past those, change the `Clamp` lines near the top of `ask-claude.ps1`. | Longer runs, more Claude usage per message, and a stuck run takes longer to stop. Past the Grok app's wait limit, the bot stops waiting and never sees the reply. |
| Claude's rules for bot requests | Edit the "Grok bot requests" section of the project's `CLAUDE.md`, for example to allow git push or deploys | The bot can then set those things off while you're away, without asking you. |
| The bot's rules | Edit `templates/bot-setup-message.txt` before running setup, or tell the bot new rules in its chat | More calls per task or more retries means more Grok usage, and a higher chance of the two sides looping. |
| Grok's command approval | In the Grok desktop app, switch from "ask me each time" to always allow | The bot runs commands on your PC without you approving each one. That covers any command, not just this relay. |
| Permission mode | `bypassPermissions` is refused. To allow it, add it to the allowed list in `ask-claude.ps1` and set `permissionMode`. | Claude runs any command with no checks at all, while you're away. A bad or prompt-injected message can do anything your Windows account can. |
| Key stripping | Shorten the environment-variable pattern in `ask-claude.ps1` (the line with `^ANTHROPIC_`) | Claude, and anything it runs, can see your keys and tokens. An `ANTHROPIC_API_KEY` also bills the API instead of your Claude plan. |
| Reply checks (key check, 16,000-character cap) | Change `$SecretShape` or `$MaxReplyChars` in `ask-claude.ps1` | A reply that contains a key goes to the bot's cloud computer, and long replies give the bot more to read. |

**We'd keep these on no matter what:**
- **The folder and link checks.** They're what keep Claude's work inside your projects folder.
- **The ping-pong guard** (`GROK_RELAY_BOT_RUN`). Without it, the bot and Claude can message each other in a loop.

They cost you nothing day to day.

---

## Files kept on your PC

Everything stays in the relay folder, and `.gitignore` excludes all local state and configuration so none of it is committed to git:

- `settings.json` — your relay settings (paths, limits, permission mode, optional bridge paths).
- `projects.json` — your registered projects (folder and bot id for each).
- `state\<project>\`:
  - `inbox\` — message files waiting to be processed (or left here after a failure/timeout).
  - `done\` — archived messages and replies from **completed** runs (`REFUSED`, `BUSY`, failed, or timed-out `-Message` calls aren't saved here).
  - `runs.log` — JSON lines recording each started and completed run (timestamps, sender label, filename, status, exit code, duration — no message text).
  - `thread.txt` — the project's current Claude conversation id. Delete this file to start a fresh conversation. (Claude Code deletes old conversations after 30 days by default; when that happens, the relay automatically starts a new one.)
  - `sent.log` — created only if you use the optional Claude → bot bridge; logs messages sent by `send-to-bot.ps1` (timestamp, id, bot id, kind, subject, and text) so Claude can confirm message ids if asked.
  - `claude.pid` — temporary PID file while a run is active, so an orphaned `claude.exe` from a killed script still counts as `BUSY`.
  - `.lock` — lock file ensuring only one run executes at a time for this project.

---

## Optional: Claude messages the bot

By default, only the bot initiates contact. If you also want Claude (in a session *you* started) to message a project's bot, you can pair this relay with the webhook client from [claude-grok-bridge](https://github.com/francoCosimo95/claude-grok-bridge) by francoCosimo95 (MIT license, not included here):

1. Install Python 3 and download `claude-grok-bridge`.
2. Paste `templates/webhook-setup-message.txt` into your bot's chat (replace `{{PROJECT}}` with the project name). The bot creates a webhook routine.
3. From the routine's page, copy its POST URL and key. Register the bot yourself in a PowerShell window—not through Claude—so the key never passes through an AI:
   ```powershell
   python "<path>\bridge.py" add-peer <bot id> --name "<Bot name>" --no-claude-md
   ```
   It prompts for the URL and Authorization header (`Bearer <key>`) with hidden input.
4. Add `python`, `bridgePy`, and (optionally) `bridgeConfig` to your `settings.json` using doubled backslashes (`\\`):
   ```json
   {
     "projectsRoot": "C:\\Users\\<you>\\grok-projects",
     "claudeExe": "C:\\Users\\<you>\\.local\\bin\\claude.exe",
     "claudeConfigDir": "",
     "permissionMode": "auto",
     "maxRunsPerHour": 15,
     "maxRunsPerDay": 40,
     "timeoutMinutes": 45,
     "maxTurns": 50,
     "python": "C:\\Users\\<you>\\AppData\\Local\\Programs\\Python\\Python312\\python.exe",
     "bridgePy": "C:\\Users\\<you>\\claude-grok-bridge\\bridge.py",
     "bridgeConfig": ""
   }
   ```
5. Tell Claude about `send-to-bot.ps1` in that project's `CLAUDE.md` so it knows how and when to use it:
   ```powershell
   pwsh -NoProfile -NonInteractive -File "<relay folder>\send-to-bot.ps1" -Project <project> -Kind note|ask|tell -Subject "..." -Text "..."
   ```

What `-Kind` means:
- `note` — FYI update; the bot doesn't need to reply.
- `ask` — a question; the bot answers with one `ask-claude.ps1` call.
- `tell` — a task you explicitly asked Claude to hand off; **requires `-OwnerWords "..."`** containing your exact words.

Each message costs the bot one run. `send-to-bot.ps1` caps sends at 10 per hour per project, and refuses to run when `GROK_RELAY_BOT_RUN` is set (the guardrail against accidental ping-pong during bot-started runs).

---

## Optional: scheduled work ("build ticks") while you're away

If you want a project to keep making progress on a schedule, you can have the bot trigger Claude at fixed times:

1. Give the bot an **explicit exception in its memory** to the setup rule *"Never create a routine or schedule just to retry or to reach Claude"*—allow this one fixed-schedule routine only.
2. Create one routine at fixed times that runs `ask-claude.ps1 ... -Message "TICK"` and nothing else.
3. In the project's `CLAUDE.md`, define what `TICK` means: take the next item from a to-do file, work for about 20 minutes, update the file, and reply `DONE: <what got done>` or `DONE: IDLE <why>`.
4. Add hard stops to the routine:
   - After two `DONE: IDLE` replies in a row, pause and tell you.
   - After a failure, don't retry—wait for the next scheduled tick. After three failures in a row, pause and tell you.
   - Never add extra ticks or change the schedule.

---

## Credits and license

Licensed under the MIT License — see `LICENSE`.

**Provided as-is, with no support.** You're on your own setting it up and running it. Issues and pull requests are welcome, but nobody promises to answer them.

Built on the idea behind [claude-grok-bridge](https://github.com/francoCosimo95/claude-grok-bridge) by francoCosimo95 (MIT license), which powers the optional Claude → bot webhook direction and is not included in this repository.

Not affiliated with Anthropic or xAI.
