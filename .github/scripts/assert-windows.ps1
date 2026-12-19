# Asserts the chezmoi Target State rendered by CI for the native Windows
# Target matches expectations, for a given machine Profile (personal/dev/
# dev-server, see docs/adr/0004-machine-profiles.md).
# Usage: assert-windows.ps1 -Dest <dest-dir> -MachineProfile <profile>
#
# Parameter is -MachineProfile, not -Profile: $Profile is a PowerShell
# automatic variable (path to the user's profile script) — reusing the name
# would shadow it.
#
# Every assertion runs and every failure is reported, instead of stopping at
# the first one.
param(
    [Parameter(Mandatory = $true)]
    [string]$Dest,

    [Parameter(Mandatory = $true)]
    [ValidateSet("personal", "dev", "dev-server")]
    [string]$MachineProfile
)

$script:failed = $false

# Expected identifiers come from the Application data file
# (home/.chezmoidata/applications.toml, docs/adr/0023-applications-from-one-data-file.md),
# read through `chezmoi data` and filtered here, independently of the
# templates' own filtering. Fixed spot checks below guard against a wrong
# entry in the data file passing silently.
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$emptyConfig = New-TemporaryFile
$chezmoiData = chezmoi --source $repoRoot --config $emptyConfig.FullName --config-format toml data --format json | ConvertFrom-Json
Remove-Item $emptyConfig
$apps = @($chezmoiData.application | Where-Object { $_.profiles -contains $MachineProfile })
if ($apps.Count -eq 0) {
    Write-Error "could not read Applications for profile $MachineProfile from applications.toml"
    exit 1
}
function Assert-FileExists {
    param([string]$RelativePath)
    $path = Join-Path $Dest $RelativePath
    if (Test-Path -Path $path -PathType Leaf) {
        Write-Host "[OK]   present: $RelativePath"
    } else {
        Write-Host "[FAIL] expected file missing: $RelativePath"
        $script:failed = $true
    }
}

function Assert-Absent {
    param([string]$RelativePath)
    $path = Join-Path $Dest $RelativePath
    if (Test-Path -Path $path) {
        Write-Host "[FAIL] unexpected path present: $RelativePath"
        $script:failed = $true
    } else {
        Write-Host "[OK]   absent: $RelativePath"
    }
}

Write-Host "--- profile=$MachineProfile ---"

# Windows Target has no bash/zsh of its own
Assert-Absent ".bashrc"
Assert-Absent ".bash_aliases"
Assert-Absent ".zshrc"
Assert-Absent ".zprofile"
Assert-Absent ".zsh_aliases"
Assert-Absent ".local"
Assert-Absent ".oh-my-zsh"
Assert-Absent ".config\aerospace"
Assert-Absent ".config\cheatsheet"
Assert-FileExists ".wslconfig"

# Native Windows is GUI-only (docs/superpowers/specs/2026-12-03-nix-everywhere-design.md):
# the CLI tools and their configs live in WSL, so none of them land here.
foreach ($path in @(".psmux.conf", ".config\tmux", ".config\mise", ".config\nvim",
        "AppData\Local\nvim", "AppData\Local\nvim-data", ".config\yazi", "AppData\Roaming\yazi",
        "AppData\Roaming\helix", ".config\helix", ".config\hunk", ".config\starship.toml")) {
    Assert-Absent $path
}

# PowerShell profile, Windows-only, unconditional across every profile
Assert-FileExists ".config\powershell\profile.ps1"

# Git identity: which config.local.* files exist depends on profile (see
# docs/adr/0004-machine-profiles.md) — personal -> personal+work,
# dev -> work+client, dev-server -> personal+work.
switch ($MachineProfile) {
    { $_ -in "personal", "dev-server" } {
        Assert-FileExists ".config\git\config.local.personal"
        Assert-FileExists ".config\git\config.local.work"
        Assert-Absent ".config\git\config.local.client"
    }
    "dev" {
        Assert-Absent ".config\git\config.local.personal"
        Assert-FileExists ".config\git\config.local.work"
        Assert-FileExists ".config\git\config.local.client"
    }
}

# GUI-app configs: dev-server's Application list holds only CLI tools, so it gets none;
# personal/dev's Application list carries every app (see .chezmoi.toml.tmpl).
if ($MachineProfile -eq "dev-server") {
    Assert-Absent ".config\wezterm"
    Assert-Absent "AppData\Roaming\Code"
    Assert-Absent "AppData\Roaming\Zed"
    Assert-Absent ".config\zen-profile"
    Assert-Absent "AppData\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe"
    Assert-Absent ".glzr\glazewm"
    Assert-Absent ".glzr\zebar"
} else {
    Assert-FileExists ".config\wezterm\wezterm.lua"
    Assert-FileExists "AppData\Roaming\Code\User\settings.json"
    Assert-FileExists "AppData\Roaming\Zed\keymap.json"
    Assert-FileExists "AppData\Roaming\Zed\settings.json"
    Assert-FileExists ".config\zen-profile\user.js"
    Assert-FileExists ".config\zen-profile\chrome\userChrome.css"
    Assert-FileExists "AppData\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    # GlazeWM and Zebar, see docs/adr/0024-glazewm-and-zebar-on-windows.md
    Assert-FileExists ".glzr\glazewm\config.yaml"
    Assert-FileExists ".glzr\zebar\settings.json"
}

# macOS Application manifest (Homebrew) is macOS-only, and the Linux
# (Debian/apt) Application manifest is Linux-only, see
# docs/adr/0006-application-category-and-profile-manifests.md
Assert-Absent ".config\homebrew"
Assert-Absent ".config\apt-packages.txt"

# Windows Application manifest (winget), see
# docs/adr/0006-application-category-and-profile-manifests.md: one package
# entry per app in the Profile's Application list that has a winget package
# ID and is a GUI app (iterm2 has none, so never expected here). dev-server gets none.
$wingetManifestPath = Join-Path $Dest ".config\winget\packages.json"
Assert-FileExists ".config\winget\packages.json"
if (Test-Path -Path $wingetManifestPath -PathType Leaf) {
    $wingetManifest = Get-Content -Path $wingetManifestPath -Raw | ConvertFrom-Json
    $packageIds = @($wingetManifest.Sources[0].Packages | ForEach-Object { $_.PackageIdentifier })
    $expectedIds = @($apps | Where-Object { $_.winget -and $_.kind -eq "gui" } | ForEach-Object { $_.winget })
    # Spot checks independent of the data file: GUI apps present, CLI tools gone
    $spotIds = @()
    if ($MachineProfile -ne "dev-server") { $spotIds += "Microsoft.WindowsTerminal", "glzr-io.glazewm", "glzr-io.zebar" }
    foreach ($id in $spotIds) {
        if ($packageIds -contains $id) {
            Write-Host "[OK]   winget manifest (spot check): $id present"
        } else {
            Write-Host "[FAIL] winget manifest (spot check): $id missing"
            $script:failed = $true
        }
    }
    foreach ($id in @("sxyazi.yazi", "BurntSushi.ripgrep.MSVC", "dandavison.delta", "ImageMagick.ImageMagick")) {
        if ($packageIds -contains $id) {
            Write-Host "[FAIL] winget manifest (spot check): $id is a CLI tool, those live in WSL"
            $script:failed = $true
        } else {
            Write-Host "[OK]   winget manifest (spot check): no $id"
        }
    }
    if ($MachineProfile -eq "dev-server" -and ($packageIds -contains "Microsoft.WindowsTerminal")) {
        Write-Host "[FAIL] winget manifest (spot check): no GUI apps expected for dev-server"
        $script:failed = $true
    }
    foreach ($id in $expectedIds) {
        if ($packageIds -contains $id) {
            Write-Host "[OK]   winget manifest: $id present"
        } else {
            Write-Host "[FAIL] winget manifest: $id missing"
            $script:failed = $true
        }
    }
    $extraIds = @($packageIds | Where-Object { $expectedIds -notcontains $_ })
    if ($extraIds.Count -gt 0) {
        Write-Host "[FAIL] winget manifest: unexpected extra package(s) present: $($extraIds -join ', ')"
        $script:failed = $true
    }
}

# Global git hooks (docs/adr/0009-global-git-hooks.md): agent-trailer
# filter plus the pass-through to each repo's own hooks.
Assert-FileExists ".config\git\hooks\commit-msg"
Assert-FileExists ".config\git\hooks\run-repo-hook"

# Rendered git config: autocrlf must be "true", never "input"
$gitConfigPath = Join-Path $Dest ".config\git\config"
if (Test-Path -Path $gitConfigPath -PathType Leaf) {
    # nvim and delta live in WSL, not on native Windows (ADR 0028)
    if ((Get-Content -Path $gitConfigPath -Raw) -match '(?m)^\s*(editor\s*=\s*nvim|pager\s*=\s*delta|diffFilter\s*=\s*delta)') {
        Write-Host "[FAIL] git config: references nvim or delta, which native Windows does not have"
        $script:failed = $true
    } else {
        Write-Host "[OK]   git config: no nvim/delta on native Windows"
    }
    $gitConfig = Get-Content -Path $gitConfigPath -Raw
    if ($gitConfig -match '(?m)^\s*autocrlf\s*=\s*true\s*$') {
        Write-Host "[OK]   git config: autocrlf = true"
    } else {
        Write-Host "[FAIL] git config: autocrlf = true not found in $gitConfigPath"
        $script:failed = $true
    }
    if ($gitConfig -match '(?m)^\s*autocrlf\s*=\s*input\s*$') {
        Write-Host "[FAIL] git config: autocrlf = input present (should be true on this Target)"
        $script:failed = $true
    }
    # Git for Windows' GCM (docs/adr/0029-wsl-git-credentials-via-windows-gcm.md)
    if ($gitConfig -match '(?m)^\s*helper\s*=\s*manager\s*$') {
        Write-Host "[OK]   git config: credential helper = manager"
    } else {
        Write-Host "[FAIL] git config: credential helper = manager not found in $gitConfigPath"
        $script:failed = $true
    }
} else {
    Write-Host "[FAIL] expected file missing: .config\git\config"
    $script:failed = $true
}
Assert-Absent ".config\git\credential-manager-wsl"
Assert-Absent ".cargo\config.toml"

# SKIP_FILES/SKIP_DIRS (from .chezmoiignore) must not have leaked through.
# Kept in sync by hand with the catch-all list at the bottom of
# .chezmoiignore (and its assert-unix.sh counterpart) — update all three
# together.
$skipNames = @(
    "README.md", "readme.md", "README", "LICENSE", "CHANGELOG.md", "HELP.md",
    "which-key.yaml", "Thumbs.db", "node_modules", "__pycache__", "venv"
)
$skipHits = Get-ChildItem -Path $Dest -Recurse -Force -ErrorAction SilentlyContinue |
    Where-Object { $skipNames -contains $_.Name }
if ($skipHits) {
    Write-Host "[FAIL] SKIP_FILES/SKIP_DIRS matches found:"
    $skipHits | ForEach-Object { Write-Host "  $($_.FullName)" }
    $script:failed = $true
} else {
    Write-Host "[OK]   no SKIP_FILES/SKIP_DIRS matches under $Dest"
}

if ($script:failed) {
    Write-Error "One or more assertions failed (profile=$MachineProfile)."
    exit 1
}

Write-Host "All Windows Target assertions passed (profile=$MachineProfile)."
