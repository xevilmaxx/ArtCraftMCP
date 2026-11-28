# merge-opencode-config.ps1
# Merges the repo template (all suite ArtCraft MCP servers) into the user's global
# opencode.json WITHOUT deleting anything the user already has
# (e.g. a "blender" server, "model"/"small_model", plugins).
# Discovery: entries whose command[0] .exe exists on this machine are enabled;
# the rest are kept in the config with "disabled": true so OpenCode does not
# try to launch a missing exe (no more red "failed" servers in /mcps).
# If an app is installed later, re-running this script clears "disabled".
#
# Usage:
#   merge-opencode-config.ps1 -Repo <repo\opencode.json> -GlobalPath <%USERPROFILE%\.config\opencode\opencode.json>
#
# Exit code 0 = merged (or already up to date), non-zero = failed, global untouched
# (a .bak timestamp copy is written before any write).

param(
  [Parameter(Mandatory = $true)][string]$Repo,
  [Parameter(Mandatory = $true)][string]$GlobalPath
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Repo)) {
  Write-Error "Repo template not found: $Repo"
  exit 1
}

$repoJson = Get-Content -LiteralPath $Repo -Raw | ConvertFrom-Json
if ($null -eq $repoJson.mcp -or $null -eq $repoJson.mcp.servers) {
  Write-Error "Repo template has no mcp.servers: $Repo"
  exit 1
}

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

# --- discover what is installed, add or replace every repo server ---
# A repo entry is installed when its command[0] is an .exe that exists on disk.
# Non-exe commands (e.g. cmd /c uvx ...) cannot be checked and are always enabled.
# Missing exes are still added, but with "disabled": true: the entry stays in
# the config (and visible in OpenCode's MCP panel) without a failing connection.
# The repo template itself always keeps all suite entries.
#
# Some suite apps are not installed in their own "C:\Program Files\<App>\"
# folder: the ArtCraft studio bundle ships AniCraft inside
# "C:\Program Files\ArtCraft\AniCraft\". Each candidate below is probed in
# order and the first exe found wins, so both layouts work.
$altPaths = @{
  'anicraft' = @(
    'C:\Program Files\ArtCraft\AniCraft\anicraft-cli.exe',
    'C:\Program Files\AniCraft\anicraft-cli.exe'
  )
}
$installed = @()
$disabled = @()
$relocated = @()
foreach ($prop in $repoJson.mcp.servers.PSObject.Properties) {
	$exe = $null
	if ($null -ne $prop.Value.command -and $prop.Value.command.Count -gt 0) {
		$exe = [string]$prop.Value.command[0]
	}
	$candidates = @($exe)
	if ($altPaths.ContainsKey($prop.Name)) {
		$candidates = @($altPaths[$prop.Name])
	}
	$resolved = $null
	foreach ($candidate in $candidates) {
		if ($null -ne $candidate -and $candidate -like '*.exe' -and (Test-Path -LiteralPath $candidate)) {
			$resolved = $candidate
			break
		}
	}
	# Work on a clone so the in-memory template is never mutated.
	$entry = ($prop.Value | ConvertTo-Json -Depth 10) | ConvertFrom-Json
	$entry.command = @($entry.command)
	if ($null -ne $resolved -and $resolved -ne $exe) {
		# Template points at a layout this machine does not use: keep the rest
		# of the entry (type, environment, timeout) and swap in the found exe.
		$entry.command[0] = $resolved
		$relocated += "$($prop.Name) -> $resolved"
	}
	if ($null -ne $exe -and $exe -like '*.exe' -and $null -eq $resolved) {
		# Not installed: keep the entry so it can be enabled later, but stop
		# OpenCode from spawning a nonexistent exe (V2 field: disabled).
		$entry | Add-Member -NotePropertyName 'disabled' -NotePropertyValue $true -Force
		$disabled += $prop.Name
	} else {
		# Installed (or a non-exe command we cannot probe): make sure it runs.
		$entry.PSObject.Properties.Remove('disabled')
		$installed += $prop.Name
	}
	$globalObj.mcp.servers | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $entry -Force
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
$serverProps = @($repoJson.mcp.servers.PSObject.Properties)
$serverCount = $serverProps.Count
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
if (-not (Test-Path -LiteralPath $dir)) {
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
}
# Use .NET to guarantee UTF-8 without BOM (some OpenCode builds dislike BOM)
[System.IO.File]::WriteAllText($GlobalPath, $out, (New-Object System.Text.UTF8Encoding $false))
Write-Output "Installed $($installed.Count) of $serverCount repo server(s) into $GlobalPath"
Write-Output "Installed: $($installed -join ', ')"
if ($relocated.Count -gt 0) {
	Write-Output "Relocated (exe found at another install path): $($relocated -join '; ')"
}
if ($disabled.Count -gt 0) {
	Write-Output "Disabled (exe not found on this machine, entry kept in config): $($disabled -join ', ')"
}
exit 0
