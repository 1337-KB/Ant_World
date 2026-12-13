param(
    [string]$Godot = "godot",
    [string]$OutputPath = "",
    [string]$SettingsFile = "",
    [switch]$SaveOnly,
    [switch]$ExcavationOnly,
    [switch]$EncounterOnly,
    [switch]$LightingOnly,
    [switch]$AntModelOnly,
    [switch]$FarmingOnly,
    [switch]$LampOnly,
    [switch]$DesertFloraOnly,
    [switch]$TermiteCombatOnly,
    [switch]$HunterCombatOnly,
    [switch]$FloorLevelOnly,
    [switch]$MovementOnly
)

$ErrorActionPreference = "Stop"
if (@($SaveOnly, $ExcavationOnly, $EncounterOnly, $LightingOnly, $AntModelOnly, $FarmingOnly, $LampOnly, $DesertFloraOnly, $TermiteCombatOnly, $HunterCombatOnly, $FloorLevelOnly, $MovementOnly).Where({ $_ }).Count -gt 1) { throw "Choose only one focused test." }
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutputPath) { $OutputPath = Join-Path $PSScriptRoot $(if ($MovementOnly) { "movement-results.json" } else { "benchmark-results.json" }) }
$godotCommand = Get-Command $Godot -ErrorAction Stop
$godotExe = $godotCommand.Source
$id = "AntWorldSmoke-" + [guid]::NewGuid().ToString("N")
$tempProject = Join-Path ([System.IO.Path]::GetTempPath()) $id
$userDir = Join-Path ([Environment]::GetFolderPath("ApplicationData")) ("Godot\app_userdata\" + $id)
$ownsProject = $false
$ownsUserDir = $false

try {
    if ((Test-Path -LiteralPath $tempProject) -or (Test-Path -LiteralPath $userDir)) {
        throw "The generated test directory already exists; refusing to use it."
    }
    New-Item -ItemType Directory -Path $tempProject -ErrorAction Stop | Out-Null
    $ownsProject = $true
    $ownsUserDir = $true
    # The movement benchmark measures the game, not importing, so it keeps the working copy's import cache (and skips
    # the fresh import, which can crash on some machines); every other check imports its own copy from scratch.
    if ($MovementOnly) {
        # robocopy, because some cache paths under the long isolated directory name pass the 260-character limit.
        robocopy $root $tempProject /E /XD (Join-Path $root ".git") (Join-Path $root ".godot\shader_cache") /NFL /NDL /NJH /NJS /NP | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Copying the project failed ($LASTEXITCODE)." }
    } else {
        Get-ChildItem -LiteralPath $root -Force | Where-Object { $_.Name -notin @(".git", ".godot") } | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $tempProject -Recurse -Force
        }
    }
    $projectFile = Join-Path $tempProject "project.godot"
    $projectText = [System.IO.File]::ReadAllText($projectFile)
    if ($projectText -notmatch '(?m)^config/name="[^"]*"$') {
        throw "Could not locate project name in isolated copy."
    }
    $projectName = [regex]::Match($projectText, '(?m)^config/name="([^"]*)"$').Groups[1].Value
    $projectText = [regex]::Replace($projectText, '(?m)^config/name="[^"]*"$', ('config/name="' + $id + '"'))
    [System.IO.File]::WriteAllText($projectFile, $projectText)

    if (-not $MovementOnly) {
        Write-Host "[smoke] Importing isolated project"
        $importLog = Join-Path $tempProject "import.log"
        & $godotExe --headless --quiet --path $tempProject --log-file $importLog --import
        if ($LASTEXITCODE -ne 0) { throw "Project import failed (exit $LASTEXITCODE)." }
        if ((Test-Path -LiteralPath $importLog -PathType Leaf) -and
            [System.IO.File]::ReadAllText($importLog) -match '(?m)^(SCRIPT ERROR|ERROR):') {
            throw "Project import reported errors."
        }
    }

    if ($EncounterOnly -or $LightingOnly -or $AntModelOnly -or $FarmingOnly -or $LampOnly -or $DesertFloraOnly -or $TermiteCombatOnly -or $HunterCombatOnly -or $FloorLevelOnly) {
        $testScript = if ($FloorLevelOnly) { "res://tests/floor_level_test.gd" } elseif ($EncounterOnly) { "res://tests/travel_encounters_test.gd" } elseif ($LightingOnly) { "res://tests/night_lighting_test.gd" } elseif ($FarmingOnly) { "res://tests/farming_test.gd" } elseif ($LampOnly) { "res://tests/lamp_placement_test.gd" } elseif ($DesertFloraOnly) { "res://tests/desert_flora_test.gd" } elseif ($TermiteCombatOnly) { "res://tests/termite_combat_test.gd" } elseif ($HunterCombatOnly) { "res://tests/hunter_combat_test.gd" } else { "res://tests/ant_model_test.gd" }
        $marker = if ($FloorLevelOnly) { "[floor-level-test] PASS" } elseif ($EncounterOnly) { "[encounter-test] PASS" } elseif ($LightingOnly) { "[lighting-test] PASS" } elseif ($FarmingOnly) { "[farming-test] PASS" } elseif ($LampOnly) { "[lamp-test] PASS" } elseif ($DesertFloraOnly) { "[desert-flora-test] PASS" } elseif ($TermiteCombatOnly) { "[termite-combat-test] PASS" } elseif ($HunterCombatOnly) { "[hunter-combat-test] PASS" } else { "[ant-model-test] PASS" }
        $log = Join-Path $tempProject "focused-test.log"
        if ($FarmingOnly -or $LampOnly) {
            & $godotExe --headless --quit-after 600 --path $tempProject --log-file $log --script $testScript -- $userDir
        } else {
            & $godotExe --headless --quit-after 600 --path $tempProject --log-file $log --script $testScript
        }
        if ($LASTEXITCODE -ne 0) { throw "Focused test failed (exit $LASTEXITCODE)." }
        $text = [System.IO.File]::ReadAllText($log)
        if (-not $text.Contains($marker) -or $text -match '(?m)^(SCRIPT ERROR|ERROR):') {
            throw "Focused test reported errors or did not finish."
        }
        return
    }

    if ($MovementOnly) {
        # A fresh world in the isolated user directory: never your save. Your compiled shaders are copied when they
        # exist, so the walk measures the game rather than first-run shader compiling; -SettingsFile copies graphics
        # settings (for example your own settings.cfg).
        New-Item -ItemType Directory -Path $userDir -Force | Out-Null
        $normalUser = Join-Path ([Environment]::GetFolderPath("ApplicationData")) ("Godot\app_userdata\" + $projectName)
        foreach ($cache in @("shader_cache", "vulkan")) {
            $from = Join-Path $normalUser $cache
            if (Test-Path -LiteralPath $from) {
                # robocopy, because cache file paths under the long isolated directory name pass the 260-character limit.
                robocopy $from (Join-Path $userDir $cache) /E /NFL /NDL /NJH /NJS /NP | Out-Null
                if ($LASTEXITCODE -ge 8) { Write-Warning "Could not copy $cache; shaders may compile during the run." }
            }
        }
        if ($SettingsFile) { Copy-Item -LiteralPath $SettingsFile -Destination (Join-Path $userDir "settings.cfg") }
        # The game window never takes the keyboard focus, so typing in another program cannot steer the ant, open the
        # Esc menu or change settings halfway through.
        Set-Content -LiteralPath (Join-Path $tempProject "override.cfg") -Value "[display]`r`n`r`nwindow/size/no_focus=true"
        Write-Host "[move-bench] Running the movement benchmark (about 2 to 4 minutes; a game window opens)"
        $log = Join-Path $tempProject "movement.log"
        & $godotExe --windowed --resolution 1280x720 --audio-driver Dummy --path $tempProject --log-file $log --script res://tests/movement_benchmark.gd -- $userDir
        $code = $LASTEXITCODE
        $line = Select-String -LiteralPath $log -Pattern '^\[move-bench\] \{' | Select-Object -Last 1
        if (-not $line) { throw "The movement benchmark reported no results (exit $code)." }
        Set-Content -LiteralPath $OutputPath -Value $line.Line.Substring("[move-bench] ".Length)
        Write-Host "[move-bench] Results saved to $OutputPath"
        if ($line.Line -match '"interrupted":true') { Write-Warning "The Esc menu was opened or Draw distance changed during the run, so these numbers are not comparable. Leave the game window alone while it runs." }
        if ($code -ne 0) { Write-Warning "Godot exited with code $code after reporting the results." }
        return
    }

    foreach ($phase in @("write", "read")) {
        Write-Host "[smoke] Running $phase phase in isolated project"
        $log = Join-Path $tempProject ("smoke-" + $phase + ".log")
        if ($ExcavationOnly) {
            $excavationDir = Join-Path $userDir "ant-excavation-test-paging"
            & $godotExe --headless --quit-after 3000 --path $tempProject --log-file $log --script res://tests/excavation_scaling_test.gd -- $phase $excavationDir
        } elseif ($SaveOnly) {
            & $godotExe --headless --quit-after 2000 --path $tempProject --log-file $log --script res://tests/save_roundtrip.gd -- $phase $userDir
        } else {
            & $godotExe --audio-driver Dummy --windowed --resolution 640x360 --disable-vsync --quit-after 2000 --path $tempProject --log-file $log --script res://tests/smoke_benchmark.gd -- $phase $userDir
        }
        if ($LASTEXITCODE -ne 0) { throw "Smoke $phase phase failed (exit $LASTEXITCODE)." }
        if (-not (Test-Path -LiteralPath $log -PathType Leaf)) { throw "Smoke $phase phase produced no log." }
        $text = [System.IO.File]::ReadAllText($log)
        $marker = if ($ExcavationOnly) { "[excavation-test] $phase PASS" } elseif ($SaveOnly) { "[save-test] $phase PASS" } elseif ($phase -eq "write") { "[smoke] startup and save PASS" } else { "[smoke] save/load PASS" }
        if (-not $text.Contains($marker) -or $text -match '(?m)^(SCRIPT ERROR|ERROR):') {
            throw "Smoke $phase phase reported errors or did not finish."
        }
    }
    if (-not $SaveOnly -and -not $ExcavationOnly) {
        $result = Join-Path $userDir "benchmark.json"
        if (-not (Test-Path -LiteralPath $result -PathType Leaf)) { throw "Benchmark output was not created." }
        Copy-Item -LiteralPath $result -Destination $OutputPath -Force
        Write-Host "[smoke] Results saved to $OutputPath"
    }
}
finally {
    if ($ownsProject -and (Test-Path -LiteralPath $tempProject)) { [System.IO.Directory]::Delete(("\\?\" + $tempProject), $true) }
    if ($ownsUserDir -and (Test-Path -LiteralPath $userDir)) { [System.IO.Directory]::Delete(("\\?\" + $userDir), $true) }
}
