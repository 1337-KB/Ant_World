# Finishes moving the Ant World scripts into their new folders.
# The new copies are already in place; this removes the old copies left behind in their old spots.
# Close Godot before running it. Run it from this folder with:
#     powershell -ExecutionPolicy Bypass -File .\tidy_old_files.ps1

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$moves = @(
    @("dragonfly.gd", "creatures\dragonfly.gd"),
    @("fish.gd", "creatures\fish.gd"),
    @("lake_life.gd", "creatures\lake_life.gd"),
    @("sky_life.gd", "creatures\sky_life.gd"),
    @("creatures\red_ant.gd", "creatures\red_ants\red_ant.gd"),
    @("creatures\red_queen.gd", "creatures\red_ants\red_queen.gd"),
    @("bark.gd", "world_content\flora\bark.gd"),
    @("cactus_maker.gd", "world_content\flora\cactus_maker.gd"),
    @("corn_field.gd", "world_content\flora\corn_field.gd"),
    @("farm.gd", "world_content\flora\farm.gd"),
    @("foliage_cards.gd", "world_content\flora\foliage_cards.gd"),
    @("hill_grass.gd", "world_content\flora\hill_grass.gd"),
    @("meadow_grass.gd", "world_content\flora\meadow_grass.gd"),
    @("more_trees.gd", "world_content\flora\more_trees.gd"),
    @("oak_tree.gd", "world_content\flora\oak_tree.gd"),
    @("plant_burn.gd", "world_content\flora\plant_burn.gd"),
    @("plant_sway.gd", "world_content\flora\plant_sway.gd"),
    @("trees.gd", "world_content\flora\trees.gd"),
    @("woodlands.gd", "world_content\flora\woodlands.gd"),
    @("woodland_landmarks.gd", "world_content\flora\woodland_landmarks.gd"),
    @("lily_pad.gd", "world_content\flora\lily_pad.gd"),
    @("world_content\flora.gd", "world_content\flora\flora.gd"),
    @("world_content\flora_models.gd", "world_content\flora\flora_models.gd"),
    @("world_content\seed_clock.gd", "world_content\flora\seed_clock.gd"),
    @("world_content\spring_grass.gd", "world_content\flora\spring_grass.gd"),
    @("world_content\water.gd", "world_content\water\water.gd"),
    @("world_content\river_water.gd", "world_content\water\river_water.gd"),
    @("world_content\river_life.gd", "world_content\water\river_life.gd"),
    @("world_content\waterfall.gd", "world_content\water\waterfall.gd"),
    @("world_content\leaf_raft.gd", "world_content\water\leaf_raft.gd"),
    @("world_content\campfire.gd", "world_content\fire\campfire.gd"),
    @("world_content\fire.gd", "world_content\fire\fire.gd"),
    @("world_content\flame_fx.gd", "world_content\fire\flame_fx.gd"),
    @("world_content\piece.gd", "world_content\structures\piece.gd"),
    @("world_content\placeable.gd", "world_content\structures\placeable.gd"),
    @("world_content\furniture_model.gd", "world_content\structures\furniture_model.gd"),
    @("world_content\lamp_model.gd", "world_content\structures\lamp_model.gd"),
    @("world_content\log_maker.gd", "world_content\structures\log_maker.gd"),
    @("world_content\red_nest.gd", "world_content\structures\red_nest.gd"),
    @("world_content\den.gd", "world_content\structures\den.gd"),
    @("cabin.gd", "world_content\structures\cabin.gd"),
    @("rock_maker.gd", "world_content\structures\rock_maker.gd"),
    @("rock_chunk.gd", "world_content\structures\rock_chunk.gd"),
    @("targeting.gd", "combat\targeting.gd"),
    @("poison_shot.gd", "combat\poison_shot.gd"),
    @("rock_shot.gd", "combat\rock_shot.gd"),
    @("web_shot.gd", "combat\web_shot.gd"),
    @("poison_puddle.gd", "combat\poison_puddle.gd"),
    @("web_patch.gd", "combat\web_patch.gd"),
    @("graphics.gd", "visuals\graphics.gd"),
    @("look.gd", "visuals\look.gd"),
    @("terrain_look.gd", "visuals\terrain_look.gd"),
    @("effects.gd", "visuals\effects.gd"),
    @("debug_tools.gd", "debug\debug_tools.gd"),
    @("perf_monitor.gd", "debug\perf_monitor.gd"),
    @("camera_3d.gd", "debug\camera_3d.gd"),
    @("disasters.gd", "managers\disasters.gd"),
    @("hiding.gd", "managers\hiding.gd"),
    @("managers\ambience.gd", "managers\sound\ambience.gd"),
    @("managers\ant_steps.gd", "managers\sound\ant_steps.gd"),
    @("managers\bush_rustle.gd", "managers\sound\bush_rustle.gd"),
    @("managers\grass_steps.gd", "managers\sound\grass_steps.gd"),
    @("managers\wind_synth.gd", "managers\sound\wind_synth.gd"),
    @("managers\weather.gd", "managers\weather\weather.gd"),
    @("managers\rain_look.gd", "managers\weather\rain_look.gd"),
    @("managers\atmosphere.gd", "managers\weather\atmosphere.gd"),
    @("node_3d.tscn", "debug\node_3d.tscn")
)

$hasGit = [bool](Get-Command git -ErrorAction SilentlyContinue) -and (Test-Path (Join-Path $root ".git"))
if ($hasGit) {
    git add -A
    git commit -q -m "Snapshot before tidying old files after the folder reorganisation"
    Write-Host "Saved a git snapshot first, so this can be undone."
}

$removed = 0
$kept = @()
foreach ($m in $moves) {
    $old = Join-Path $root $m[0]
    $new = Join-Path $root $m[1]
    if (-not (Test-Path $new)) {
        $kept += $m[0]      # the new copy is missing, so the old one stays
        continue
    }
    foreach ($suffix in @("", ".uid")) {
        if (Test-Path ($old + $suffix)) {
            Remove-Item ($old + $suffix)
            $removed++
        }
    }
}

Write-Host "Removed $removed old files."
if ($kept.Count -gt 0) {
    Write-Host "Left in place because the new copy was not found:"
    $kept | ForEach-Object { Write-Host "  $_" }
}

if ($hasGit) {
    git add -A
    git commit -q -m "Reorganise project folders"
    Write-Host "Committed the new layout to git."
}

Remove-Item $MyInvocation.MyCommand.Path   # this script is not needed again
Write-Host "Done. You can open Godot now."
