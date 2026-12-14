<div align="center">

# ArtCraftMCP

> Drive your ArtCraft desktop apps with the OpenCode AI agent — over MCP.

[![Windows](https://img.shields.io/badge/Windows-%E2%80%93-blue)](https://github.com/storytold)
[![Linux](https://img.shields.io/badge/Linux-%E2%80%93-blue)](https://github.com/storytold)
[![OpenCode](https://img.shields.io/badge/OpenCode-MCP_Client-purple)](https://opencode.ai/docs/mcp-servers/)
[![Config](https://img.shields.io/badge/config-1--tab_indent-green)]()
[![Servers](https://img.shields.io/badge/servers-17_in_template-brightgreen)]()

<img src="https://raw.githubusercontent.com/storytold/craft-launcher/main/docs/screenshots/artcraft-launcher-design-grid-dark.png" alt="ArtCraft Launcher — the Craft App Suite grid" width="720">

</div>

**New here?** Install in under a minute: double-click `install-opencode-config.bat` (Windows) or run `./install-opencode-config.sh` (Linux), then run `opencode mcp list`. Every app installed on your machine shows green (`✓ connected`, 17 here). Apps not found on your machine are simply **omitted** from your config — no placeholder entries, no red failures. Install or build one and re-run the installer to include it. The installers trust no hardcoded path: they ask the OS where each CLI actually is and rewrite the entry to match (see [How the installer finds your apps](#how-the-installer-finds-your-apps)). Building the apps yourself? `-DeveloperBuildsOnly` / `--developer-builds-only` points MCP at your cargo builds instead of the installed ones (see [Developer builds](#developer-builds-cargo-checkouts-nightly)). Details in [troubleshooting](#troubleshooting).

<details>
<summary><strong>Contents</strong></summary>

- [What this is](#what-this-is)
- [What's in this repo](#whats-in-this-repo)
- [Quick start](#quick-start)
- [Prerequisites](#prerequisites)
- [How the installer finds your apps](#how-the-installer-finds-your-apps)
- [Developer builds (cargo checkouts, nightly)](#developer-builds-cargo-checkouts-nightly)
- [Compatibility matrix](#compatibility-matrix)
- [App sources on GitHub](#app-sources-on-github)
- [File access, simply explained](#file-access-simply-explained)
- [Usage](#usage)
- [Troubleshooting](#troubleshooting)
- [References](#references)

</details>

| At a glance | |
| --- | --- |
| **Template** | `sample_opencode.json` — 17 installed apps (named *sample_* so OpenCode never loads it by accident) |
| **Windows** | double-click `install-opencode-config.bat` |
| **Linux** | `./install-opencode-config.sh` (needs `python3`) |
| **Your config** | `%USERPROFILE%\.config\opencode\opencode.json` · `~/.config/opencode/opencode.json` |
| **Discovery** | env override → `PATH` → launcher settings → registry/desktop → well-known roots → template |
| **Not installed** | omitted entirely; install/build it and re-run to include it enabled |

---

## What this is

OpenCode is an AI coding agent. ArtCraft apps (WordCraft, VectorCraft, SolidCraft…) each ship a headless CLI that can act as a **Model Context Protocol (MCP) server**. This repo wires them together: one portable `sample_opencode.json` covering the **17 suite apps installed on the author machine** as OpenCode tools (apps that aren't installed aren't listed at all — see below), plus a one-click installer that merges them into your personal config, including only the ones found on your machine (with their discovered absolute paths) and omitting the rest.

**Install — from template to your machine:**

```mermaid
flowchart TB
    TPL["sample_opencode.json\n17 installed suite apps, 1-tab\ndefault-layout paths;\ninstallers rediscover per machine"]
    BAT["install-opencode-config.bat\n(Windows)"]
    SH["install-opencode-config.sh\n(Linux)"]
    PS1["merge-opencode-config.ps1\ndiscover exes, omit missing\nkeep blender + models, .bak first"]
    PY1["merge-opencode-config.sh\n(python3) same discovery"]
    GLB["global opencode.json\n17 enabled, missing omitted\n17 scanned on this machine"]
    TPL --> PS1
    BAT --> PS1
    TPL --> PY1
    SH --> PY1
    PS1 --> GLB
    PY1 --> GLB
```

**Control — from agent to apps to files:**

```mermaid
flowchart LR
    You(["You"]) --> OC["OpenCode agent"]
    OC -- "stdio" --> AUTO
    OC -- "stdio" --> SHORT
    OC -- "stdio" --> ALLOW
    OC -- "stdio" --> MAIL
    OC -- "stdio" --> BARE
    AUTO["automation roots\nword vector photo deck\npdf effect sound ani"] --> Files
    SHORT["short roots\ntexture material"] --> Files
    ALLOW["allow-path\nsolidcraft"] --> Files
    MAIL["files\nmailcraft --files"] --> Files
    BARE["bare mcp\ngrid film light\ncraft-anything"] --> Files
    Files["project files\n. = launch folder"] -- "tool results" --> OC
```

**Verify — what the list tells you:**

```mermaid
flowchart LR
    L["opencode mcp list"] --> OK["connected\nserver is up"]
    L --> MISS["omitted from config\napp not installed yet"]
    L --> FLAG["failed: unknown option\nwrong flags for that CLI"]
```

In short: **OpenCode finds your apps** — not the other way around. Each entry in your global `opencode.json` tells OpenCode which executable to launch and which folders it may touch. (The repo's `sample_opencode.json` is never loaded by OpenCode — that naming is deliberate, so launching from this folder always uses your global config.)

---

## What's in this repo

| File | What it does |
| ---- | ------------ |
| `sample_opencode.json` | The template — the 17 ArtCraft servers installed on the author machine, each with its own sandbox flags and `"."` roots. Named `sample_*` on purpose: OpenCode only auto-loads files literally called `opencode.json`, so this template can never shadow your global config when you launch from this repo. Apps that are not installed (cadcraft, designcraft, figcraft, LoopCraft/StencilCraft nightlies without a CLI) are **not listed at all**: no placeholder entries. Install one, add its entry back (the mergers already know its metadata), and it will be discovered and included. Its `command[0]`s carry the **default Windows layout** (`C:\Program Files\<App>\<cli>.exe`) only as a fallback for direct project copies on default-layout machines: the installers ignore that guesswork, rediscover each CLI on your machine, and rewrite `command[0]` to the real path (see [discovery](#how-the-installer-finds-your-apps)). Prefer portable names? Replace a `command[0]` with the bare CLI name (`wordcraft-cli`) and the mergers handle it identically via `PATH`. |
| `install-opencode-config.bat` | Windows one-click installer. Discovers installed apps, merges them into your global config, backs it up first, verifies with `opencode mcp list`, then asks whether to restart OpenCode now or leave it to you — and leaves its window open (`pause`) either way. Extra arguments are forwarded to the merger (e.g. `-DeveloperBuildsOnly`). |
| `merge-opencode-config.ps1` | The Windows merge engine behind the `.bat`. Locates each CLI on this machine (progress printed per app), includes found servers enabled with the discovered path, omits not-found servers entirely (pruning stale entries from earlier merges), keeps everything else you already had. |
| `install-opencode-config.sh` | Linux one-click installer (the `.sh` counterpart of the `.bat`). Same merge; needs `python3`. It does not kill/relaunch OpenCode — restart it yourself. Extra arguments are forwarded to the merger (e.g. `--developer-builds-only`). |
| `merge-opencode-config.sh` | The Linux merge engine (bash + embedded Python). Same discovery sources and merge rules as the `.ps1`, using Linux locations (`PATH`, launcher settings, `.desktop` files, `/usr/bin`, `/opt`, `~/Applications`, cargo checkouts…). |

All JSON in this repo uses **1-tab indentation** as standard — including everything the merger writes.

---

## Quick start

### Option A — one click (recommended)

1. Double-click **`install-opencode-config.bat`**.
2. It backs up your current global config (`opencode.json.<date>.bak`), scans for the 17 template apps — printing a loader line per app while it searches, then a result block (name, indented found path, blank line) so the step never looks frozen — writes the ones found here into your config enabled (all 17 here), omits any it cannot find, verifies with `opencode mcp list`, then asks if you want OpenCode restarted now or later (the window stays open either way).
3. Run `opencode mcp list` — every installed app should be green; apps not found on this machine are omitted, not listed:

```text
✓ anicraft       connected
✓ craftanything  connected
✓ deckcraft      connected
✓ effectcraft    connected
✓ filmcraft      connected
✓ gridcraft      connected
✓ lightcraft      connected
✓ mailcraft       connected
✓ materialcraft   connected
✓ notecraft      connected
✓ pdfcraft       connected
✓ photocraft     connected
✓ solidcraft     connected
✓ soundcraft     connected
✓ texturecraft   connected
✓ vectorcraft    connected
✓ wordcraft      connected
```

(cadcraft, designcraft, figcraft, nightly_loopcraft and nightly_stencilcraft are not listed at all on this machine — they have no discoverable CLI here, so they are not in the template or your config.)

Your existing setup is safe: the merger **keeps** entries it doesn't know about (like `blender`) and your `model` / `small_model` choices. It refreshes the ArtCraft servers it finds — with discovered absolute paths — and omits the ones it doesn't find (pruning stale entries an earlier merge may have left). Install or build one of those apps and re-run the installer: it is discovered, written into your global config enabled, and connects. Launching OpenCode from inside this repo is safe: the template is `sample_opencode.json`, which OpenCode does not load, so your global config is used.

### Option A (Linux) — one command

```sh
chmod +x install-opencode-config.sh merge-opencode-config.sh
./install-opencode-config.sh
opencode mcp list
```

Same flow as Windows: backs up `~/.config/opencode/opencode.json` (or `$XDG_CONFIG_HOME/opencode/opencode.json`), merges the template entries with the CLIs discovered on your machine, prints what was enabled/omitted, then runs `opencode mcp list`. It does **not** kill or relaunch a running OpenCode — restart it yourself so it re-reads the config. Requires `python3` on `PATH`. (Do not copy the template `sample_opencode.json` into a project on Linux as-is: its paths are the Windows default layout — the installer rewrites them during discovery.)

### Option B — per project

Copy `sample_opencode.json` into your project folder **as `opencode.json`** (OpenCode only loads files named exactly `opencode.json`). Project config overrides global where they overlap. The template's paths are the default Windows layout, so a direct copy works as-is on a standard Windows install — on any other layout (custom launcher folder, per-user install, Linux, developer builds) run the installer instead so discovery bakes your real paths into the global config, or edit `command[0]` to bare CLI names and put the binaries on `PATH`.

### Option C — manual merge

```bat
rem Windows (PowerShell). Defaults work too: -Repo and -GlobalPath are optional.
powershell -NoProfile -ExecutionPolicy Bypass -File merge-opencode-config.ps1 -Repo sample_opencode.json -GlobalPath "%USERPROFILE%\.config\opencode\opencode.json"
powershell -NoProfile -ExecutionPolicy Bypass -File merge-opencode-config.ps1 -DiscoverOnly
opencode mcp list
```

```sh
# Linux. Defaults: repo = ./sample_opencode.json, global = ~/.config/opencode/opencode.json
./merge-opencode-config.sh --discover-only
./merge-opencode-config.sh --repo sample_opencode.json --global-path ~/.config/opencode/opencode.json
opencode mcp list
```

---

## Prerequisites

- **OpenCode installed and on `PATH`.** Check with `opencode --version` in a fresh terminal. If it works there but not in your editor, **restart the editor** so it picks up the new `PATH`.
- **A supported OS.** Windows (global config at `%USERPROFILE%\.config\opencode\opencode.json`, installer: `.bat`/`.ps1`, needs Windows PowerShell 5.1+) or Linux (global config at `${XDG_CONFIG_HOME:-~/.config}/opencode/opencode.json`, installer: `.sh`, needs `python3`). macOS users: the `.sh` merger's discovery is Linux-shaped but works there too (PATH, launcher settings, well-known roots); or put the CLIs on `PATH` and use bare names — patches welcome.
- **ArtCraft apps installed anywhere, or built from source.** No install location is assumed — the installer discovers each CLI on your machine (next section), including custom folders chosen in the ArtCraft Launcher, per-user installs, and the suite subfolder layout. The template lists only the 17 suite apps installed on the author machine. `CADCraft`, `DesignCraft`, `FigCraft`, `LoopCraft` and `StencilCraft` have no discoverable CLI here (LoopCraft and StencilCraft exist only as launcher nightlies, and the LoopCraft nightly portable zip ships the GUI binary only, no `loopcraft-cli`, so there is nothing for MCP to launch yet), so they are not in the template or your config at all. Install one (or build its CLI), add its entry back to the template, and the installers will discover and include it. The rule everywhere is: **not installed/found → not listed; found on this machine → included enabled automatically** on the next installer run. If you build the apps yourself, use the [developer-builds mode](#developer-builds-cargo-checkouts-nightly) instead.

---

## How the installer finds your apps

The template's `command[0]`s (`C:\Program Files\WordCraft\wordcraft-cli.exe`, …) are only the default Windows layout — a guess about where apps usually live, useful for direct project copies on such machines and nothing more. The mergers do not trust them: they take each entry's CLI leaf name (`wordcraft-cli`, `craft-anything-cli`, …) and resolve it to an absolute path on *this* machine — Windows, Linux, custom folder, per-user install, suite subfolder, it does not matter — then write the discovered path into your global config. The first hit wins, in this order:

| # | Windows (`merge-opencode-config.ps1`) | Linux (`merge-opencode-config.sh`) |
| --- | --- | --- |
| 1 | Environment override `ARTCRAFT_<SERVER>_CLI` (e.g. `ARTCRAFT_WORDCRAFT_CLI`) | same |
| 2 | `PATH` (`Get-Command <cli>`) | `PATH` (`command -v <cli>`) |
| 3 | **ArtCraft Launcher settings** — `install_locations` in `app.ron` (per-app folder first, then the default root) | same settings file under `~/.config/ai.storyteller.artcraft-launcher/data/` (or `$XDG_CONFIG_HOME`, or the launcher Flatpak's config) |
| 4 | Registry: `HKLM\SOFTWARE\<App>\InstallDir` (written by the MSI/launcher, incl. `WOW6432Node` and the `ArtCraft` suite key), then `App Paths` (the GUI exe's folder), then Uninstall `InstallLocation` | `.desktop` files: the `Exec=`/`TryExec=` target's sibling `<cli>` |
| 5 | Well-known roots: `%ProgramFiles%`, `%ProgramFiles(x86)%`, `%LOCALAPPDATA%\Programs` — each probed as `<root>\<App>\`, `<root>\ArtCraft\<App>\` and with the launcher's app id | Well-known roots: `/usr/bin`, `/usr/local/bin`, `~/.local/bin`, `/opt\<App>\`, `~/Applications` (AppImages), and the launcher Flatpak sandbox folder |
| 6 | The template's own `command[0]` if it is an absolute path that exists (legacy/custom templates keep working) | same |

```mermaid
flowchart TB
    S["template server<br/><b>wordcraft-cli</b>"] --> A{"ARTCRAFT_WORDCRAFT_CLI<br/>env override?"}
    A -- found --> F["enabled<br/>absolute path written"]
    A -- no --> B{"on PATH?"}
    B -- found --> F
    B -- no --> C{"ArtCraft Launcher<br/>app.ron folder?"}
    C -- found --> F
    C -- no --> D{"registry / .desktop<br/>entries?"}
    D -- found --> F
    D -- no --> E{"well-known roots<br/>Program Files · /usr/bin · /opt?"}
    E -- found --> F
    E -- no --> G{"template path<br/>exists?"}
    G -- found --> F
    G -- no --> O["omitted<br/>not in your config"]
```

Consequences worth knowing:

- **Custom install folders are respected.** If you set a default or per-app install folder in the ArtCraft Launcher (Settings → install folder), the launcher stores it in its settings file (`%APPDATA%\ai.storyteller.artcraft-launcher\data\app.ron` on Windows, `~/.config/ai.storyteller.artcraft-launcher/data/app.ron` on Linux, as `install_locations:(root:…, per_app:{…})`). The installers read exactly that, so apps installed to e.g. `E:\Software\WordCraft\` via the launcher are found there — no path editing needed.
- **Layout differences stop mattering.** AniCraft inside the suite folder (`C:\Program Files\ArtCraft\AniCraft\`), per-app folders (`C:\Program Files\WordCraft\`), per-user installs (`%LOCALAPPDATA%\Programs\…`), and Linux `.deb`/AppImage installs are all just candidates; whichever exists on your machine is used and printed (per-app block: name, then indented `found: <path> (<source>)`).
- **Moved or reinstalled an app?** Re-run the installer; it re-discovers and rewrites `command[0]`.
- **Not found = omitted.** A server whose CLI is not discovered is left out of your global config entirely (an entry an earlier merge wrote for it is pruned). Install the app (or build it, below) and re-run to include it, enabled, with its discovered absolute path.
- **`nightly_*` servers are separate.** `nightly_loopcraft` / `nightly_stencilcraft` only ever resolve from nightly folders, dev builds, `PATH` or their env override — never from a stable install — and are otherwise omitted like everything else (see [Developer builds](#developer-builds-cargo-checkouts-nightly)).
- **See what would happen first:** `-DiscoverOnly` (Windows) / `--discover-only` (Linux) prints `server → source → path` for every template server and exits without touching your config (no backup, no write).

What the merge does to your existing global config:

| Global config content | Merge behaviour |
| --- | --- |
| Your own servers (`blender`, …), `model` / `small_model`, plugins | **kept untouched** |
| Template servers found on this machine | added/refreshed, **enabled**, discovered absolute path |
| Template servers **not** found | **omitted** (stale entry from an earlier merge is pruned) |
| Unknown/non-probeable commands (`cmd`, `uvx`, …) | kept enabled as-is |
| Pre-existing file | timestamped `.bak` written before any write |

Per-server override for stubborn cases (wins over all discovery when the file exists):

```bat
setx ARTCRAFT_WORDCRAFT_CLI "D:\builds\wordcraft-cli.exe"
```

```sh
export ARTCRAFT_WORDCRAFT_CLI=/home/you/builds/wordcraft-cli
```

---

## Developer builds (cargo checkouts, nightly)

If you build the Craft apps from source — or run the launcher's nightly/pre-release builds — you probably want MCP to talk to **your** binaries, not the installed releases. Developer builds are strictly opt-in: by default they are never probed, so a stale `target\debug` can never silently shadow an installed release.

| Switch (Windows / Linux) | Behaviour |
| --- | --- |
| `-DeveloperBuilds` / `--developer-builds` | Also probe developer builds; a found dev build **wins over** the installed build. |
| `-DeveloperBuildsOnly` / `--developer-builds-only` | **Only developer builds** are considered (plus the env override and `PATH`, which are explicit machine config); installed builds are ignored entirely. Use this when you want MCP backed exclusively by your checkouts. |
| `-DevRoots <dir…>` / `--dev-roots <dir>` | Extra roots to probe (repeatable on Linux; `;`-separated list accepted from the `ARTCRAFT_DEV_ROOTS` environment variable on both). The `.bat`/`.sh` installers forward these flags, e.g. `install-opencode-config.bat -DeveloperBuildsOnly -DevRoots C:\src` or `./install-opencode-config.sh --developer-builds-only --dev-roots ~/src`. |

```mermaid
flowchart LR
    subgraph DEF["default — installed only"]
        D1["env → PATH → launcher/registry → roots"] --> D2["dev builds: never probed"]
    end
    subgraph PREF["-DeveloperBuilds"]
        P1["env → cargo dev builds"] --> P2["then PATH → installed fallback"]
    end
    subgraph ONLY["-DeveloperBuildsOnly"]
        O1["env → cargo dev builds"] --> O2["then PATH · installed ignored"]
    end
```

For each root, these layouts are probed in order (`release` always before `debug`): the binary directly in the root, under `target\release\` / `target\debug\`, under `src-tauri\target\…`, and the same shapes below a per-app checkout folder named by launcher id or display name (`<root>\wordcraft\target\release\wordcraft-cli.exe`, `<root>\WordCraft\target\…`). With no explicit roots, `$CARGO_TARGET_DIR` (or `%CARGO_TARGET_DIR%`) and the conventional checkout parents under your profile are probed (`~/source/repos`, `~/src`, `~/repos`, `~/projects`, plus `~/Documents/GitHub` on Windows). On Windows the launcher's nightly/pre-release installs (`%LOCALAPPDATA%\ArtCraft Launcher\pre-release\v1\apps\<app>\`, `%LOCALAPPDATA%\ArtCraft\Nightly\<app>\`, `%LOCALAPPDATA%\ArtCraft\versions\<app>\…`) also count as developer builds.

**The `nightly_` prefix.** Nightly-only programs get their own server names — `nightly_loopcraft`, `nightly_stencilcraft` — so a nightly build can never be confused with (or shadow) a stable install. Neither is in the template today (no CLI found on the author machine — LoopCraft's nightly portable zip contains only the GUI binary; `loopcraft.exe mcp` just treats `mcp` as a project filename and opens the GUI). The rules for `nightly_*` servers differ from the rest in exactly one way: they resolve **only** from the launcher nightly folders above (probed in every mode), cargo dev builds (dev modes), `PATH`, or their `ARTCRAFT_NIGHTLY_<APP>_CLI` override — stable-install locations (registry, well-known roots, launcher default folders, `.desktop` files) are never considered for them. To enable one: source-build it (`cargo build --release -p loopcraft-cli`), add a `nightly_<app>` entry to the template (the mergers already carry its discovery metadata), and run the installer with `-DeveloperBuildsOnly` / `--developer-builds-only` (or a default checkout parent) — it will be discovered, included enabled with its absolute path. Until then it is simply absent, nothing to fail.

```bat
rem Windows: MCP backed only by checkouts under C:\src and %USERPROFILE%\source\repos
install-opencode-config.bat -DeveloperBuildsOnly
powershell -NoProfile -ExecutionPolicy Bypass -File merge-opencode-config.ps1 -DiscoverOnly -DeveloperBuildsOnly -DevRoots C:\src
```

```sh
# Linux: same, with checkout parents under $HOME probed by default
./install-opencode-config.sh --developer-builds-only
./merge-opencode-config.sh --discover-only --developer-builds-only --dev-roots ~/src
```

Build first, then install the config — discovery needs the binary to exist, ideally recent:

```bat
cargo build --release --bin wordcraft-cli
```

```sh
cargo build --release --bin wordcraft-cli
```

(Apps that ship a `mcp.bat`/`mcp.sh`-style launcher instead run `cargo run --release --bin <cli> -- mcp …` directly; that also works standalone, but the installers here always register the built binary so OpenCode can spawn it without cargo in the loop.)

Environment equivalents for the switches above:

| Variable | Effect |
| --- | --- |
| `ARTCRAFT_DEV_BUILDS=1` | same as `-DeveloperBuilds` / `--developer-builds` |
| `ARTCRAFT_DEV_BUILDS_ONLY=1` | same as `-DeveloperBuildsOnly` / `--developer-builds-only` |
| `ARTCRAFT_DEV_ROOTS=…` | dev roots to probe (`;`-separated on Windows, `:`-separated — `os.pathsep` — on Linux) |
| `ARTCRAFT_<SERVER>_CLI=…` | explicit CLI path for one server; wins over all discovery when the file exists |

---

## Compatibility matrix

Every ArtCraft CLI exposes `mcp`, but each one guards file access with **different flags**. Using the wrong flag is the #1 cause of `✗ failed` lines — the 17 template entries below were verified against that exe's real `mcp --help` output plus spawn/MCP-handshake probes; the rows for apps not currently in the template (cadcraft/designcraft/figcraft, and the nightly_-only nightly_loopcraft/nightly_stencilcraft) are kept as reference for when you install one and add its entry back — their flag forms are best guesses/upstream-doc forms, unprobed here because no such CLI exists on this machine.

| App | Command tail | Flag family |
| --- | ------------ | ----------- |
| wordcraft | `mcp --automation-read-root . --automation-write-root .` | automation roots |
| vectorcraft | `mcp --automation-read-root . --automation-write-root .` | automation roots |
| solidcraft | `mcp --allow-path .` | `--allow-path` (**only SolidCraft**) |
| photocraft | `mcp --automation-read-root . --automation-write-root .` | automation roots |
| gridcraft | `mcp` | bare — no root flags exist |
| deckcraft | `mcp --automation-read-root . --automation-write-root .` | automation roots |
| pdfcraft | `mcp --automation-read-root . --automation-write-root .` | automation roots |
| filmcraft | `mcp` | bare — headless or `--bridge` |
| lightcraft | `mcp` | bare — session flags only |
| effectcraft | `mcp --automation-read-root . --automation-write-root .` | automation roots |
| soundcraft | `mcp --automation-read-root . --automation-write-root .` | automation roots |
| texturecraft | `mcp --read-root . --write-root .` | short form, **no** `automation-` prefix |
| materialcraft | `mcp --read-root . --write-root .` | short form, same dialect as texturecraft |
| mailcraft | `mcp --files . --allow mailbox` | `--files DIR` — file sandbox; template also passes `--allow mailbox` so the agent can open mailbox files (send/delete/accounts/settings/input stay gated) |
| craftanything | `mcp` | bare — `--allow-run` is code-execution consent, not a path gate |
| cadcraft | `mcp --automation-read-root . --automation-write-root .` | guessed, unverified — app not installed here |
| designcraft | `mcp --automation-read-root . --automation-write-root .` | guessed, unverified — app not installed here |
| figcraft | `mcp --automation-read-root . --automation-write-root .` | guessed, unverified — app not installed here |
| anicraft | `mcp --automation-read-root . --automation-write-root .` | automation roots — **both required**; bare `mcp` exits with code 2 |
| nightly_loopcraft | `mcp` | bare — nightly-only app (`loopcraft-cli mcp` per upstream README); no root flags documented. The nightly portable zip currently ships the GUI binary only, with no `loopcraft-cli` to launch |
| nightly_stencilcraft | `mcp` | bare — nightly-only app (`stencilcraft-cli mcp` stdio per upstream `docs/mcp.md`; optional `--control <port>` bridge to the GUI, not passed here); no root flags documented |
| notecraft | `mcp` | bare — community app (`notecraft-cli mcp` stdio; verified locally against v0.0.34: `initialize` + `tools/list` → 10 tools; optional `--connect`/`--notebooks`, not passed); no root flags needed |

Those three are not in the template right now (not installed here — add an entry when you install one). If you install one, confirm its flags first with `<cli> mcp --help`, add its entry to the template with the flags above (correct them if they differ), then re-run the installer to include it in your global config with the discovered path. (`solvecraft-cli.exe` exists on disk but prints "deprecated, use solidcraft-cli", so it has no entry.)

Two layout notes for AniCraft: its CLI lives in the suite folder (`C:\Program Files\ArtCraft\AniCraft\anicraft-cli.exe`), not in a `C:\Program Files\AniCraft\` of its own — discovery handles both layouts (registry `InstallDir` on Windows points into the suite folder, and the well-known roots probe the `ArtCraft\` subfolder), so no special-casing is needed. Its server also takes an optional document argument — `mcp` opens an empty one, `mcp --sample` opens the bundled sample, `mcp scene.anicraft` opens yours — but that is separate from the file roots: the template supplies both required roots and no document argument.

---

## App sources on GitHub

Almost everything official lives under [@storytold](https://github.com/storytold) (the ArtCraft org, [getartcraft.com](https://getartcraft.com)) — each app has its own repo with releases, docs and an issue tracker. The exceptions are SolidCraft, a community app by [Tangency Labs](https://github.com/tangency-labs), and MailCraft, a community app ([ZIDAN44/mailcraft](https://github.com/ZIDAN44/mailcraft)). This config repo itself is [xevilmaxx/ArtCraftMCP](https://github.com/xevilmaxx/ArtCraftMCP).

| App | GitHub repo | Report a bug (#) |
| --- | ----------- | ---------------- |
| wordcraft | [storytold/wordcraft](https://github.com/storytold/wordcraft) | [#issues](https://github.com/storytold/wordcraft/issues) |
| vectorcraft | [storytold/vectorcraft](https://github.com/storytold/vectorcraft) | [#issues](https://github.com/storytold/vectorcraft/issues) |
| solidcraft | [tangency-labs/solidcraft](https://github.com/tangency-labs/solidcraft) (community app) | [#issues](https://github.com/tangency-labs/solidcraft/issues) |
| photocraft | [storytold/photocraft](https://github.com/storytold/photocraft) | [#issues](https://github.com/storytold/photocraft/issues) |
| gridcraft | [storytold/gridcraft](https://github.com/storytold/gridcraft) | [#issues](https://github.com/storytold/gridcraft/issues) |
| deckcraft | [storytold/deckcraft](https://github.com/storytold/deckcraft) | [#issues](https://github.com/storytold/deckcraft/issues) |
| pdfcraft | [storytold/pdfcraft](https://github.com/storytold/pdfcraft) | [#issues](https://github.com/storytold/pdfcraft/issues) |
| filmcraft | [storytold/filmcraft](https://github.com/storytold/filmcraft) | [#issues](https://github.com/storytold/filmcraft/issues) |
| lightcraft | [storytold/lightcraft](https://github.com/storytold/lightcraft) | [#issues](https://github.com/storytold/lightcraft/issues) |
| effectcraft | [storytold/effectcraft](https://github.com/storytold/effectcraft) | [#issues](https://github.com/storytold/effectcraft/issues) |
| soundcraft | [storytold/soundcraft](https://github.com/storytold/soundcraft) | [#issues](https://github.com/storytold/soundcraft/issues) |
| texturecraft | [storytold/texturecraft](https://github.com/storytold/texturecraft) | [#issues](https://github.com/storytold/texturecraft/issues) |
| materialcraft | [storytold/materialcraft](https://github.com/storytold/materialcraft) | [#issues](https://github.com/storytold/materialcraft/issues) |
| mailcraft | [ZIDAN44/mailcraft](https://github.com/ZIDAN44/mailcraft) (community app) | [#issues](https://github.com/ZIDAN44/mailcraft/issues) |
| craftanything | [storytold/craft-anything](https://github.com/storytold/craft-anything) | [#issues](https://github.com/storytold/craft-anything/issues) |
| cadcraft | [storytold/cadcraft](https://github.com/storytold/cadcraft) | [#issues](https://github.com/storytold/cadcraft/issues) |
| designcraft | [storytold/designcraft](https://github.com/storytold/designcraft) | [#issues](https://github.com/storytold/designcraft/issues) |
| figcraft | [storytold/figcraft](https://github.com/storytold/figcraft) | [#issues](https://github.com/storytold/figcraft/issues) |
| anicraft | [storytold/anicraft](https://github.com/storytold/anicraft) | [#issues](https://github.com/storytold/anicraft/issues) |
| nightly_loopcraft | [storytold/loopcraft](https://github.com/storytold/loopcraft) | [#issues](https://github.com/storytold/loopcraft/issues) |
| nightly_stencilcraft | [storytold/stencilcraft](https://github.com/storytold/stencilcraft) | [#issues](https://github.com/storytold/stencilcraft/issues) |
| notecraft | [AlienTechSoftware/notecraft](https://github.com/AlienTechSoftware/notecraft) (community app) | [#issues](https://github.com/AlienTechSoftware/notecraft/issues) |

Also useful: [storytold/artcraft](https://github.com/storytold/artcraft) (the AI studio) and [storytold/craft-launcher](https://github.com/storytold/craft-launcher) (the app launcher). Found a wrong flag or a new app release that changed the CLI? Open an issue in the app's repo above, or in [this repo](https://github.com/xevilmaxx/ArtCraftMCP/issues).

---

## File access, simply explained

Each headless server is **sandboxed**: with no root flag it can't read or write your project files (symptom: SolidCraft saves landing in `Temp\solidcraft-mcp-…` with "Save to Downloads is blocked"). The template grants access with `"."`:

- **Portable** — no `C:\Users\<You>` inside, works for every user and checkout.
- **Follows you** — `"."` means "wherever you launched OpenCode".
- **Recursive** — subfolders like `.\projects\designs\part1.sc` are covered.
- **Repeatable** — most CLIs accept the flag more than once for several folders.

Need wider access? Replace `"."` with an absolute folder on the servers you want to widen. Prefer the smallest scope that works.

**AniCraft needs both roots too.** Its `mcp` server refuses to start without `--automation-read-root` and `--automation-write-root` (bare `mcp` exits with code 2: "the following required arguments were not provided"). The template passes `"."` for both. Read roots are repeatable; there is only one write root. As with the other apps, keep work inside the launch folder or widen that server's roots deliberately. Its own guard for destructive commands is the `confirm: true` they demand before replacing a file.

---

## Usage

```bat
opencode
opencode mcp list
opencode run "Export the current VectorCraft canvas to SVG"
opencode run --quiet "Parse input vectors from build/out.svg and feed coordinates to the cutting engine RPC on localhost:9000"
```

Headless, without MCP:

```bat
wordcraft-cli run --file doc.docx --cmd "caret.docEnd" --save out.docx --print
rem (or the absolute path printed by -DiscoverOnly / --discover-only if the CLI is not on PATH)
```

---

## Troubleshooting

<details>
<summary><strong><code>opencode isn't installed or isn't on your PATH</code></strong></summary>

Run `opencode --version` in a **new** terminal. "Not recognized" means OpenCode isn't installed or its folder isn't in system `PATH`. If it works in a terminal but not inside your editor or the Craft Anything extension, **restart the IDE** — it inherited the old environment. Some extensions also have a setting for the explicit opencode binary path.

</details>

<details>
<summary><strong><code>'wordcraft-mcp-executable' is not recognized…</code></strong></summary>

That name is a placeholder from generic docs — no such binary exists. Point `command[0]` at the real CLI: either the bare name (`"wordcraft-cli"`, resolved via `PATH`) or the absolute path the installer discovered for you (run `-DiscoverOnly` / `--discover-only` to see it). Keep each argument as its own JSON array element, especially paths with spaces.

</details>

<details>
<summary><strong>Every server shows <code>✗ failed … unknown option '--allow-path'</code></strong></summary>

`--allow-path` is SolidCraft-only. The other CLIs reject it (craft-anything even suggests `--allow-run`, which is unrelated — it gates code execution, not folders). Fix: use this repo's `opencode.json`, which carries the per-app flags from the [matrix](#compatibility-matrix), re-run the installer, then `opencode mcp list`.

</details>

<details>
<summary><strong><code>anicraft failed: the following required arguments were not provided</code></strong></summary>

AniCraft's `mcp` server requires **both** `--automation-read-root` and `--automation-write-root`; a bare `mcp` exits with code 2. Older configs (including earlier versions of this template) used the bare form. Fix: use this repo's `opencode.json`, which passes both roots as `"."`, re-run the installer, then `opencode mcp list`. The optional document argument (`--sample` or a `.anicraft` file) is separate from the roots.

</details>

<details>
<summary><strong>Saves land in <code>Temp</code>, destination "blocked"</strong></summary>

The server's sandbox doesn't include your destination. Either launch OpenCode in the destination's parent (roots are `"."`), or add that folder as a root flag for the server, then restart OpenCode so the server respawns with the new flags.

</details>

<details>
<summary><strong>Port already in use (<code>opencode mcp list</code>, <code>opencode reload</code>) / shows nothing</strong></summary>

A stale `opencode` background service is holding managed-service port 28894, so any command needing the service fails with `Failed to start server. Is port 28894 in use?`. Right after killing it, the first command may briefly say `No MCP servers configured` while the service reboots — just run it again. Find the squatter and stop just that process:

```bat
powershell -NoProfile -Command "Get-NetTCPConnection -LocalPort 28894 | Select-Object OwningProcess"
taskkill /F /PID <that-number>
opencode mcp list
```

</details>

<details>
<summary><strong>Server missing from <code>mcp list</code> / <code>○ disabled</code> (or <code>✗ failed: The system cannot find the path specified</code>)</strong></summary>

Missing from the list means either the app has no entry in the template (cadcraft, designcraft, figcraft and the nightly-only LoopCraft/StencilCraft aren't listed until they are installed with a CLI — add an entry, see the [matrix](#compatibility-matrix)), or the installer did not find its CLI on this machine by any discovery source and omitted it from your global config (see [How the installer finds your apps](#how-the-installer-finds-your-apps) for the full list). Install or build the app, add its template entry if needed, and re-run the installer to include it, enabled, with its discovered absolute path. If you still see `✗ failed` instead, your config predates this policy: re-run the installer to refresh the entries and prune the missing ones. To see exactly what discovery finds (and where each server would point) without touching your config:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File merge-opencode-config.ps1 -DiscoverOnly
```

```sh
./merge-opencode-config.sh --discover-only
```

</details>

<details>
<summary><strong>MCP points at the wrong build (stale <code>target\debug</code>, old checkout, nightly instead of release)</strong></summary>

Developer builds are only probed in dev modes, and `release` is always probed before `debug` — but an explicit `-DeveloperBuilds`/`--developer-builds` run, an `ARTCRAFT_DEV_BUILDS*` variable, an `ARTCRAFT_<SERVER>_CLI` override, or a dev folder on `PATH` (Windows `CliOnPath`, or a `target\release` you added yourself) will win over the installed build, by design. Check with `-DiscoverOnly` / `--discover-only` which source won, then: drop the dev flags/env vars and re-run for installed builds, or use `-DeveloperBuildsOnly` / `--developer-builds-only` with `-DevRoots` / `--dev-roots` pointing at the checkout you actually want, and rebuild it (`cargo build --release --bin <cli>`).

</details>

<details>
<summary><strong>Linux: <code>python3 not found</code> / <code>permission denied</code> / app installed via <code>.deb</code> not found</strong></summary>

`merge-opencode-config.sh` needs `python3` on `PATH` (e.g. `sudo apt install python3`) and the execute bit (`chmod +x install-opencode-config.sh merge-opencode-config.sh` after a fresh clone without preserved modes). If an app installed through a package/AppImage is reported `(not found)`, run `./merge-opencode-config.sh --discover-only` and check: is the `<app>-cli` binary on `PATH` (`command -v wordcraft-cli`)? Does its `.desktop` file's `Exec=` live next to a `<app>-cli`? Is the AppImage under `~/Applications`? As a fallback, set the override explicitly, e.g. `export ARTCRAFT_WORDCRAFT_CLI=/opt/WordCraft/wordcraft-cli`, then re-run the installer.

</details>

<details>
<summary><strong>My <code>blender</code> server / model settings disappeared</strong></summary>

That was the old installer, which **overwrote** the global file. The current one **merges** and writes a timestamped `.bak` first. Restore from the `.bak` next to your global config, then run the new installer.

</details>

---

## References

- OpenCode config & precedence (`~/.config/opencode/opencode.json`, project `opencode.json`, `OPENCODE_CONFIG` overrides) — [opencode.ai/docs/config](https://opencode.ai/docs/config/)
- MCP servers (`type: local` + `command`, optional `cwd` / `environment` / `timeout`) — [opencode.ai/docs/mcp-servers](https://opencode.ai/docs/mcp-servers/)
- The `--allow-path`-everywhere claim from an earlier AI troubleshooting thread is **wrong** — the 17 template entries in the [matrix](#compatibility-matrix) were verified exe-by-exe (cadcraft/designcraft/figcraft, not currently in the template, use the most common flag family as a guess, and the nightly_loopcraft/nightly_stencilcraft bare `mcp` forms come from their upstream docs — the LoopCraft nightly zip ships no CLI to probe), and `opencode mcp list` reports every installed server connected, with not-installed apps absent from the config entirely.
