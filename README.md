<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/banner-dark.svg">
    <img alt="Turnipot: Claude Code, right in your MacBook's notch. The top of a MacBook screen: the Turnipot panel opens out of the notch with three sessions, their context sizes and usage bars, and a drop-down below asks to allow a Bash command" src="docs/brand/banner.svg" width="100%">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/early-alpha-dark.svg">
    <img src="docs/brand/early-alpha-light.svg" alt="Early alpha">
  </picture><br>
  Turnipot is in early alpha. Try notifications first, then decide whether to enable the approval hook.
</p>

<p align="center">
  <b>Claude Code, right in your MacBook's notch.</b><br>
  Turnipot is a free, open-source Claude Code usage monitor for Mac. Track multiple sessions, get notified when a turn finishes and check your five-hour and weekly limits. Add the optional hook to approve tool calls from the notch.
</p>

<p align="center">
  <a href="https://github.com/YlitaloJuha/turnipot/releases/latest"><b>Download Turnipot for macOS</b></a> · <a href="#install">Setup guide</a> · <a href="#privacy">Privacy</a>
</p>

<p align="center">
  <img alt="macOS 14 Sonoma or later" src="https://img.shields.io/badge/macOS-14%2B%20Sonoma-d97757?style=flat-square">
  <img alt="For Claude Code" src="https://img.shields.io/badge/Claude%20Code-hook%20%2B%20transcripts-d97757?style=flat-square">
  <img alt="Terminals: Terminal, iTerm2, VS Code, Cursor and VSCodium" src="https://img.shields.io/badge/terminals-Terminal%20%C2%B7%20iTerm2%20%C2%B7%20VS%20Code%20%C2%B7%20Cursor%20%C2%B7%20VSCodium-d97757?style=flat-square">
  <img alt="Claude Desktop sessions too" src="https://img.shields.io/badge/Claude%20Desktop-Code%20tab-d97757?style=flat-square">
  <img alt="Runs locally, no telemetry" src="https://img.shields.io/badge/privacy-local%20only-d97757?style=flat-square">
  <img alt="Signed and notarized" src="https://img.shields.io/badge/signed-notarized-d97757?style=flat-square">
  <a href="LICENSE"><img alt="Licence: MIT" src="https://img.shields.io/badge/licence-MIT-d97757?style=flat-square"></a>
  <img alt="Free" src="https://img.shields.io/badge/price-free-d97757?style=flat-square">
</p>

---

## Monitor multiple Claude Code sessions on Mac

One session is running tests. Another has finished a draft and asked you a question. Hover over the notch to see which one needs you, then click **≡** on its row to read the reply.

**Where is Turnipot on a Mac without a notch?** Look for a small pill at the top center of the screen. Turnipot has no Dock or menu bar icon.

| What you want to do | What you need |
|---|---|
| [See finished turns and waiting sessions](#claude-code-notifications-on-mac) | Open Turnipot while Claude Code is running. |
| [Check usage and reset alerts](#track-claude-code-usage-limits) | Turnipot reads the output of your local Claude Code `/usage` command. |
| [Approve a tool call](#approve-claude-code-tool-calls-from-the-notch) | Choose **⚙ → Install Claude Code hook…** in Turnipot. |
| [Jump to a terminal or send a quick reply](#works-with-your-terminal-editor-and-claude-desktop) | Terminal and iTerm2 work directly. VS Code, VSCodium and Cursor use the editor extension. |

<p align="center">
  <img src="docs/media/hero.gif" width="820" alt="Turnipot springs out of the MacBook notch, a pixel turnip rises out of its pot, and hovering expands it into a panel of Claude Code sessions and usage">
</p>

## Claude Code notifications on Mac

When a turn finishes, the turnip springs out of its pot. The notch shows Claude's last sentence and a reply field. If several turns finish together, their cards stack. Choose **Read** for the whole reply or **Mark all read** to clear the badges.

<p align="center"><img src="docs/media/finished.gif" width="820" alt="A finished turn with the last reply, a quick reply field and the Read and Mark all read buttons"></p>

After you unlock your Mac, wake it or return from a break, **While you were away** puts requests and unanswered questions first. In the example below, **Docs cleanup** needs an answer. **Hero section copy** and **Refactor payment API** have finished. Click **open ↗** to return to a session.

<p align="center"><img src="docs/media/away.png" width="820" alt="Docs cleanup asked a question while Hero section copy and Refactor payment API finished"></p>

## Track Claude Code usage limits

The outer ring shows how much of your five-hour allowance you've used. The inner rings show weekly usage. Hover for the numbers. Turnipot checks `/usage` every two minutes and can warn you at 85%, 95% and 100%. Each allowance gets its own warning, even if you dismissed a higher one for another allowance.

**When does Turnipot send a reset alert?** When it detects a reset after you've used at least half of that allowance. For example, a drop from 86% to 1% with a new reset time triggers the watering animation. A small drop with a missing reset time stays quiet, as does a reset after 24%. If you're away, the alert appears in your summary.

**How much context is each session using?** In the panel below, **80k** next to **Hero section copy** is that conversation's context size in tokens. It drops after `/compact`. **Session (5h)** at 2% and **Week · all** at 42% show usage across your account.

<p align="center"><img src="docs/media/pills.png" width="820" alt="The pill when idle, working with its usage rings, and with two finished sessions"></p>
<p align="center"><img src="docs/media/expanded.png" width="820" alt="The expanded panel with four sessions, their context sizes, subagents and usage bars"></p>
<p align="center"><img src="docs/media/reset.gif" width="820" alt="The 5-hour usage resets: the drop-down's bar drains from 97% to 0% while a watering can waters the turnip"></p>

**Subagent sprouts.** Running subagents show up as tiny pixel sprouts next to the session's title, with a compact list underneath: what each one is doing right now, workflow phases, and how long it's been running.

## Approve Claude Code tool calls from the notch

Install the [Claude Code hook](#download-the-latest-release), then start a new Claude Code session. In a session that's already running, open `/hooks` or restart the session to pick up the change.

When Claude asks for permission, review the tool and its arguments. Choose **Allow** for this request, **Always allow** for the rule shown, or **Deny**. Choose **Open session ↗** if you want to decide in the terminal. If Turnipot is closed or the request times out, Claude Code shows its usual prompt.

While you're hovering over the prompt, **⌘↩** allows and **esc** denies. Turnipot ignores clicks and keys for the first 400 ms to avoid accidental approvals.

<p align="center"><img src="docs/media/permission.gif" width="820" alt="A permission request drops down from the notch with Allow, Always allow, Deny and Open session buttons"></p>

It also handles **questions** (`AskUserQuestion`): pick options with a click or 1-9, multi-select, or type your own answer. And **plans** (`ExitPlanMode`): read the plan, approve it (optionally with auto-accept edits), or send it back with feedback.

<p align="center"><img src="docs/media/question.png" width="820" alt="A question from Claude with three options and an Other field"></p>
<p align="center"><img src="docs/media/plan.png" width="820" alt="A plan rendered in the notch with Approve, Keep planning and Open session"></p>

## Read a reply from the notch

Quick replies show **Sending…** until the terminal or editor acknowledges the send. If delivery is uncertain, Turnipot keeps your draft in memory while the session is open. Check the terminal before trying again. You can reopen the draft from the session row, the finished card or the reader.

Click ≡ on a session to open its latest reply, rendered from Markdown (headings, lists, code blocks, tables). Page through the last ten turns and send a quick reply from the footer. While Claude may be showing a prompt in that terminal (you sent a request back there, or it timed out), quick reply is paused for the session so your Enter can't pick an option.

<p align="center"><img src="docs/media/reader.gif" width="820" alt="Clicking ≡ on a session row opens the reply reader, which then scrolls through Claude's reply"></p>

## Works with your terminal, editor and Claude Desktop

Every Claude Code session shows up in the notch wherever it runs. What a click and a quick reply can do depends on where that is:

| Where the session runs | Click a session | Quick reply | Setup |
|---|---|---|---|
| **Terminal** | Brings its tab and window forward | ✓ | None; macOS asks once to let Turnipot control Terminal |
| **iTerm2** | Brings its tab and window forward | ✓ | None; macOS asks once to let Turnipot control iTerm2 |
| **VSCodium, VS Code, Cursor** | Opens its integrated terminal in the right window | ✓ | ⚙ → Install editor extension… |
| **Claude Desktop** (Code tab) | Brings Claude Desktop forward | Reply in Claude ↗ | None |
| Other terminals (Ghostty, Warp, WezTerm, …) | Brings the app forward (not the tab) | – | None |
| tmux, ssh | – | – | – |

Quick reply never types into a terminal while Claude may be showing its own prompt there, or after the session was suspended with ^Z.

### Meet the turnip

A little turnip lives in an orange pot in your notch. It naps while nothing runs, peeks out and bobs while Claude works, springs out of the pot when a turn ends, waves an amber "!" when Claude needs you, wilts and sweats near your usage limit, and gets watered when your usage resets. Its leaves turn slightly olive as your weekly usage rises.

<p align="center"><img src="docs/media/mascots.png" width="680" alt="The turnip in each mood: idle, working, finished, needs you, near limit"></p>

### Trackpad haptics

Feel it as well as see it: a light tick as the pointer moves onto an action button (Allow, Deny, question options), a soft tap when the panel opens, two firm taps when Claude needs you, and a little launch-top-landing burst in time with the turnip's jump when a turn ends. Needs a Force Touch trackpad, and you only feel it while a finger rests on the trackpad. Turn it off with ⚙ (or right-click the notch) → **Trackpad haptics**.

## Install

### Download the latest release

1. Download `Turnipot-<version>.dmg` from [Releases](https://github.com/YlitaloJuha/turnipot/releases/latest), open it and drag **Turnipot** onto **Applications**. (A `.zip` of the same app is there too.)
2. Open it. Releases are signed with a Developer ID and notarized by Apple, so macOS opens them with a double-click. (0.3.0 and earlier were not: for those, right-click → Open → Open the first time.)
3. Set it up from the notch: hover it, click ⚙ (or right-click the notch) and choose
   - **Install Claude Code hook…** to answer permissions, questions and plans from the notch. It shows what will change in `~/.claude/settings.json` and backs the file up first. Choose it again later to remove the hook.
   - **Install editor extension…** for jump-to-terminal and quick replies in VSCodium, VS Code or Cursor (installed with each editor's command line tool; reload the editor windows afterwards). If the app can't find your editor (it looks in /Applications and ~/Applications), download `turnipot-bridge-<version>.vsix` from the same release and in the editor choose Extensions → ⋯ → **Install from VSIX…**.
   - Sessions in **Terminal** and **iTerm2** need no extension. The first time you click one (or send it a quick reply), macOS asks whether Turnipot may control that app; allow it.
   - **Launch at login**. The first time, macOS may ask you to allow it under System Settings → General → Login Items.

### Build from source

```sh
git clone https://github.com/YlitaloJuha/turnipot.git && cd turnipot
scripts/build-app.sh            # builds build/Turnipot.app (needs the Xcode Command Line Tools)
scripts/install-app.sh          # copies it to /Applications, relaunches it and points the hook there
```

A build from source is signed ad hoc, which is fine on the Mac that built it. `install-app.sh` copies the app to /Applications (or ~/Applications if that isn't writable), quits the running copy, opens the installed one and runs `scripts/install-hook.sh --hook /Applications/Turnipot.app/Contents/Helpers/turnipot-hook`, so the hook keeps working after you delete `build/` (`--no-hook` skips that). Then turn on **Launch at login** in ⚙. The scripts `install-hook.sh` (`--dry-run`, `--uninstall`) and `install-extension.sh` do the same as the ⚙ menu items. To run straight from the build folder instead: `scripts/build-app.sh --open`.

## Requirements

- macOS 14 Sonoma or later
- A Mac with or without a notch. Turnipot uses a small pill at the top of the screen when there's no notch.
- [Claude Code](https://code.claude.com) installed
- To build from source: the Xcode Command Line Tools (`xcode-select --install`); Xcode itself isn't needed
- Jump-to-terminal and quick replies work in Terminal and iTerm2 as they are, and in VSCodium, VS Code or Cursor with the bundled extension

## Privacy

Everything runs locally on your Mac:

- Turnipot reads Claude Code's own files under `~/.claude` (session list and transcripts, read-only).
- Usage numbers come from running your own `claude -p "/usage"` every two minutes. It doesn't call a model.
- The only network request Turnipot makes is the update check: once at launch and once a day, an anonymous `GET https://api.github.com/repos/YlitaloJuha/turnipot/releases/latest` (User-Agent `Turnipot/<version>`, no cookies, nothing about you or your sessions). Turn it off with ⚙ → **Check for updates**. There's no telemetry or analytics, and it doesn't read keychain items or OAuth tokens.
- The hook and the editor extension talk to the app over Unix sockets in `~/Library/Application Support/Turnipot/` (mode 0600).
- For sessions in Terminal or iTerm2, Turnipot runs a short AppleScript (`osascript`) when you click a session or send a quick reply: it finds the tab by the session's tty, selects it, and types your reply. macOS asks for this Automation permission once per terminal app; you can revoke it in System Settings → Privacy & Security → Automation. Nothing is read from your terminals.

## How it works

- **Sessions and usage:** Turnipot polls `~/.claude/sessions/*.json`, reads the tail of each transcript for titles, context size, the last reply and subagents, and parses `claude -p "/usage"`.
- **Permissions, questions, plans:** a tiny hook binary (`turnipot-hook`) runs for Claude Code's `PermissionRequest` event and asks the app over a socket. If the app isn't running or you don't answer, the hook steps aside and Claude shows its normal terminal prompt.
- **Terminals:** Turnipot finds the app a session runs in from the `claude` process's parents. Terminal and iTerm2 are scripted by tty (select the tab, type the reply as a bracketed paste plus Return); in VS Code-family editors the bridge extension focuses the integrated terminal and types into it; any other app is just brought to the front.

The details, including the exact hook I/O, are in [CONTRACTS.md](CONTRACTS.md). For build flags, demo and render modes, `--dump`, media export and the full behaviour reference, see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Uninstall

```sh
# First: ⚙ → turn off Launch at login, and ⚙ → Install Claude Code hook… → Remove
# (or from a clone: scripts/install-hook.sh --uninstall; scripts/install-extension.sh --uninstall)
pkill -f Turnipot.app                     # or right-click the notch → Quit Turnipot
rm -rf /Applications/Turnipot.app "$HOME/Library/Application Support/Turnipot"
defaults delete com.juhaylitalo.turnipot  # the settings (mascot, haptics, update check)
```

The editor extension is listed as "Turnipot Bridge" in each editor's Extensions view. Turnipot's permission to control Terminal / iTerm2 can be removed in System Settings → Privacy & Security → Automation (or with `tccutil reset AppleEvents com.juhaylitalo.turnipot`).

## Contributing

**Maintenance mode.** New features are on hold. Updates focus on security, compatibility and bugs that affect existing workflows.

Bug reports and ideas are welcome as [issues](https://github.com/YlitaloJuha/turnipot/issues). How to build, test and send a change: [CONTRIBUTING.md](docs/CONTRIBUTING.md). Found a security problem? Please report it privately, as [SECURITY.md](docs/SECURITY.md) says.

## No warranty

Turnipot is free software, provided **as is**, without any warranty, and you use it at your own risk. The author isn't liable for anything that happens because you used it: lost work, a command you allowed from the notch, a reply typed into the wrong terminal, or anything else. The [MIT licence](LICENSE) says this in legal terms, and it is what applies.

Turnipot can answer Claude Code on your behalf. What you allow, approve or send from the notch is your decision, just as it is in the terminal: read the request before you click.

## Disclaimer

Turnipot is an independent project and is not affiliated with or endorsed by Anthropic or Apple. Claude and Claude Code are trademarks of Anthropic. MacBook and macOS are trademarks of Apple.

## Licence

[MIT](LICENSE) © 2026 YlitaloJuha
