# Arcane Blast Bar

## 1.0.1

- Fixed: an Arcane Blast that landed in the last moment of the 18-second window could start a new stack 1
  while the bar counted it as one more stack; the bar then ran a stack behind (and a little late) for the next
  window.
- `/abb debug` writes a diagnostic log to the addon's saved variables (off by default), to help with bug
  reports; `/abb debug clear` empties it.

## 1.0.0

First release.

- A bar for a Mage's Arcane Blast stacks and their 18-second window: the fill shows the time left (or the
  stacks), with name, stack count and timer texts.
- Never jumps back to full when the game refreshes the aura on later stacks: the window is always 18 s from the
  first stack.
- Four stack blocks beside the bar, like a class resource, with their own colours, size, spacing and position.
- Stack Color: the bar and the blocks change colour at a stack count you choose.
- Works in combat.
- EllesmereUI (optional): its own section in the EllesmereUI options with the Tracking Bar and class resource
  options, a live preview, Copy Style From your Tracking Bar presets and bars, EllesmereUI's textures and font,
  and Unlock Mode support.
- Without EllesmereUI: `/abb unlock`, `/abb lock`, `/abb preview`, `/abb reset`.
