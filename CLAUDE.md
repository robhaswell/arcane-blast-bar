# Arcane Blast Bar

A World of Warcraft addon for **WoW Forever** (interface 16001; the retail 12.x client with Midnight-style addon
restrictions) that shows a Mage's Arcane Blast stacks and their 18 s window as a bar. Optional EllesmereUI
integration: its look and options match EllesmereUI's Cooldown Manager tracking bars. Intended for CurseForge.

## Hard rules

- **EllesmereUI is all-rights-reserved.** Never copy its code, textures or fonts into this repo. At runtime we may
  read its public globals and settings and call its exported functions, always checked for existence first, and the
  addon must work (with its own look) when EllesmereUI is missing or changes.
- Never write to another addon's SavedVariables or settings tables.
- **Never call game (C) APIs inside a Lua coroutine** on this client (it crashed the client; see goblin-mode's
  `docs/kb/architecture.md`). Don't `pcall` C APIs with bad arguments to probe them.
- Aura values may be **secret** in combat: test with `issecretvalue` before comparing or doing arithmetic.
- Display only: no protected actions.
- No personal data (character names, realm, account) in code, tests or docs.

## Facts the design rests on

From the user's combat logs (2026-11-24), recorded in goblin-mode's `docs/kb/mage-spells.md`: the stack aura is
400573 (a harmful aura on yourself) for every stack and rank; each successful cast adds one stack in the same
millisecond; cap 4; 18 s from the first stack, never extended. A client bar on the aura restarts at full on every
new stack (the 2nd included), because the client re-stamps the duration as the time left; that's why this addon uses
a fixed 18 s total. Verified on video 2026-11-24, where this addon drained smoothly in combat. Cast IDs: 400574,
1239696, 1239697, 1239699, 1239700.

## Layout

The repo root is the addon folder (`ArcaneBlastBar.toc`). `tests/` is offline: run
`& "$env:LOCALAPPDATA\Programs\LuaJIT\bin\luajit.exe" tests/run.lua` from the repo root.

## Defaults

Installing the addon is the player's opt-in, so its core display is on by default. **After the first public
release**, anything new that shows or changes something for existing users defaults off (the spirit of EllesmereUI's
"zero behavior change without opt-in" rule); bug fixes excepted. Until then (no public users yet) the user decides.

## Releasing (CurseForge)

`.github/workflows/release.yml` runs the tests, then the BigWigs packager: a pushed tag `vX.Y.Z` packages the
addon (`.pkgmeta` leaves out `tests/` and this file) and uploads it to CurseForge (WoW Forever, from
`## Interface: 16001`) and a GitHub release. Running the workflow by hand is a dry run: zip as an artifact, no
upload. To release: bump `## Version` in the TOC, add the version to `CHANGELOG.md` (the notes users see), commit,
`git tag vX.Y.Z`, `git push --tags`. Needs the
`CF_API_KEY` repository secret and `## X-Curse-Project-ID` in the TOC.

## Working conventions

- Commit and push when a piece of work is done (remote `origin`, branch `main`).
- Release flow: the game loads a separate worktree, `..\arcane-blast-bar-live`, through the junction
  `_forever_\Interface\AddOns\ArcaneBlastBar`. Promote a reviewed commit with
  `git -C ..\arcane-blast-bar-live checkout --detach <commit>`, then `/reload`. Never point the junction at the dev
  tree, and don't edit the live worktree.
