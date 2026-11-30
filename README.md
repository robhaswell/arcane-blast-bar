# Arcane Blast Bar

A World of Warcraft: Forever addon that shows a Mage's **Arcane Blast stacks** and their **18-second window** as a
bar, the way other classes see their resources.

- The fill shows either the time left (18 s from the first stack; later stacks don't extend it) or the stacks (of
  4, with dividers).
- One stack shows as 1. The bar never jumps back to full when the game refreshes the aura on the 3rd and 4th
  stack, because the total is always 18 s from the first stack.
- Four stack blocks beside the bar (above or below it, left or right when vertical), like a class resource.
- It works in combat: each Arcane Blast cast adds a stack, and the aura corrects the count whenever the game lets
  addons read it.

## EllesmereUI

EllesmereUI is optional. With it installed, Arcane Blast Bar:

- adds its own section to the EllesmereUI options with the same options as the Cooldown Manager's **Tracking
  Bars** (size, texture, text positions and colours, strata, reverse fill, smooth bars, icon, visibility), the
  Unit Frames **class resource** options for the stack blocks, and a live **preview** above the options;
- can **copy the look of a Tracking Bar preset, or of one of your Tracking Bars** (Copy Style From, then Apply to
  Bar). It only reads EllesmereUI's data and never changes it;
- uses the Tracking Bars' font and EllesmereUI's bar textures;
- registers with **Unlock Mode**, so you can move it, size it and anchor it to other EllesmereUI elements.

This is an independent addon, not part of EllesmereUI, and uses only EllesmereUI's public plugin API.

## Without EllesmereUI

`/abb unlock` to drag the bar, `/abb lock` to fix it, `/abb preview` to show a sample, `/abb reset` to restore the
defaults.

`/abb debug` turns on a diagnostic log (saved with the addon's settings on /reload or logout) for bug reports;
`/abb debug clear` empties it.

## Development

Pure logic is tested offline with LuaJIT: `luajit tests/run.lua` from the repo root.

## License

MIT, copyright (c) 2026 Rob Haswell. See [LICENSE](LICENSE).
