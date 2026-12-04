# Fractured Gravity: Computer Games Project, Group 1

Team project in the course "Computer Games & Visual Effects 1+2", University of Tübingen, winter term 26/27 (Steam Ready Track). Theme: *Fractured Gravity*.

An underwater swarm game in 2D side view: we don't control the school of fish, we control gravity. Place Gravity Fields that pull or push the swarm past hazards and enemies, and bring as many fish as possible to the goal.

## Getting started

1. Install Git LFS and run `git lfs install` once. Without it, images and sounds arrive as small text files and the project is broken.
2. Install **Godot 4.7.2-stable, Standard variant** (not .NET) from the [official archive](https://godotengine.org/download/archive/). Everyone uses exactly this version. Avoid Steam, itch.io and package managers: they update Godot on their own, and a different version rewrites project files.
3. Clone the repo with its HTTPS URL, start Godot, choose **Import** and select `game/project.godot`.
4. After the first import, `git status` must be clean. If it is not, don't commit; check the Godot version (*Help → About*).
5. Press F5 to run the game.

## Repository layout

- `game/`: the Godot project (`project.godot`) with assets, scenes and scripts
- `docs/`: team documentation; it can be outdated, the code is the reference
- `rl/`: reinforcement learning experiments in Python, separate from the game
- `.github/`: pull request and issue templates
- `AGENTS.md`: rules for AI coding agents and a detailed map of the code; `CLAUDE.md`, `GEMINI.md` only point to it

## Working together

- Every task is an issue on the GitHub Project board. Create its branch from the issue; changes reach `main` only through a pull request that uses the template. `main` must always run.
- Pull before opening Godot; close Godot before pulling or switching branches.
- Stage everything with `git add -A`, so `.uid` and `.import` files are included.
- Move or rename files only in Godot's FileSystem dock, never in Explorer or Finder.
- One person edits a scene (`.tscn`) at a time, tracked with the `scene-lock` label. Never merge `.tscn`/`.tres` conflicts by hand: keep one side and redo the other side's changes in Godot.
- Change Project Settings (Input Map, layers, autoloads) only after agreeing as a team.
- Tuning values belong in `@export` variables or `.tres` resources, so they can be changed in the inspector.
- Images, audio, fonts and models go through Git LFS (see `.gitattributes`). Videos and raw footage stay out of the repo.

## AI agents

Coding agents follow `AGENTS.md`. Update it in the same pull request whenever a change affects what it describes.

## Contact

Communication on Discord, tasks on the GitHub Project board.
