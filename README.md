# VirtualGamepad

A virtual gamepad for your mouse, for World of Warcraft clients with the gamepad UI, such as
WoW Forever.

If you play with a gamepad and a mouse, some things in the gamepad UI only react to the gamepad,
which may have gone to sleep by then. This addon puts a gamepad on the screen. Clicking one of
its keys does what the real key would do, in combat too.

## Features

 * All keys: A, B, X, Y, the D-pad, the shoulder buttons and triggers, the menu buttons, and pressing the sticks. Holding a key works too
 * Keys that do nothing right now are faded
 * Collapses to a small icon while there is nothing to click, and expands when a window opens
 * The A, B, X and Y hints below windows can be clicked too. The options say for which windows
 * Only appears while the game shows its gamepad UI, never with keyboard and mouse

## How to use it

 * **Click the icon in the middle** to collapse or expand the gamepad
 * **Right-click the gamepad** for the menu with the options
 * **Drag it** to move it, and **turn the mouse wheel over the icon** to change its size. Neither works in combat
 * `/vgp` opens the options: size, transparency, automatic hiding, and the windows with clickable hints

## Good to know

 * Pushing the sticks is not possible, because that is not a key.
 * The keys do what they do in windows. They do not run, jump or cast: for that, addons may not press keys for you.
 * In combat, the game does not let addons move or hide these buttons. So the place of the gamepad and of the hints can block clicks even while you do not see them. If that bothers you, turn off some windows in the options.
 * For some windows, the hints only work in combat after you have opened the window once out of combat. The options say which.
 * The hints below the popup for the amount to split or buy only work out of combat, because it opens in a different place each time.

## Translations

The texts are in [`Locales.lua`](Locales.lua), and the description for the addon list is in
[`VirtualGamepad.toc`](VirtualGamepad.toc). Pull requests to improve them are welcome. The test
fails when a language lacks a text.

## Development

The test runs Blizzard's own gamepad code with fake widgets. It needs the `forever` branch of
[wow-ui-source](https://github.com/Gethe/wow-ui-source):

```
git clone --depth 1 --branch forever https://github.com/Gethe/wow-ui-source
lua5.1 tests/test.lua VirtualGamepad.lua wow-ui-source
luacheck .
```

Some things only the game can check, such as protected buttons, taint and the size of the texts. Link
a git checkout into `Interface\AddOns` and type `/vgptest`. Do it once with a window with hints open,
and once in combat: tests that do not apply are skipped. The released package does not have this
command.

Pull requests run the test and `luacheck`, and build a package without publishing it. `v*` tags
publish to CurseForge.
