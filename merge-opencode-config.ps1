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
# merge-opencode-config.ps1
# Merges the repo template (all suite ArtCraft MCP servers) into the user's global
# opencode.json WITHOUT deleting anything the user already has
# (e.g. a "blender" server, "model"/"small_model", plugins).
#
# Discovery: no install path is hardcoded. For every template server the CLI
# executable is located on this machine, in this order (first hit wins):
#   1. environment override  ARTCRAFT_<SERVER>_CLI   (explicit path)
#   2. PATH                  (Get-Command <cli>)
#   3. ArtCraft Launcher settings (app.ron install_locations root / per_app)
#   4. Windows registry      HKLM\SOFTWARE\<App>\InstallDir, App Paths, Uninstall
#   5. well-known roots      %ProgramFiles%, %ProgramFiles(x86)%,
#                            %LOCALAPPDATA%\Programs (incl. the ArtCraft subfolder)
#   6. the template's own command[0], if it is an absolute path that exists
# Servers found this way are enabled with the discovered absolute path.
# Servers not found are omitted from the config entirely (any stale entry
# from an earlier merge is pruned): no placeholders for apps that are not
# installed. Re-running after installing/building an app includes it.
# Discovery stops at the first source that finds each CLI. Progress is
# printed per app as a block (name, indented found path, blank line), with a
# rotating loader line ([n/total] name searching ... Ns) shown while scanning.
#
# Developer builds are opt-in (they are never picked over an installed build
# unless you ask):
#   -DeveloperBuilds        also probe cargo checkouts (target\release first,
#                           then target\debug), $CARGO_TARGET_DIR, the
#                           launcher nightly/pre-release folders, and the
#                           conventional checkout parents under your profile;
#                           dev builds WIN over installed builds.
#   -DeveloperBuildsOnly    ONLY developer builds are considered (plus the
#                           env override and PATH); installed builds ignored.
#   -DevRoots <dir>...      extra checkout / target roots to probe
#                           (env: ARTCRAFT_DEV_ROOTS, ';' separated).
#   -DiscoverOnly           print server -> source -> path and exit without
#                           touching the global config (no backup, no write).
#
# nightly_ prefix: template servers named nightly_<app> (nightly_loopcraft,
# nightly_stencilcraft) are nightly-only programs. They ship disabled in the
# template and resolve ONLY from launcher nightly/pre-release folders, cargo
# dev builds (dev modes) and PATH/env - never from a stable installed build.
# When their CLI is found they are included enabled; otherwise omitted.
#
# Usage:
#   merge-opencode-config.ps1 [-Repo <repo\sample_opencode.json>]
#                             [-GlobalPath <%USERPROFILE%\.config\opencode\opencode.json>]
#                             [-DeveloperBuilds|-DeveloperBuildsOnly] [-DevRoots <dir>...]
#                             [-DiscoverOnly]
#
# Exit code 0 = merged (or already up to date), non-zero = failed, global untouched
# (a .bak timestamp copy is written before any write).

param(
  [Parameter(Mandatory = $false)][string]$Repo,
  [Parameter(Mandatory = $false)][string]$GlobalPath,
  [Parameter(Mandatory = $false)][switch]$DeveloperBuilds,
  [Parameter(Mandatory = $false)][switch]$DeveloperBuildsOnly,
  [Parameter(Mandatory = $false)][string[]]$DevRoots,
  [Parameter(Mandatory = $false)][switch]$DiscoverOnly
)

$ErrorActionPreference = 'Stop'

if (-not $Repo) {
  if ($PSScriptRoot) { $Repo = Join-Path $PSScriptRoot 'sample_opencode.json' }
  else { $Repo = 'sample_opencode.json' }
}
if (-not $GlobalPath) {
  $GlobalPath = Join-Path $HOME '.config\opencode\opencode.json'
}

# Env toggles (switches win over env when both are given).
if ($env:ARTCRAFT_DEV_BUILDS_ONLY -match '^(1|true|yes)$') { $DeveloperBuildsOnly = $true }
if ($env:ARTCRAFT_DEV_BUILDS -match '^(1|true|yes)$') { $DeveloperBuilds = $true }
if ($DeveloperBuildsOnly) { $DeveloperBuilds = $true }
if (-not $DevRoots -and $env:ARTCRAFT_DEV_ROOTS) {
  $DevRoots = @($env:ARTCRAFT_DEV_ROOTS -split ';' | Where-Object { $_ })
}

if (-not (Test-Path -LiteralPath $Repo)) {
  Write-Error "Repo template not found: $Repo"
  exit 1
}

$repoJson = Get-Content -LiteralPath $Repo -Raw | ConvertFrom-Json
if ($null -eq $repoJson.mcp -or $null -eq $repoJson.mcp.servers) {
  Write-Error "Repo template has no mcp.servers: $Repo"
  exit 1
}

# --- suite metadata -------------------------------------------------------
# Cli        : executable leaf name without extension (wordcraft-cli)
# Gui        : GUI exe leaf without extension (wordcraft), for App Paths
# LauncherId : app id used as key in the ArtCraft Launcher settings/installed.json
# Display    : installer folder / DisplayName spelling (WordCraft, Craft Anything)
$suite = @{
  'wordcraft'     = @{ Cli = 'wordcraft-cli';     Gui = 'wordcraft';     LauncherId = 'wordcraft';     Display = 'WordCraft' }
  'vectorcraft'   = @{ Cli = 'vectorcraft-cli';   Gui = 'vectorcraft';   LauncherId = 'vectorcraft';   Display = 'VectorCraft' }
  'solidcraft'    = @{ Cli = 'solidcraft-cli';    Gui = 'solidcraft';    LauncherId = 'solidcraft';    Display = 'SolidCraft' }
  'photocraft'    = @{ Cli = 'photocraft-cli';    Gui = 'photocraft';    LauncherId = 'photocraft';    Display = 'PhotoCraft' }
  'gridcraft'     = @{ Cli = 'gridcraft-cli';     Gui = 'gridcraft';     LauncherId = 'gridcraft';     Display = 'GridCraft' }
  'deckcraft'     = @{ Cli = 'deckcraft-cli';     Gui = 'deckcraft';     LauncherId = 'deckcraft';    Display = 'DeckCraft' }
  'pdfcraft'      = @{ Cli = 'pdfcraft-cli';      Gui = 'pdfcraft';      LauncherId = 'pdfcraft';     Display = 'PdfCraft' }
  'filmcraft'     = @{ Cli = 'filmcraft-cli';     Gui = 'filmcraft';     LauncherId = 'filmcraft';    Display = 'FilmCraft' }
  'lightcraft'    = @{ Cli = 'lightcraft-cli';     Gui = 'lightcraft';    LauncherId = 'lightcraft';    Display = 'LightCraft' }
  'effectcraft'   = @{ Cli = 'effectcraft-cli';   Gui = 'effectcraft';   LauncherId = 'effectcraft';  Display = 'EffectCraft' }
  'soundcraft'    = @{ Cli = 'soundcraft-cli';    Gui = 'soundcraft';    LauncherId = 'soundcraft';   Display = 'SoundCraft' }
  'texturecraft'  = @{ Cli = 'texturecraft-cli';  Gui = 'texturecraft';  LauncherId = 'texturecraft'; Display = 'TextureCraft' }
  'materialcraft' = @{ Cli = 'materialcraft-cli'; Gui = 'materialcraft'; LauncherId = 'materialcraft'; Display = 'MaterialCraft' }
  'mailcraft'     = @{ Cli = 'mailcraft-cli';     Gui = 'mailcraft';     LauncherId = 'mailcraft';    Display = 'MailCraft' }
  'craftanything' = @{ Cli = 'craft-anything-cli'; Gui = 'craft-anything'; LauncherId = 'craft-anything'; Display = 'Craft Anything' }
  'cadcraft'      = @{ Cli = 'cadcraft-cli';      Gui = 'cadcraft';      LauncherId = 'cadcraft';     Display = 'CADCraft' }
  'designcraft'   = @{ Cli = 'designcraft-cli';   Gui = 'designcraft';   LauncherId = 'designcraft';  Display = 'DesignCraft' }
  'figcraft'      = @{ Cli = 'figcraft-cli';      Gui = 'figcraft';      LauncherId = 'figcraft';     Display = 'FigCraft' }
  'anicraft'      = @{ Cli = 'anicraft-cli';      Gui = 'anicraft';      LauncherId = 'anicraft';     Display = 'AniCraft' }
  'loopcraft'     = @{ Cli = 'loopcraft-cli';     Gui = 'loopcraft';     LauncherId = 'loopcraft';    Display = 'LoopCraft' }
  'stencilcraft'  = @{ Cli = 'stencilcraft-cli';  Gui = 'stencilcraft';  LauncherId = 'stencilcraft'; Display = 'StencilCraft' }
  'notecraft'     = @{ Cli = 'notecraft-cli';     Gui = 'notecraft';     LauncherId = 'notecraft';    Display = 'NoteCraft' }
}

function ConvertFrom-RonEscaped([string]$s) {
  if ($null -eq $s) { return $s }
  $s = $s -replace '\\\\', '\'
  $s = $s -replace '\\"', '"'
  return $s
}

function Get-LeafName([string]$s) {
  if (-not $s) { return $s }
  return (($s -split '[\\/]')[-1])
}

function Remove-ExeExtension([string]$s) {
  if ($s -like '*.exe') { return $s.Substring(0, $s.Length - 4) }
  return $s
}

# Registry access goes through the .NET API instead of the PowerShell
# registry provider: Get-ItemProperty/Test-Path on HK* drives are orders of
# magnitude slower (provider + PSObject materialization per key), which made
# a full discovery scan take most of a minute.
function Open-RegistryKey([string]$key) {
  $idx = $key.IndexOf(':')
  if ($idx -lt 1) { return $null }
  $hiveName = $key.Substring(0, $idx)
  $sub = $key.Substring($idx + 1).TrimStart('\')
  $hive = switch ($hiveName.ToUpperInvariant()) {
    'HKLM' { [Microsoft.Win32.RegistryHive]::LocalMachine }
    'HKCU' { [Microsoft.Win32.RegistryHive]::CurrentUser }
    default { return $null }
  }
  try {
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, [Microsoft.Win32.RegistryView]::Default)
    try { return $base.OpenSubKey($sub) } finally { $base.Dispose() }
  } catch { return $null }
}

function Test-RegistryKey([string]$key) {
  $rk = Open-RegistryKey $key
  if ($null -eq $rk) { return $false }
  $rk.Dispose()
  return $true
}

function Get-RegistryStringValue([string]$key, [string]$name) {
  $rk = Open-RegistryKey $key
  if ($null -eq $rk) { return $null }
  try {
    $v = $rk.GetValue($name)
    if ($null -ne $v) { return [string]$v }
  } catch { } finally { $rk.Dispose() }
  return $null
}

function Get-RegistryDefaultValue([string]$key) {
  $rk = Open-RegistryKey $key
  if ($null -eq $rk) { return $null }
  try {
    $v = $rk.GetValue($null)
    if ($null -ne $v) { return [string]$v }
  } catch { } finally { $rk.Dispose() }
  return $null
}

# PATH lookup via Get-Command, cached per leaf name (Get-Command itself
# caches directory listings for the session, so repeat lookups are cheap;
# a hand-rolled PATH walk with per-file Test-Path turned out slower).
function Find-OnPath([string]$leaf) {
  if ($script:_cmdCache.ContainsKey($leaf)) { return $script:_cmdCache[$leaf] }
  $cmd = Get-Command -Name $leaf -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  $result = if ($cmd) { $cmd.Source } else { $null }
  $script:_cmdCache[$leaf] = $result
  return $result
}

# ArtCraft Launcher settings: %APPDATA%\ai.storyteller.artcraft-launcher\data\app.ron
# is JSON whose "settings" string is RON with an install_locations struct:
#   (install_locations:(root:None|Some("<folder>"),per_app:{"<app-id>":"<folder>",...}),...)
# The folder is the parent the launcher installs <folder>\<App> into (older
# builds may store the app folder itself; both layouts are probed).
function Get-LauncherInstallLocations {
  $result = @{ Root = $null; PerApp = @{} }
  if (-not $env:APPDATA) { return $result }
  $file = Join-Path $env:APPDATA 'ai.storyteller.artcraft-launcher\data\app.ron'
  if (-not (Test-Path -LiteralPath $file)) { return $result }
  try {
    # app.ron looks like JSON but is not always strict JSON, so extract the
    # "settings" string tolerantly instead of parsing the whole file.
    $raw = Get-Content -LiteralPath $file -Raw
    $sm = [regex]::Match($raw, '"settings"\s*:\s*"((?:\\.|[^"\\])*)"')
    if (-not $sm.Success) { return $result }
    $settings = ('"' + $sm.Groups[1].Value + '"') | ConvertFrom-Json
    if (-not $settings) { return $result }
    $m = [regex]::Match($settings, 'root\s*:\s*Some\("((?:\\.|[^"\\])*)"\)')
    if ($m.Success) { $result.Root = ConvertFrom-RonEscaped $m.Groups[1].Value }
    $pm = [regex]::Match($settings, 'per_app\s*:\s*\{([^}]*)\}')
    if ($pm.Success) {
      foreach ($em in [regex]::Matches($pm.Groups[1].Value, '"([^"]+)"\s*:\s*"((?:\\.|[^"\\])*)"')) {
        $result.PerApp[$em.Groups[1].Value] = ConvertFrom-RonEscaped $em.Groups[2].Value
      }
    }
  } catch {
    Write-Warning "Could not parse ArtCraft Launcher settings ($file): $($_.Exception.Message)"
  }
  return $result
}

$launcherLocations = Get-LauncherInstallLocations

# Discovery caches + early-exit flag (see Get-CliCandidates): the Uninstall
# registry enumeration and PATH lookups are done at most once per run, and
# segment generation stops as soon as a candidate exists on disk.
$script:_cmdCache = @{}
$script:_uninstallCache = $null
$script:_hit = $false

# Loader line so a multi-second scan never looks frozen: before each app a
# rotating spinner frame + "[n/total] name searching ... Ns" is written to
# the console's current line (main thread, so it always shows on a real
# console); afterwards it is cleared and the result block is printed.
# Skipped entirely when stdout is redirected (pipes/files keep clean
# per-app blocks). Frames are plain ASCII (| / - \) because the default
# Windows console codepage cannot encode braille/block glyphs reliably.
$script:_spinFrames = @('|', '/', '-', '\')
$script:_spinIdx = 0
function Show-DiscoveryLoader([int]$current, [int]$total, [string]$name, [datetime]$started) {
  if ([Console]::IsOutputRedirected) { return }
  $frame = $script:_spinFrames[$script:_spinIdx % $script:_spinFrames.Count]
  $script:_spinIdx++
  $elapsed = [int]((Get-Date) - $started).TotalSeconds
  [Console]::Out.Write("`r$frame [$current/$total] $name searching ... ${elapsed}s".PadRight(72))
  [Console]::Out.Flush()
}

function Clear-DiscoveryLoader {
  if ([Console]::IsOutputRedirected) { return }
  [Console]::Out.Write("`r" + (' ' * 72) + "`r")
  [Console]::Out.Flush()
}

# Resolve developer-build roots: explicit roots win; otherwise $CARGO_TARGET_DIR
# plus the conventional checkout parents under the profile.
function Get-DevRoots {
  if ($script:_devRootsResolved) { return $script:_devRootsResolved }
  $roots = @()
  if ($DevRoots) { $roots = @($DevRoots) }
  else {
    if ($env:CARGO_TARGET_DIR) { $roots += $env:CARGO_TARGET_DIR }
    foreach ($parent in @('source\repos', 'src', 'repos', 'projects', 'Documents\GitHub')) {
      $roots += (Join-Path $HOME $parent)
    }
  }
  # Keep only roots that exist (probing missing parents wastes most of the
  # dev scan) and cache: this runs once per invocation.
  $script:_devRootsResolved = @($roots | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) } | Select-Object -Unique)
  return $script:_devRootsResolved
}

# Ordered candidate paths for one server's CLI. Each candidate is
# @{ Path = ...; Source = ... }; $seen dedupes case-insensitively (Windows FS).
function Get-CliCandidates([string]$serverName, $meta, [string]$cliLeaf, [string]$templateCommand0, [bool]$isNightly, [string]$baseName) {
  $cliExe = "$cliLeaf.exe"
  $seen = New-Object 'System.Collections.Generic.HashSet[string]'
  $envList = @()
  $devList = @()
  $pathList = @()
  $installedList = @()

  # Candidates are accumulated in ordered buckets (see Add-ToBucket below).
  # Segments are generated in priority order; as soon as a candidate exists
  # on disk ($script:_hit) later segments are skipped entirely.
  $script:_candSeen = $seen
  $script:_hit = $false
  $buckets = @{ Env = @(); Dev = @(); Nightly = @(); Path = @(); Installed = @() }
  function Add-ToBucket([string]$bucket, [string]$path, [string]$source) {
    if (-not $path) { return }
    $key = $path.ToLowerInvariant()
    if (-not $script:_candSeen.Contains($key)) {
      [void]$script:_candSeen.Add($key)
      $script:_buckets[$bucket] += @{ Path = $path; Source = $source }
      # [IO.File]::Exists is far cheaper than the Test-Path cmdlet in 5.1.
      if ([System.IO.File]::Exists($path)) { $script:_hit = $true }
    }
  }
  $script:_buckets = $buckets

  # 1. Explicit per-server environment override.
  $envName = 'ARTCRAFT_' + $serverName.ToUpperInvariant() + '_CLI'
  $envPath = [Environment]::GetEnvironmentVariable($envName)
  if ($envPath) {
    if (Test-Path -LiteralPath $envPath -PathType Leaf) {
      Add-ToBucket 'Env' $envPath 'env'
    } else {
      Write-Warning "$envName is set but not found: $envPath (falling back to discovery)"
    }
  }

  # Developer builds (only gathered in dev modes; ordered before PATH/installed
  # when -DeveloperBuilds, and the only source besides env+PATH when
  # -DeveloperBuildsOnly).
  if ($DeveloperBuilds -and -not $script:_hit) {
    foreach ($root in (Get-DevRoots)) {
      foreach ($rel in @(
          $cliExe,
          "target\release\$cliExe",
          "release\$cliExe",
          "src-tauri\target\release\$cliExe",
          "$($meta.LauncherId)\target\release\$cliExe",
          "$($meta.Display)\target\release\$cliExe",
          "$($meta.LauncherId)\src-tauri\target\release\$cliExe",
          "$($meta.Display)\src-tauri\target\release\$cliExe",
          "target\debug\$cliExe",
          "debug\$cliExe",
          "src-tauri\target\debug\$cliExe",
          "$($meta.LauncherId)\target\debug\$cliExe",
          "$($meta.Display)\target\debug\$cliExe"
        )) {
        Add-ToBucket 'Dev' (Join-Path $root $rel) 'dev-build'
      }
    }
  }

  # Launcher nightly / pre-release installs: probed in every mode, but ONLY
  # for nightly_-prefixed servers (nightly_loopcraft, nightly_stencilcraft),
  # which must never resolve to a stable installed build.
  if ($isNightly -and -not $script:_hit) {
    $nightlyPatterns = @()
    if ($env:LOCALAPPDATA) {
      $nightlyPatterns += @(
        (Join-Path $env:LOCALAPPDATA "ArtCraft Launcher\pre-release\v1\apps\$($meta.LauncherId)\$cliExe"),
        (Join-Path $env:LOCALAPPDATA "ArtCraft Launcher\pre-release\v1\apps\$baseName\$cliExe"),
        (Join-Path $env:LOCALAPPDATA "ArtCraft\Nightly\$($meta.LauncherId)\$cliExe"),
        (Join-Path $env:LOCALAPPDATA "ArtCraft\Nightly\$baseName\$cliExe"),
        (Join-Path $env:LOCALAPPDATA "ArtCraft\versions\$($meta.LauncherId)\$cliExe")
      )
      $versionsDir = Join-Path $env:LOCALAPPDATA "ArtCraft\versions\$($meta.LauncherId)"
      if (Test-Path -LiteralPath $versionsDir) {
        Get-ChildItem -LiteralPath $versionsDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
          $nightlyPatterns += (Join-Path $_.FullName $cliExe)
        }
      }
    }
    foreach ($p in $nightlyPatterns) { Add-ToBucket 'Nightly' $p 'dev-nightly' }
  }

  # 2. PATH (cached per leaf name; Get-Command matches .exe via PATHEXT, so
  # one lookup per leaf is enough).
  if (-not $script:_hit) {
    $onPath = Find-OnPath $cliLeaf
    if ($onPath) { Add-ToBucket 'Path' $onPath 'PATH' }
  }

  if (-not $DeveloperBuildsOnly -and -not $isNightly -and -not $script:_hit) {
    # 3. ArtCraft Launcher settings (per-app folder first, then the default root).
    $folderCandidates = @()
    if ($launcherLocations.PerApp.ContainsKey($meta.LauncherId)) {
      $folderCandidates += @{ Folder = $launcherLocations.PerApp[$meta.LauncherId]; Source = 'launcher-per-app' }
    }
    if ($launcherLocations.PerApp.ContainsKey($serverName)) {
      $folderCandidates += @{ Folder = $launcherLocations.PerApp[$serverName]; Source = 'launcher-per-app' }
    }
    if ($launcherLocations.Root) {
      $folderCandidates += @{ Folder = $launcherLocations.Root; Source = 'launcher-root' }
    }
    if (-not $script:_hit) {
      foreach ($fc in $folderCandidates) {
        foreach ($rel in @(
            $cliExe,
            "$($meta.Display)\$cliExe",
            "ArtCraft\$($meta.Display)\$cliExe",
            "$($meta.LauncherId)\$cliExe"
          )) {
          Add-ToBucket 'Installed' (Join-Path $fc.Folder $rel) $fc.Source
        }
      }
    }

    # 4. Windows registry.
    $regPrefixes = @('HKLM:\SOFTWARE', 'HKLM:\SOFTWARE\WOW6432Node', 'HKCU:\SOFTWARE')
    if (-not $script:_hit) {
    foreach ($prefix in $regPrefixes) {
      foreach ($keyName in @($meta.Display, 'ArtCraft')) {
        $key = "$prefix\$keyName"
        if (-not (Test-RegistryKey $key)) { continue }
        foreach ($valueName in @('InstallDir', 'InstallFolder')) {
          $dir = Get-RegistryStringValue $key $valueName
          if ($dir) {
            if ($keyName -eq 'ArtCraft') {
              Add-ToBucket 'Installed' (Join-Path (Join-Path $dir $meta.Display) $cliExe) 'registry-installdir'
            } else {
              Add-ToBucket 'Installed' (Join-Path $dir $cliExe) 'registry-installdir'
            }
          }
        }
      }
    }
    }
    # App Paths: the GUI (or CLI) exe is registered next to the CLI exe.
    if (-not $script:_hit) {
    foreach ($prefix in @('HKLM:', 'HKCU:')) {
      foreach ($leafKey in @("$($meta.Gui).exe", $cliExe)) {
        $exePath = Get-RegistryDefaultValue "$prefix\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$leafKey"
        if ($exePath) {
          Add-ToBucket 'Installed' (Join-Path (Split-Path -Parent $exePath) $cliExe) 'registry-apppaths'
        }
      }
    }
    }
    # Uninstall entries: InstallLocation is often empty for MSI packages, but
    # probe it when present. The enumeration is cached after the first server
    # that reaches this segment (it is the slowest registry scan by far).
    if (-not $script:_hit) {
      if ($null -eq $script:_uninstallCache) {
        $script:_uninstallCache = @()
        foreach ($uk in @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
            'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
          )) {
          $rk = Open-RegistryKey $uk
          if ($null -eq $rk) { continue }
          try {
            foreach ($subName in $rk.GetSubKeyNames()) {
              $sk = $rk.OpenSubKey($subName)
              if ($null -eq $sk) { continue }
              try {
                $loc = $sk.GetValue('InstallLocation')
                if ($loc) {
                  $script:_uninstallCache += @{ DisplayName = [string]$sk.GetValue('DisplayName'); InstallLocation = [string]$loc }
                }
              } catch { } finally { $sk.Dispose() }
            }
          } catch { } finally { $rk.Dispose() }
        }
      }
      foreach ($u in $script:_uninstallCache) {
        if ($u.DisplayName -in @($meta.Display, $meta.LauncherId)) {
          Add-ToBucket 'Installed' (Join-Path $u.InstallLocation $cliExe) 'registry-uninstall'
        }
      }
    }

    # 5. Well-known roots (covers both the per-app folders and the newer
    #    suite folder, plus per-user installs).
    if (-not $script:_hit) {
    $wellKnownRoots = @()
    if ($env:ProgramFiles) { $wellKnownRoots += $env:ProgramFiles }
    $pfx86 = ${env:ProgramFiles(x86)}
    if ($pfx86) { $wellKnownRoots += $pfx86 }
    if ($env:LOCALAPPDATA) { $wellKnownRoots += (Join-Path $env:LOCALAPPDATA 'Programs') }
    foreach ($root in ($wellKnownRoots | Select-Object -Unique)) {
      foreach ($rel in @(
          "$($meta.Display)\$cliExe",
          "ArtCraft\$($meta.Display)\$cliExe",
          "$($meta.LauncherId)\$cliExe",
          "ArtCraft\$($meta.LauncherId)\$cliExe"
        )) {
        Add-ToBucket 'Installed' (Join-Path $root $rel) 'well-known'
      }
    }
    }

    # 6. The template's own absolute path (custom templates keep working).
    if (-not $script:_hit -and $templateCommand0 -and [System.IO.Path]::IsPathRooted($templateCommand0)) {
      Add-ToBucket 'Installed' $templateCommand0 'template'
    }
  }

  $ordered = @()
  $ordered += $buckets.Env
  if ($isNightly) {
    # nightly_ servers: cargo dev builds (dev modes only), then the launcher
    # nightly folders, then PATH. Stable installs are never considered.
    if ($DeveloperBuilds) { $ordered += $buckets.Dev }
    $ordered += $buckets.Nightly
    $ordered += $buckets.Path
  } elseif ($DeveloperBuildsOnly) {
    $ordered += $buckets.Dev
    $ordered += $buckets.Path
  } elseif ($DeveloperBuilds) {
    $ordered += $buckets.Dev
    $ordered += $buckets.Path
    $ordered += $buckets.Installed
  } else {
    $ordered += $buckets.Path
    $ordered += $buckets.Installed
  }
  return $ordered
}

# --- discover every repo server -------------------------------------------
$serverProps = @($repoJson.mcp.servers.PSObject.Properties)
$serverCount = $serverProps.Count
$discovered = @{}   # server name -> @{ Path; Source } or $null
$discoverIdx = 0
$discoverStarted = Get-Date
foreach ($prop in $serverProps) {
  $templateCommand0 = $null
  if ($null -ne $prop.Value.command -and $prop.Value.command.Count -gt 0) {
    $templateCommand0 = [string]$prop.Value.command[0]
  }
  # nightly_-prefixed servers (nightly_loopcraft, nightly_stencilcraft) use
  # the base app's metadata but resolve only from nightly/dev sources.
  $baseName = $prop.Name -replace '^nightly_', ''
  $isNightly = $baseName -ne $prop.Name
  $meta = $suite[$baseName]
  if ($meta) {
    $cliLeaf = $meta.Cli
  } elseif ($templateCommand0) {
    $cliLeaf = Remove-ExeExtension (Get-LeafName $templateCommand0)
    $meta = @{ Cli = $cliLeaf; Gui = $cliLeaf; LauncherId = $prop.Name; Display = $prop.Name }
  } else {
    $cliLeaf = $prop.Name
    $meta = @{ Cli = $cliLeaf; Gui = $cliLeaf; LauncherId = $prop.Name; Display = $prop.Name }
  }
  Show-DiscoveryLoader ($discoverIdx + 1) $serverCount $prop.Name $discoverStarted
  $found = $null
  foreach ($cand in (Get-CliCandidates $prop.Name $meta $cliLeaf $templateCommand0 $isNightly $baseName)) {
    if ([System.IO.File]::Exists($cand.Path)) {
      $found = $cand
      break
    }
  }
  $discovered[$prop.Name] = @{
    Found            = $found
    CliLeaf          = $cliLeaf
    MetaKnown        = [bool]$suite.ContainsKey($baseName)
    TemplateCommand0 = $templateCommand0
  }
  # Result block per app: name, then the found path indented under it, then
  # a blank line - easy to scan, and the loader line above shows progress
  # while each app is being searched.
  $discoverIdx++
  Clear-DiscoveryLoader
  Write-Output ("[{0}/{1}] {2}" -f $discoverIdx, $serverCount, $prop.Name)
  if ($found) {
    Write-Output ("  found: {0} ({1})" -f $found.Path, $found.Source)
  } else {
    Write-Output "  not found"
  }
  Write-Output ""
}
Write-Output ("Discovery complete in {0:N1}s" -f ((Get-Date) - $discoverStarted).TotalSeconds)
Write-Output ""

if ($DiscoverOnly) {
  if ($DeveloperBuildsOnly) {
    Write-Output "Mode: developer builds ONLY (installed builds ignored); dev roots: $((Get-DevRoots) -join '; ')"
  } elseif ($DeveloperBuilds) {
    Write-Output "Mode: developer builds preferred; dev roots: $((Get-DevRoots) -join '; ')"
  } else {
    Write-Output "Mode: installed builds only (add -DeveloperBuilds or -DeveloperBuildsOnly to probe developer builds)"
  }
  exit 0
}

# --- load the existing global config --------------------------------------
$globalObj = $null
if (Test-Path -LiteralPath $GlobalPath) {
  try {
    $raw = Get-Content -LiteralPath $GlobalPath -Raw
    # OpenCode accepts JSONC: strip full-line // comments before parsing.
    # Only lines whose first non-whitespace chars are // are removed,
    # so https:// inside strings is left untouched.
    $cleaned = ($raw -split "`r?`n" | Where-Object { $_.TrimStart() -notlike '//*' }) -join "`n"
    if ($cleaned.Trim().Length -eq 0) { $globalObj = [pscustomobject]@{} }
    else { $globalObj = $cleaned | ConvertFrom-Json }
  } catch {
    Write-Error ("Existing global config is not valid JSON/JSONC, refusing to touch it: " + $GlobalPath)
    exit 1
  }
} else {
  $globalObj = [pscustomobject]@{}
}

# --- timestamped backup of the existing global file (if any) ---
if (Test-Path -LiteralPath $GlobalPath) {
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $bak = "$GlobalPath.$stamp.bak"
  Copy-Item -LiteralPath $GlobalPath -Destination $bak -Force
  Write-Output "Backup: $bak"
}

# --- ensure .mcp.servers exists as an object we can add to ---
if ($null -eq $globalObj.mcp) {
  $globalObj | Add-Member -NotePropertyName 'mcp' -NotePropertyValue ([pscustomobject]@{}) -Force
}
# mcp may be $null or an unexpected shape; normalize
if ($globalObj.mcp -isnot [pscustomobject]) {
  $globalObj.mcp = [pscustomobject]@{}
}
if ($null -eq $globalObj.mcp.servers) {
  $globalObj.mcp | Add-Member -NotePropertyName 'servers' -NotePropertyValue ([pscustomobject]@{}) -Force
}

# --- add or replace every repo server -------------------------------------
# Found servers get the discovered absolute path in command[0] (the rest of
# the entry -- type, flags, timeout -- comes from the template) and are
# enabled. Probeable servers that are NOT found on this machine are omitted
# from the config entirely (and removed if an earlier merge put them there):
# no placeholder entries for apps that are not installed. Install/build the
# app and re-run to include it. Non-probeable commands (not a suite app, not
# a path, not an .exe; e.g. cmd /c uvx ...) cannot be checked and are always
# enabled as-is.
$installed = @()
$omitted = @()
foreach ($prop in $serverProps) {
  $d = $discovered[$prop.Name]
  $templateCommand0 = $d.TemplateCommand0
  # Work on a clone so the in-memory template is never mutated.
  $entry = ($prop.Value | ConvertTo-Json -Depth 10) | ConvertFrom-Json
  $entry.command = @($entry.command)
  if ($null -ne $d.Found) {
    $entry.command[0] = $d.Found.Path
    $entry.PSObject.Properties.Remove('disabled')
    $installed += $prop.Name
    $globalObj.mcp.servers | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $entry -Force
  } else {
    $probeable = $d.MetaKnown -or
      ($templateCommand0 -like '*.exe') -or
      ($templateCommand0 -and [System.IO.Path]::IsPathRooted($templateCommand0))
    if ($probeable) {
      # Not installed here: leave it out of the config (prune any stale entry
      # an earlier merge may have written for this template server).
      $globalObj.mcp.servers.PSObject.Properties.Remove($prop.Name)
      $omitted += $prop.Name
    } else {
      $entry.PSObject.Properties.Remove('disabled')
      $installed += $prop.Name
      $globalObj.mcp.servers | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $entry -Force
    }
  }
}

# --- fill top-level gaps from the repo ($schema) but never clobber user's own ---
foreach ($prop in $repoJson.PSObject.Properties) {
  if ($prop.Name -eq 'mcp') { continue }
  if ($null -eq $globalObj.($prop.Name)) {
    $globalObj | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $prop.Value -Force
  }
}

# --- serialize with 1-tab indentation (standard) ---
# NOTE: ConvertTo-Json on Windows PowerShell 5.1 emits ragged spacing
# (4 spaces, then 16, ...), so we re-indent its output to one tab per level.
$rawOut = $globalObj | ConvertTo-Json -Depth 10
$outLines = @()
$depth = 0
foreach ($line in ($rawOut -split "`r?`n")) {
	$trimmed = $line.TrimStart()
	if ($trimmed.Length -eq 0) { continue }
	$emitDepth = $depth
	if ($trimmed.StartsWith('}') -or $trimmed.StartsWith(']')) {
		$emitDepth = [math]::Max(0, $depth - 1)
	}
	$outLines += (("`t" * $emitDepth) + $trimmed)
	$inStr = $false
	$esc = $false
	$delta = 0
	foreach ($ch in $trimmed.ToCharArray()) {
		if ($esc) { $esc = $false; continue }
		if ($ch -eq [char]92) { if ($inStr) { $esc = $true }; continue }
		if ($ch -eq '"') { $inStr = -not $inStr; continue }
		if (-not $inStr) {
			if ($ch -eq '{' -or $ch -eq '[') { $delta++ }
			elseif ($ch -eq '}' -or $ch -eq ']') { $delta-- }
		}
	}
	$depth = $depth + $delta
	if ($depth -lt 0) { $depth = 0 }
}
$out = ($outLines -join "`n") + "`n"
$dir = Split-Path -Parent $GlobalPath
if ($dir -and -not (Test-Path -LiteralPath $dir)) {
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
}
# Use .NET to guarantee UTF-8 without BOM (some OpenCode builds dislike BOM)
[System.IO.File]::WriteAllText($GlobalPath, $out, (New-Object System.Text.UTF8Encoding $false))
Write-Output "Installed $($installed.Count) of $serverCount repo server(s) into $GlobalPath"
Write-Output "Installed: $($installed -join ', ')"
if ($DeveloperBuildsOnly) {
  Write-Output "Developer builds ONLY: installed builds were ignored; dev roots: $((Get-DevRoots) -join '; ')"
} elseif ($DeveloperBuilds) {
  Write-Output "Developer builds preferred over installed builds; dev roots: $((Get-DevRoots) -join '; ')"
}
if ($omitted.Count -gt 0) {
	Write-Output "Omitted (not found on this machine; install/build it and re-run to include): $($omitted -join ', ')"
}
exit 0
