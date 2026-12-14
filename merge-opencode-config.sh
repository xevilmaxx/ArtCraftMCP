#!/usr/bin/env bash
# =====================================================================
#  ###  ####  #####  #### ####   ###  ##### ##### #   #  #### #### 
# #   # #   #   #   #     #   # #   # #       #   ## ## #     #   #
# #   # #   #   #   #     #   # #   # #       #   # # # #     #   #
# ##### ####    #   #     ####  ##### ####    #   #   # #     #### 
# #   # # #     #   #     # #   #   # #       #   #   # #     #    
# #   # #  #    #    #### #  #  #   # #       #   #   #  #### #    
# =====================================================================
#   Creator    : xevilmaxx
#   Avatar     : https://github.com/xevilmaxx.png
#   GitHub     : https://github.com/xevilmaxx
#   Repository : https://github.com/xevilmaxx/ArtCraftMCP
#   Purpose    : Drive your ArtCraft apps with OpenCode over MCP
# =====================================================================
#
# merge-opencode-config.sh - Linux counterpart of merge-opencode-config.ps1
#
# Merges the repo template (all suite ArtCraft MCP servers) into the user's
# global opencode.json WITHOUT deleting anything the user already has
# (e.g. a "blender" server, "model"/"small_model", plugins).
#
# Discovery: no install path is hardcoded. For every template server the CLI
# executable is located on this machine, in this order (first hit wins):
#   1. environment override  ARTCRAFT_<SERVER>_CLI   (explicit path)
#   2. PATH                  (command -v <cli>)
#   3. ArtCraft Launcher settings (~/.config/ai.storyteller.artcraft-launcher/
#      data/app.ron, install_locations root / per_app)
#   4. .desktop entries      (Exec=/TryExec= target's sibling <cli>)
#   5. well-known roots      /usr/bin, /usr/local/bin, ~/.local/bin, /opt,
#                            ~/Applications (AppImages), and the launcher's
#                            Flatpak-sandbox app folder
#   6. the template's own command[0], if it is an absolute path that exists
# Servers found this way are enabled with the discovered absolute path.
# Servers not found are omitted from the config entirely (any stale entry
# from an earlier merge is pruned): no placeholders for apps that are not
# installed. Re-running after installing/building an app includes it.
# Progress is printed per app as a block (name, indented found path, blank
# line), with a braille loader line ([n/total] name searching ... Ns) on
# stderr while scanning.
# The template's own command[0] values (Windows default layout) are treated
# as last-resort candidates only; discovery above is authoritative.
# nightly_ prefix: template servers named nightly_<app> (nightly_loopcraft,
# nightly_stencilcraft) are nightly-only programs. They ship disabled in the
# template and resolve ONLY from launcher nightly folders/AppImages, cargo
# dev builds (dev modes) and PATH/env - never from a stable installed build.
# When their CLI is found they are included enabled; otherwise omitted.
#
# Developer builds are opt-in (never picked over an installed build unless
# you ask):
#   --developer-builds         also probe cargo checkouts (target/release
#                              first, then target/debug), $CARGO_TARGET_DIR and
#                              the conventional checkout parents under $HOME;
#                              dev builds WIN over installed builds.
#   --developer-builds-only    ONLY developer builds are considered (plus the
#                              env override and PATH); installed builds ignored.
#   --dev-roots DIR            extra checkout / target roots to probe
#                              (repeatable, or ARTCRAFT_DEV_ROOTS, ':' separated).
#   --discover-only            print server -> source -> path and exit without
#                              touching the global config (no backup, no write).
#
# Requires python3 (checked below). Exit code 0 = merged (or already up to
# date), non-zero = failed, global untouched (a .bak timestamp copy is
# written before any write).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PYTHON_BIN="$(command -v python3 || command -v python || true)"
if [ -z "$PYTHON_BIN" ]; then
  echo "ERROR: python3 not found on PATH." >&2
  echo "Install it first (e.g. sudo apt install python3), or merge sample_opencode.json by hand (see README)." >&2
  exit 1
fi

"$PYTHON_BIN" - "$SCRIPT_DIR" "$@" <<'PYEOF'
import datetime
import json
import os
import re
import shutil
import sys
import time

script_dir = sys.argv[1]
args = sys.argv[2:]

# ---------------------------------------------------------------------------
# Arguments (flags mirror merge-opencode-config.ps1)
# ---------------------------------------------------------------------------
repo = None
global_path = None
developer_builds = False
developer_builds_only = False
dev_roots_arg = []
discover_only = False

truthy = ("1", "true", "yes")
if os.environ.get("ARTCRAFT_DEV_BUILDS_ONLY", "").lower() in truthy:
    developer_builds_only = True
if os.environ.get("ARTCRAFT_DEV_BUILDS", "").lower() in truthy:
    developer_builds = True
if os.environ.get("ARTCRAFT_DEV_ROOTS"):
    dev_roots_arg = [p for p in os.environ["ARTCRAFT_DEV_ROOTS"].split(os.pathsep) if p]

i = 0
while i < len(args):
    a = args[i]
    if a == "--repo" and i + 1 < len(args):
        repo = args[i + 1]; i += 2
    elif a == "--global-path" and i + 1 < len(args):
        global_path = args[i + 1]; i += 2
    elif a == "--developer-builds":
        developer_builds = True; i += 1
    elif a == "--developer-builds-only":
        developer_builds_only = True; i += 1
    elif a == "--dev-roots" and i + 1 < len(args):
        dev_roots_arg.extend(p for p in args[i + 1].split(os.pathsep) if p); i += 2
    elif a == "--discover-only":
        discover_only = True; i += 1
    elif a in ("-h", "--help"):
        print("Usage: merge-opencode-config.sh [--repo FILE] [--global-path FILE]")
        print("       [--developer-builds | --developer-builds-only] [--dev-roots DIR]")
        print("       [--discover-only]")
        sys.exit(0)
    else:
        print(f"ERROR: unknown or incomplete argument: {a}", file=sys.stderr)
        sys.exit(1)

if developer_builds_only:
    developer_builds = True

if not repo:
    repo = os.path.join(script_dir, "sample_opencode.json")
if not global_path:
    config_home = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    global_path = os.path.join(config_home, "opencode", "opencode.json")

# ---------------------------------------------------------------------------
# Suite metadata: cli, gui, launcher app id, display/install folder name
# ---------------------------------------------------------------------------
SUITE = {
    "wordcraft":     dict(cli="wordcraft-cli",     gui="wordcraft",     launcher_id="wordcraft",     display="WordCraft"),
    "vectorcraft":   dict(cli="vectorcraft-cli",   gui="vectorcraft",   launcher_id="vectorcraft",   display="VectorCraft"),
    "solidcraft":    dict(cli="solidcraft-cli",    gui="solidcraft",    launcher_id="solidcraft",    display="SolidCraft"),
    "photocraft":    dict(cli="photocraft-cli",    gui="photocraft",    launcher_id="photocraft",    display="PhotoCraft"),
    "gridcraft":     dict(cli="gridcraft-cli",     gui="gridcraft",     launcher_id="gridcraft",     display="GridCraft"),
    "deckcraft":     dict(cli="deckcraft-cli",     gui="deckcraft",     launcher_id="deckcraft",     display="DeckCraft"),
    "pdfcraft":      dict(cli="pdfcraft-cli",      gui="pdfcraft",      launcher_id="pdfcraft",     display="PdfCraft"),
    "filmcraft":     dict(cli="filmcraft-cli",     gui="filmcraft",     launcher_id="filmcraft",    display="FilmCraft"),
    "lightcraft":    dict(cli="lightcraft-cli",    gui="lightcraft",    launcher_id="lightcraft",    display="LightCraft"),
    "effectcraft":   dict(cli="effectcraft-cli",   gui="effectcraft",   launcher_id="effectcraft",  display="EffectCraft"),
    "soundcraft":    dict(cli="soundcraft-cli",    gui="soundcraft",    launcher_id="soundcraft",   display="SoundCraft"),
    "texturecraft":  dict(cli="texturecraft-cli",  gui="texturecraft",  launcher_id="texturecraft", display="TextureCraft"),
    "materialcraft": dict(cli="materialcraft-cli", gui="materialcraft", launcher_id="materialcraft", display="MaterialCraft"),
    "mailcraft":     dict(cli="mailcraft-cli",     gui="mailcraft",     launcher_id="mailcraft",    display="MailCraft"),
    "craftanything": dict(cli="craft-anything-cli", gui="craft-anything", launcher_id="craft-anything", display="Craft Anything"),
    "cadcraft":      dict(cli="cadcraft-cli",      gui="cadcraft",      launcher_id="cadcraft",     display="CADCraft"),
    "designcraft":   dict(cli="designcraft-cli",   gui="designcraft",   launcher_id="designcraft",  display="DesignCraft"),
    "figcraft":      dict(cli="figcraft-cli",      gui="figcraft",      launcher_id="figcraft",     display="FigCraft"),
    "anicraft":      dict(cli="anicraft-cli",      gui="anicraft",      launcher_id="anicraft",     display="AniCraft"),
    "loopcraft":     dict(cli="loopcraft-cli",     gui="loopcraft",     launcher_id="loopcraft",    display="LoopCraft"),
    "stencilcraft":  dict(cli="stencilcraft-cli",  gui="stencilcraft",  launcher_id="stencilcraft", display="StencilCraft"),
    "notecraft":     dict(cli="notecraft-cli",     gui="notecraft",     launcher_id="notecraft",    display="NoteCraft"),
}

def is_executable(path):
    return bool(path) and os.path.isfile(path) and os.access(path, os.X_OK)

def ron_unescape(s):
    if s is None:
        return s
    return s.replace("\\\\", "\\").replace('\\"', '"')

def get_launcher_locations():
    """Parse install_locations (root / per_app) from the ArtCraft Launcher
    settings file. app.ron looks like JSON but is not always strict JSON, so
    the "settings" string is extracted tolerantly (same as the .ps1)."""
    result = {"root": None, "per_app": {}}
    config_home = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    candidates = [
        os.path.join(config_home, "ai.storyteller.artcraft-launcher", "data", "app.ron"),
        os.path.expanduser("~/.var/app/ai.storyteller.artcraft-launcher/config/ai.storyteller.artcraft-launcher/data/app.ron"),
    ]
    for f in candidates:
        if not os.path.isfile(f):
            continue
        try:
            with open(f, encoding="utf-8", errors="replace") as fh:
                raw = fh.read()
            m = re.search(r'"settings"\s*:\s*"((?:\\.|[^"\\])*)"', raw)
            if not m:
                continue
            settings = json.loads('"' + m.group(1) + '"')
            rm = re.search(r'root\s*:\s*Some\("((?:\\.|[^"\\])*)"\)', settings)
            if rm:
                result["root"] = ron_unescape(rm.group(1))
            pm = re.search(r'per_app\s*:\s*\{([^}]*)\}', settings)
            if pm:
                for em in re.finditer(r'"([^"]+)"\s*:\s*"((?:\\.|[^"\\])*)"', pm.group(1)):
                    result["per_app"][em.group(1)] = ron_unescape(em.group(2))
            return result
        except Exception as e:
            print(f"WARNING: could not parse ArtCraft Launcher settings ({f}): {e}", file=sys.stderr)
            return result
    return result

launcher_locations = get_launcher_locations()

def get_dev_roots():
    if dev_roots_arg:
        roots = list(dev_roots_arg)
    else:
        roots = []
        if os.environ.get("CARGO_TARGET_DIR"):
            roots.append(os.environ["CARGO_TARGET_DIR"])
        home = os.path.expanduser("~")
        for parent in ("source/repos", "src", "repos", "projects"):
            roots.append(os.path.join(home, parent))
    seen = []
    for r in roots:
        if r and r not in seen:
            seen.append(r)
    return seen

def get_candidates(server_name, meta, cli_leaf, template_command0, is_nightly=False, base_name=None):
    cli = cli_leaf
    base_name = base_name or server_name
    buckets = {"env": [], "dev": [], "nightly": [], "path": [], "installed": []}
    seen = set()

    def add(bucket, path, source):
        if not path:
            return
        path = os.path.normpath(os.path.expanduser(path))
        if path in seen:
            return
        seen.add(path)
        buckets[bucket].append((path, source))

    def folder_variants(folder, source):
        for rel in (cli,
                    os.path.join(meta["display"], cli),
                    os.path.join("ArtCraft", meta["display"], cli),
                    os.path.join(meta["launcher_id"], cli)):
            add("installed", os.path.join(folder, rel), source)

    # 1. Explicit per-server environment override.
    env_name = "ARTCRAFT_" + server_name.upper() + "_CLI"
    env_path = os.environ.get(env_name)
    if env_path:
        if is_executable(os.path.expanduser(env_path)):
            add("env", env_path, "env")
        else:
            print(f"WARNING: {env_name} is set but not found/non-executable: {env_path} (falling back to discovery)", file=sys.stderr)

    # Developer builds (cargo checkouts; release before debug).
    if developer_builds:
        dev_rels = [
            cli,
            os.path.join("target", "release", cli),
            os.path.join("release", cli),
            os.path.join("src-tauri", "target", "release", cli),
            os.path.join(meta["launcher_id"], "target", "release", cli),
            os.path.join(meta["display"], "target", "release", cli),
            os.path.join(meta["launcher_id"], "src-tauri", "target", "release", cli),
            os.path.join(meta["display"], "src-tauri", "target", "release", cli),
            os.path.join("target", "debug", cli),
            os.path.join("debug", cli),
            os.path.join("src-tauri", "target", "debug", cli),
            os.path.join(meta["launcher_id"], "target", "debug", cli),
            os.path.join(meta["display"], "target", "debug", cli),
        ]
        for root in get_dev_roots():
            for rel in dev_rels:
                add("dev", os.path.join(root, rel), "dev-build")

    # Nightly installs (launcher nightly AppImages/tarballs): probed in every
    # mode, but ONLY for nightly_-prefixed servers, which must never resolve
    # to a stable installed build.
    if is_nightly:
        home = os.path.expanduser("~")
        nightly_paths = [
            os.path.join(home, "Applications", cli),
            os.path.join(home, "Applications", meta["display"], cli),
            os.path.expanduser(f"~/.var/app/ai.storyteller.artcraft-launcher/data/artcraft-launcher/apps/{meta['launcher_id']}/{cli}"),
            os.path.expanduser(f"~/.var/app/ai.storyteller.artcraft-launcher/data/artcraft-launcher/apps/{base_name}/{cli}"),
        ]
        for p in nightly_paths:
            add("nightly", p, "dev-nightly")
        apps_dir = os.path.join(home, "Applications")
        if os.path.isdir(apps_dir):
            try:
                for name in sorted(os.listdir(apps_dir)):
                    low = name.lower()
                    if meta["launcher_id"] in low and "cli" in low:
                        add("nightly", os.path.join(apps_dir, name), "dev-nightly")
            except OSError:
                pass

    # 2. PATH.
    found_on_path = shutil.which(cli)
    if found_on_path:
        add("path", found_on_path, "PATH")

    if not developer_builds_only and not is_nightly:
        # 3. ArtCraft Launcher settings (per-app folder first, then default root).
        folders = []
        for key in (meta["launcher_id"], server_name):
            if key in launcher_locations["per_app"]:
                folders.append((launcher_locations["per_app"][key], "launcher-per-app"))
        if launcher_locations["root"]:
            folders.append((launcher_locations["root"], "launcher-root"))
        for folder, source in folders:
            folder_variants(folder, source)

        # 4. .desktop entries (system .deb/.rpm installs and AppImages with
        #    desktop integration): the CLI sits next to the GUI Exec target.
        data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
        desktop_dirs = [
            os.path.join(data_home, "applications"),
            "/usr/local/share/applications",
            "/usr/share/applications",
        ]
        for d in desktop_dirs:
            if not os.path.isdir(d):
                continue
            try:
                names = sorted(os.listdir(d))
            except OSError:
                continue
            for name in names:
                if not name.endswith(".desktop"):
                    continue
                try:
                    with open(os.path.join(d, name), encoding="utf-8", errors="replace") as fh:
                        content = fh.read()
                except OSError:
                    continue
                for line in content.splitlines():
                    ls = line.strip()
                    if ls.startswith("Exec=") or ls.startswith("TryExec="):
                        value = ls.split("=", 1)[1].strip()
                        tokens = [t for t in re.split(r"\s+", value) if t and not t.startswith("%")]
                        if not tokens:
                            continue
                        exe = tokens[0].strip('"')
                        leaf = os.path.basename(exe)
                        if leaf in (meta["gui"], cli) or meta["launcher_id"] in exe:
                            bindir = os.path.dirname(os.path.expanduser(exe))
                            if bindir:
                                add("installed", os.path.join(bindir, cli), "desktop-file")
                            if leaf == cli:
                                add("installed", exe, "desktop-file")

        # 5. Well-known roots.
        home = os.path.expanduser("~")
        well_known = [
            os.path.join("/usr/bin", cli),
            os.path.join("/usr/local/bin", cli),
            os.path.join(home, ".local", "bin", cli),
            os.path.join("/opt", meta["display"], cli),
            os.path.join("/opt", meta["launcher_id"], cli),
            os.path.join("/opt", cli),
            os.path.join(home, "Applications", cli),
            os.path.join(home, "Applications", meta["display"], cli),
            # ArtCraft Launcher inside its own Flatpak sandbox unpacks tarball
            # installs here (see the launcher README).
            os.path.expanduser(f"~/.var/app/ai.storyteller.artcraft-launcher/data/artcraft-launcher/apps/{meta['launcher_id']}/{cli}"),
            os.path.expanduser(f"~/.var/app/ai.storyteller.artcraft-launcher/data/artcraft-launcher/apps/{server_name}/{cli}"),
        ]
        for p in well_known:
            add("installed", p, "well-known")
        apps_dir = os.path.join(home, "Applications")
        if os.path.isdir(apps_dir):
            try:
                for name in sorted(os.listdir(apps_dir)):
                    low = name.lower()
                    if meta["launcher_id"] in low and "cli" in low:
                        add("installed", os.path.join(apps_dir, name), "well-known")
            except OSError:
                pass

        # 6. The template's own absolute path (custom templates keep working).
        if template_command0 and os.path.isabs(template_command0):
            add("installed", template_command0, "template")

    if is_nightly:
        ordered = buckets["env"]
        if developer_builds:
            ordered += buckets["dev"]
        ordered += buckets["nightly"] + buckets["path"]
    elif developer_builds_only:
        ordered = buckets["env"] + buckets["dev"] + buckets["path"]
    elif developer_builds:
        ordered = buckets["env"] + buckets["dev"] + buckets["path"] + buckets["installed"]
    else:
        ordered = buckets["env"] + buckets["path"] + buckets["installed"]
    return ordered

# ---------------------------------------------------------------------------
# Load the repo template
# ---------------------------------------------------------------------------
if not os.path.isfile(repo):
    print(f"ERROR: repo template not found: {repo}", file=sys.stderr)
    sys.exit(1)

with open(repo, encoding="utf-8") as fh:
    repo_json = json.load(fh)

servers = (repo_json.get("mcp") or {}).get("servers")
if not isinstance(servers, dict):
    print(f"ERROR: repo template has no mcp.servers: {repo}", file=sys.stderr)
    sys.exit(1)

# ---------------------------------------------------------------------------
# Discover every repo server
# ---------------------------------------------------------------------------
# Loader line on stderr (skipped when not a TTY) so a long scan never looks
# frozen: a braille frame + "[n/total] name searching ... Ns" per app, then
# cleared; the result block goes to stdout below.
_spin_frames = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
_spin_idx = 0
_discover_started = time.time()

def show_loader(idx, name):
    global _spin_idx
    if not sys.stderr.isatty():
        return
    frame = _spin_frames[_spin_idx % len(_spin_frames)]
    _spin_idx += 1
    elapsed = int(time.time() - _discover_started)
    sys.stderr.write(f"\r{frame} [{idx}/{len(servers)}] {name} searching ... {elapsed}s".ljust(72))
    sys.stderr.flush()

def clear_loader():
    if not sys.stderr.isatty():
        return
    sys.stderr.write("\r" + " " * 72 + "\r")
    sys.stderr.flush()

discovered = {}
for idx, (name, value) in enumerate(servers.items(), 1):
    command = value.get("command") if isinstance(value, dict) else None
    template_command0 = str(command[0]) if command else None
    # nightly_-prefixed servers use the base app's metadata but resolve only
    # from nightly/dev sources (see get_candidates).
    base_name = name[len("nightly_"):] if name.startswith("nightly_") else name
    is_nightly = base_name != name
    meta = SUITE.get(base_name)
    meta_known = meta is not None
    if meta is None:
        leaf = os.path.basename(template_command0 or name)
        if leaf.lower().endswith(".exe"):
            leaf = leaf[:-4]
        meta = dict(cli=leaf, gui=leaf, launcher_id=name, display=name)
    cli_leaf = meta["cli"]
    show_loader(idx, name)
    found = None
    for path, source in get_candidates(name, meta, cli_leaf, template_command0, is_nightly, base_name):
        if is_executable(path):
            found = (path, source)
            break
    discovered[name] = dict(found=found, cli_leaf=cli_leaf, meta_known=meta_known,
                            template_command0=template_command0)
    # Result block per app: name, indented found path, blank line.
    clear_loader()
    print(f"[{idx}/{len(servers)}] {name}", flush=True)
    if found:
        print(f"  found: {found[0]} ({found[1]})", flush=True)
    else:
        print("  not found", flush=True)
    print(flush=True)

print(f"Discovery complete in {time.time() - _discover_started:.1f}s")
print()

if discover_only:
    roots = "; ".join(get_dev_roots())
    if developer_builds_only:
        print(f"Mode: developer builds ONLY (installed builds ignored); dev roots: {roots}")
    elif developer_builds:
        print(f"Mode: developer builds preferred; dev roots: {roots}")
    else:
        print("Mode: installed builds only (add --developer-builds or --developer-builds-only to probe developer builds)")
    sys.exit(0)

# ---------------------------------------------------------------------------
# Load the existing global config (JSONC: strip full-line // comments)
# ---------------------------------------------------------------------------
global_obj = {}
if os.path.isfile(global_path):
    try:
        with open(global_path, encoding="utf-8") as fh:
            raw = fh.read()
        cleaned_lines = [ln for ln in raw.splitlines() if not ln.lstrip().startswith("//")]
        cleaned = "\n".join(cleaned_lines)
        global_obj = json.loads(cleaned) if cleaned.strip() else {}
        if not isinstance(global_obj, dict):
            global_obj = {}
    except Exception:
        print(f"ERROR: existing global config is not valid JSON/JSONC, refusing to touch it: {global_path}", file=sys.stderr)
        sys.exit(1)

# Timestamped backup before any write.
if os.path.isfile(global_path):
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    bak = f"{global_path}.{stamp}.bak"
    shutil.copyfile(global_path, bak)
    print(f"Backup: {bak}")

if not isinstance(global_obj.get("mcp"), dict):
    global_obj["mcp"] = {}
if not isinstance(global_obj["mcp"].get("servers"), dict):
    global_obj["mcp"]["servers"] = {}

# ---------------------------------------------------------------------------
# Add or replace every repo server
# ---------------------------------------------------------------------------
installed = []
omitted = []
for name, value in servers.items():
    d = discovered[name]
    entry = json.loads(json.dumps(value))  # clone: never mutate the template
    if d["found"]:
        path, source = d["found"]
        entry["command"] = [path] + list(entry.get("command", [])[1:])
        entry.pop("disabled", None)
        installed.append(name)
        global_obj["mcp"]["servers"][name] = entry
    else:
        cmd0 = d["template_command0"] or ""
        probeable = d["meta_known"] or cmd0.lower().endswith(".exe") or os.path.isabs(cmd0)
        if probeable:
            # Not installed here: omit entirely (prune any stale entry an
            # earlier merge may have written for this template server).
            global_obj["mcp"]["servers"].pop(name, None)
            omitted.append(name)
        else:
            entry.pop("disabled", None)
            installed.append(name)
            global_obj["mcp"]["servers"][name] = entry

# Fill top-level gaps from the repo ($schema) but never clobber the user's own.
for key, value in repo_json.items():
    if key == "mcp":
        continue
    if key not in global_obj or global_obj[key] is None:
        global_obj[key] = value

os.makedirs(os.path.dirname(global_path) or ".", exist_ok=True)
with open(global_path, "w", encoding="utf-8", newline="\n") as fh:
    json.dump(global_obj, fh, indent="\t", ensure_ascii=False)
    fh.write("\n")

print(f"Installed {len(installed)} of {len(servers)} repo server(s) into {global_path}")
print(f"Installed: {', '.join(installed)}")
if developer_builds_only:
    print(f"Developer builds ONLY: installed builds were ignored; dev roots: {'; '.join(get_dev_roots())}")
elif developer_builds:
    print(f"Developer builds preferred over installed builds; dev roots: {'; '.join(get_dev_roots())}")
if omitted:
    print(f"Omitted (not found on this machine; install/build it and re-run to include): {', '.join(omitted)}")
sys.exit(0)
PYEOF
