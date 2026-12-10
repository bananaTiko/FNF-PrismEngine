# Script function packs

Prism scripts have their own functions. Some functions from other engines are useful too. They
ship in packs, and a script turns a pack on itself. Nothing changes until the script asks.

The pack code is `source/psychlua/ScriptLibs.hx`.

## Turn a pack on

Put the call near the top of the script, before the code that uses the functions.

```lua
useLib('codename')   -- Lua
```

```haxe
useLib('codename');  // HScript and .prism
```

The call works in Lua, HScript and `.prism`. It adds the functions to that one script only.

Ask what is on:

| Function | Answers |
| --- | --- |
| `hasLib('codename')` | `true` when the pack is on |
| `getLibs()` | the packs this script turned on |
| `listLibs()` | every pack name the engine knows |
| `libDescription('vslice')` | what a pack adds |

A pack never replaces a function the engine already has. If Lua already has
`screenCenter`, the pack keeps the engine's version.

## `codename`

Helpers that Codename Engine gives its scripts.

| Function | Does |
| --- | --- |
| `switchState('FreeplayState')` | opens a state by class name. Short names are also tried under `states.`, `backend.` and `objects.` |
| `resetState()` | restarts the current state |
| `openSubState(subState)` | opens a substate |
| `closeSubState()` | closes the open substate |
| `createInstance('flixel.text.FlxText', [0, 0, 100])` | builds an object and returns it. HScript and `.prism` only: Lua keeps its own `createInstance` that saves into a variable |
| `screenCenter(obj, 'xy')` | centers an object, or a Lua tag in Lua. `'x'` and `'y'` center one axis |

## `vslice`

Time helpers from V-Slice's Conductor. Times are in milliseconds, like `getSongPosition()`.

| Function | Does |
| --- | --- |
| `stepToTime(step)` | step number to time |
| `beatToTime(beat)` | beat number to time |
| `timeToStep(time)` | time to step |
| `timeToBeat(time)` | time to beat |
| `getCurrentStep()` | current step as a decimal |
| `getCurrentBeat()` | current beat as a decimal |
| `getSongPosition()` | current song time |

## Add a pack

1. Add the name to `ScriptLibs.NAMES`.
2. Add a line to `ScriptLibs.DESCRIPTIONS`.
3. Write a `static function` that returns `Array<{name:String, fn:Dynamic}>`.
4. Add the name to the `switch` in `ScriptLibs.functions`.

Keep each function to plain engine calls, so Lua and HScript get the same code.
