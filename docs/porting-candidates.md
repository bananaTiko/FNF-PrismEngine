# Porting candidates from other engines

A survey of five FNF forks, done against this tree (`source/` at `fd828dd`), listing only things
Prism does not already have. Paths are in the other engine's repo. Effort is for a port into
`source/` here, not for building the feature from scratch.

Nothing in this file is implemented yet — it is a menu to pick from.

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

## Suggested order

1. `CrashState` and the script-error overlay (Synapse) — smallest, helps every bug report.
2. Judgement counter, play modes, extended ratings, health-icon bounce (PlusEngine) — four low
   effort options that change how a song feels.
3. Fever mode (Unknown-Engine) and custom cameras (Dragon) — self-contained gameplay/visual wins.
4. Debug tray and script hot reload (ALE-Psych) — modder quality of life.
5. Results screen, then the PlusEngine modchart engine — the two big ones; both need a session
   (and art, for the results screen) of their own.
