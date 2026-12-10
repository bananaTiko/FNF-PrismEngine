# Porting candidates from other engines

A survey of FNF forks, listing only things Prism does not already have. Paths are in the other
engine's repo. Effort is for a port into `source/` here, not for building the feature from scratch.
Sections 1-5 are the first pass (taken at `fd828dd`); sections 6-9 are a second pass over four more
repos found since.

Some of the first pass has landed since: the eight colourblind modes (Synapse), the v-slice
health-icon thresholds (ALE-Psych), the visualizer and GIF stage objects (ALE-Psych) and a batch of
Lua/HScript getters. The crash screen, script-error overlay, hold splashes, scripted stages and
character motion JSON were ported and then deliberately removed, so they are on the menu again.

Landed since, from the second pass: pluggable scoring (`backend/scoring/`, Psych / Wife3 /
osu!mania / V-Slice behind `ClientPrefs.scoreSystem`), Unknown-Engine's Fever mode
(`backend/Fever` + `objects/FeverVisualizer`, chart events and `onFeverStart`/`onFeverEnd`),
ALE-Psych's script hot reload (`debug/HotReload`, `scriptHotReload`), and PlusEngine's health-icon
bounce styles (`healthIconBounce`, `Old`/`Lerp`/`Spring` in `HealthIcon`).

Landed since, from the Phoenix-Engine TODO list and the Troll/Slushi trees: the dark flixel-ui
widget atlas (Troll, as `assets/embed/images/psych-ui/dark/` behind `backend/ui/PsychUITheme.hx`),
the freeplay grouping option (`groupSongsBy`), favourite songs as the menu theme, a central
`reducedMotion` switch, mouse navigation in the Credits/Achievements/Mods menus, WebM video lookup,
`Native.getHWNDWindow()`/`getRAM()`, and `backend/DesktopFx` over the `sl-windows-api` payload that
was already a dependency. Character Mix grouping and the chart-format converter stay open.

---

## 1. Unknown-Engine (`UnknownTeam-CN/Unknown-Engine`)

Psych 1.0.x fork with our exact file layout, so most additions are drop-in shaped.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Fever mode + spectrum visualizer** — scriptable `misses`/`accuracy`/`combo` conditions, `Fever Enabled` / `Fever Mode` / `Fever Check` / `Fever Launch` chart events, `onFeverStart` / `onFeverEnd` callbacks, and a real radix-2 FFT rainbow overlay over `lime.media.AudioSource` with a fake-spectrum fallback | `objects/FeverVisualizer.hx`, `states/PlayState.hx` (fields 285-292, 837-842, 2056, 2968-2985, 3014-3145) | ~735 | low |
| **Results screen + hit graph** — score scramble, WIFE letter rank, judgement tally, and a per-note timing scatter plot with window guide lines | `states/ResultsScreen.hx`, `objects/HitGraph.hx`, `backend/RatingUtil.hx` | ~570 | medium |
| **WIFE letter rank alone** — `(MFC) AAAAA` style prefixes (MFC/GFC/FC/SDCB) over 16 accuracy thresholds | `backend/RatingUtil.hx` (67) | 67 | low |
| **`InputMode` prompts** — device-aware "ENTER" / "A" hints from `Controls.controllerMode`, re-resolved live | `ui/InputMode.hx` | 85 | low |
| **First-launch language picker** — builds itself from the `.lang` files present, which suits our 11-language cut | `substates/FirstLaunchLanguageSubState.hx` (+3 lines in `TitleState`) | 202 | low |

Skip: their video events and audio-format work (ours are ahead), and never port their `PlayState`
wholesale — the delta is Fever + Change Stage + replay hooks, and it would drop our subtitles,
widescreen, Sserafim stage and v-slice events.

---

## 2. FNF-PlusEngine (`LeninAsto/FNF-PlusEngine`)

Psych 1.0.4 fork, closest to us in base. Headline addition is a full NotITG-style modchart engine.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Modchart engine** — 56 modifiers (Drunk, Tornado, Radial, Reverse, Stealth, Perspective, ...), named playfields, 3D quaternion pipeline with near-plane clipping, Lua bridge, and its own editor. Only ~10 PlayState hooks and one `MODCHART_ALLOWED` define | `source/modchart/`, `psychlua/ModchartFunctions.hx`, `states/editors/ModchartEditorState.hx` | ~14.5k | high |
| **Judgement counter HUD** — always-on Sick/Good/Bad/Shit/Miss rows that pop on increment; our `ratingsData[i].hits` already has the data | `states/play/JudgementCounter.hx` | 63 | low |
| **Play modes** — Perfect Mode (insta-kill below Sick), No Drop Penalty, Opponent Drain (floored at 0.2) | `states/play/PlayModes.hx` + 3 hooks | 27 | low |
| **Extended rating names** — Flawless, plus Perfect/Marvelous/Legendary above 100% accuracy; our `ratingStuff` still stops at `Perfect!!` | `states/play/RatingNames.hx` | 32 | low |
| **Compiled chart cache** — normalises a chart once and caches to disk keyed on source hash + engine version | `backend/CompiledChartCache.hx`, `backend/SongLoadPlan.hx` | ~470 | medium |
| **`HealthIconHud` bounce modes** — Old / lerp / spring, applied to health icons and GF; we have no `iconBounceType` at all | `states/play/HealthIconHud.hx` | 135 | low |

Skip: their `scripting/` rewrite, `ModSecurity`, the Material-3 UI kit, the Android launcher work,
and the dead StepMania parser (we already import `.sm`/`.ssc`/`.osu` through moonchart).

---

## 3. FNF-SynapseEngine (`Joalor64/FNF-SynapseEngine`)

Psych 0.6.3 fork; most of its tree is an older subset of ours. Its value is modder tooling.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **In-game crash screen** — red gradient, full trace, ESC to quit, ENTER to open the issue page, replacing the blocking `window.alert` in `Main.hx` | `states/CrashState.hx` | 56 | low |
| **Script-error overlay** — last 6 script errors for 6 s, repeats folded into `[x7]`, one popup per unique error; complements our manual F1 console | `debug/ScriptErrorOverlay.hx`, `scripts/ScriptErrorHandler.hx` | 178 | low |
| **Hold-note splashes** — start/hold/end animation clipped to the hold length and faded with the receptor; we only have tap splashes | `objects/SustainSplash.hx` + ~30 PlayState lines | 84 | medium |
| **Scripted stages and menus** — a stage or a whole state replaced by a `.hx` script (`Paths.findStateScript`) | `states/stages/ScriptedStage.hx`, `states/ScriptedState.hx` | ~270 | medium |
| **Six colourblind modes** — ours has three | `shaders/Colorblind.hx` | 45 | low |
| **Per-character motion JSON** — `floating`, `orbit`, `scare_bf`, `health_drain` on the character file | `Character.hx` | ~60 | low |

Skip: their 1755-line `OptionsSubState`, `CrossFade`, and the `Alphabet` tags we already cover.

---

## 4. ALE-Psych (`ALE-Psych-Crew/ALE-Psych`)

Heavily restructured fork (`core/`, `funkin/`, `api/`); map its layout to ours before touching it.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Debug tray** — 3-mode overlay: FPS + GC, version/commit, step/beat/section, state and substate, object/camera counts, asset roots, plus pack-defined fields from `data/debug.json` | `core/objects/DebugTray.hx`, `DebugField.hx` | 355 | low |
| **Script hot reloading** — 100 ms mtime watcher that rebuilds the running scripted state/substate on edit | `core/debug/HotReloading.hx` | 154 | low-medium |
| **Audio visualizer objects** — bar visualizer, polygon spectrogram, spectrogram sprite; we already ship `funkin.vis` and use `SpectralAnalyzer` in the ABot stage props | `funkin/visuals/objects/Visualizer.hx`, `PolygonSpectogram.hx`, `SpectogramSprite.hx` | ~500 | low |
| **GIF stage art** — one helper so a `.gif` works as a sprite, a looping backdrop or a texture; we already ship `flxgif` but only use it for mod-menu icons | `core/visuals/GifUtil.hx`, `funkin/visuals/objects/Gif.hx` | ~150 | low |
| **Health-icon thresholds** — v-slice `icons/<name>.json` with `healthAnimations: [{name, percent}]`, so icons lose it in steps instead of Psych's single toggle | `core/structures/JsonIcon.hx`, `funkin/visuals/game/Icon.hx:114-136` | ~120 | low-medium |
| **Custom-vs-default save split** — diff loaded save fields against current defaults so a changed default reaches old saves | `funkin/config/Save.hx:29-105` | ~75 | medium |

Skip: their `PlayState`/`Stage`/`StrumLine` core, the `ScriptsManager` rewrite, the macro layer,
the `Paths` rewrite, and the `ale-ui` menus.

---

## 5. Dragon-Engine (`DibyoExcel/Dragon-Engine`)

Old Psych 0.x fork turned mania engine. Its reusable code sits in `source/dge/`; the rewritten
`PlayState.hx` (7.5k lines) and `Note.hx` (1.5k) are not portable.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Custom cameras** — named `FlxCamera`s with independent zoom, creatable per mod, so a chart can render to a second viewport; we only have `camGame`/`camHUD`/`camOther` | `PlayState.hx:161-162`, `:7123-7134`, `:3852-3860` | ~40 | low |
| **Extra shaders** — GrayScale, ColorInvert, BlackAndWhite, Posterize, ColorSingle, ColorRGBSwap, PixelSprite; none exist in our `source/shaders/` | `dge/shaders/` | ~250 | low |
| **Nineslice UI kit** — stretchable menus from nine sprites, plus ellipsis fitting | `dge/obj/ui/NinesliceSprite.hx`, `NinesliceButton.hx`, `MenuItem.hx` | ~450 | low-medium |
| **Free-text options** — `stringfree` / `hex` option types with an on-screen text entry; our `Option.hx` can only cycle a fixed array | `dge/states/options/custom/TypedValueSubState.hx` | 234 | low-medium |
| **In-engine file picker** — directory browser with type icons, remembers the last folder; our editors use a native dialog that has no Android path | `dge/states/FilePickerState.hx`, `StorageIcon.hx` | ~300 | medium |
| **Skinned combo/rating** — sprite groups instead of plain HUD text, with per-hit tweens | `dge/obj/game/ComboSpr.hx`, `PlayState.hx:163-165` | ~200 | medium |

Skip: the keycount/mania system, their parallel input layer, wallpaper mode, the VLC wrapper, and
the vendored flixel/openfl/lime overrides.

---

## 6. T-Bar Engine (`TBar09/FNF-tbarEngine`)

0.7.3 fork that grew Codename features. 173 files under `source/`, so the small pieces below are
cheap and the big two are not.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Window scripting** — `setWindowProperty` (borderless, always on top, resizable…), `setWindowPosition`, `windowScreenCenter`, `setWindowTitle`, `windowAlert`, `windowTweenX/Y/Resize`. Nothing in our Lua API can touch the window today | `psychlua/ExtraFunctions.hx:305-391` | ~90 | low |
| **`doTweenNumber`** — tweens a plain script number over time with an ease and completion callback; we can only tween object properties | `psychlua/ExtraFunctions.hx:269-296` | 28 | low |
| **`parseJSON`** — JSON text to a Lua table in one call | `psychlua/ExtraFunctions.hx:297-321` | 25 | low |
| **`hasField`** — field existence check on an object or map without reflection tricks | `psychlua/ReflectionFunctions.hx:261` | 25 | low |
| **`browserLoad` / `getDataFromURL`** — open a URL in the browser, and fetch text synchronously | `psychlua/ExtraFunctions.hx:280-304`, `backend/util/CoolUtil.hx` | ~60 | low-medium |
| **Crash handler that keeps the game** — a crash returns to the main menu instead of quitting, F2 writes the log, and the screen itself can be replaced by an HScript | `backend/debug/CrashHandlerState.hx` | 120 | low-medium |
| **Note design import/export** — saves and loads the note colours to a `.json` through a `FileReference` dialog; our `NotesColorSubState` has the palette and clipboard but no file I/O | `options/NotesSubState.hx:740-800` | ~60 | low |
| **3D support** — Away3D models plus a flixel3d layer, addable from HScript/`runHaxeCode` inside mods | `source/away3d/`, `source/flixel/flx3d/` | whole packages | high |

Skip: the vendored `lime/`, `flxanimate/` and `hscript/` copies, their chart editor, and the
hxvlc video work (we already have `hxvlc` wired through `VideoSprite`).

---

## 7. Psych Engine Mint (`inky03/PsychEngineMint`)

1.0.4 fork, deliberately mod-compatible with upstream. Most of what it advertises is already in
this tree, which is why an earlier draft of this section was wrong: `backend/NoteTypesConfig.hx`,
`objects/MusicPlayer.hx` (freeplay play/pause, scrub, pitch, progress bar), `shaders/RGBPalette.hx`,
`ColorSwap.hx`, `WiggleEffect.hx` and `RainShader.hx` are all here, and freeplay already has search,
sort modes and favourites.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Global scripts** — one resident script class a pack can load before its own scripts, instead of a script per file | `scripting/GlobalScripts.hx` | 147 | low-medium |

Nothing else here is worth taking: the rest of its class list is its own scripting framework
(`FunkinModule`, `FunkinHscript`, `FunkinGlobalHscript`…) and chart-editor internals
(`EventNoteGui`, `EditorSustain`).

---

## 8. Psych Continued (`MeguminBOT/FNF-PsychEngine`)

Stock Psych modernised (Flixel 6, `hxscript`, `hxluajit`) and split into systems. Most of it does
not fit our tree, but these pieces are self-contained and solve things we hardcode.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Pluggable scoring** — Psych, Wife3, osu!mania and V-Slice accuracy behind one `ScoreSystem` interface, chosen in options; ours is Psych with fixed maths | `backend/scoring/` (9 files) | ~1400 | medium |
| **Replays** — every hit plus its timestamp to a compact binary, played back 1:1 | `backend/replay/` (3 files) | 331 | medium |
| **Profiles and score DB** — local player profiles, unlimited highscores and a skill rating | `backend/profiles/` (4 files) | 667 | medium |
| **Configurable perf overlay** — ours is a 74-line FPS + memory text; theirs adds peak memory, CPU/GPU/VRAM (optional `hxhardware`) plus position, colour, font size and refresh rate settings | `debug/FPSCounter.hx`, `debug/GPUMemory.hx` | ~500 | low |
| **Background song scan + cached stats** — our freeplay already searches, sorts and favourites, but reads charts on the spot; theirs scans into a small DB with cached per-chart stats so the list does not stall | `backend/freeplay/` (5 files) | ~1600 | medium |
| **Note skin system** — Modern/Folder, Classic and Legacy skins behind an `INoteSkin` service, with a config format for both | `backend/noteskin/`, `backend/NoteSkinConfig.hx` | ~2400 | high |

Skip: the MinaCalc/osu!mania difficulty ports, the `.osz` converter, ModSecurity, mobile, and the
`EventRunner`/`CutsceneRunner` split of `PlayState` (a refactor, not a feature).

---

## 9. Plus Engine, maintained (`Psych-Plus-Team/FNF-PlusEngine`)

The living successor to the LeninAsto fork in section 2 (1.3-prerelease, 455 files). The modchart
engine there has grown to 112 files, so the only realistic targets are the small modules.

| Feature | Where | Size | Effort |
| --- | --- | --- | --- |
| **Window tweens** — `winTweenX/Y/Size` and immediate `setWindowX/Y/Size`, behind `WINDOWS_FUNCTIONS_ALLOWED` | `psychlua/WindowsFunctions.hx`, `psychlua/backend/WindowTweens.hx` | 291 | low |
| **Tagged video sprites** — `precacheLuaVideoSprite` plus a runtime that owns camera, volume, front/behind and auto-pauses on countdown, game over and pause | `psychlua/VideoFunctions.hx` | 573 | medium |
| **ActorFrame** — NotITG-style actor tree exposed to Lua: frames that hold sprites with their own transforms, plus render-to-texture sources | `psychlua/backend/actorframe/`, `psychlua/ActorFrameFunctions.hx` | ~1230 | high |

Skip: `states/plus/FreeplayStatePlus.hx` and the Material 3 UI kit (a whole visual language), the
StepMania parser (we already import `.sm` through moonchart) and `cpp/vm/tracy`.

---

## Other repos worth a look

Vetted but not surveyed yet: `Psych-Slice/P-Slice` (v-slice crossover — we already take stage and
event code from it), `Equinoxtic/EquinoxEngine`, `AlsoGhostglowDev/FNF-TBarEngine-Fork` (the 0.6.3
T-Bar), and upstream `ShadowMario/FNF-PsychEngine` 1.0.4 itself — a three-way diff against our base
would catch anything the forks above took from it.

---

## Suggested order

1. `CrashState` and the script-error overlay (Synapse) — smallest, helps every bug report.
2. Judgement counter, play modes, extended ratings, health-icon bounce (PlusEngine) — four low
   effort options that change how a song feels.
3. Fever mode (Unknown-Engine) and custom cameras (Dragon) — self-contained gameplay/visual wins.
4. Debug tray and script hot reload (ALE-Psych) — modder quality of life.
5. Results screen, then the PlusEngine modchart engine — the two big ones; both need a session
   (and art, for the results screen) of their own.

### Second pass

1. The Lua batch from T-Bar (`doTweenNumber`, `parseJSON`, `hasField`, the window functions) and the
   window tweens from Plus Engine — all small, and together they close the biggest remaining gaps in
   the script API.
2. The T-Bar crash handler that returns to the menu, then global scripts (Mint) — the note-design
   export is small but narrow, and 3D is its own project.
3. Pluggable scoring systems and replays (Psych Continued) — the two that need playtesting to get
   right, so budget a session each.
4. Note skins (Psych Continued) and ActorFrame (Plus Engine) — the big ones; only worth it if you
   want that specific capability.
