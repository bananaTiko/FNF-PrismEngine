# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `//@include` and `//@libs` for `.prism` files. `//@include helpers/common.prism` replaces that
  line with the other file's code before the script is parsed, so several scripts can share one
  set of helpers. The path is relative to the script, each file is pasted once, and a loop or a
  missing file prints a comment instead of stopping the song. `//@libs codename, vslice` turns
  script packs on in `preset()`, so the body can call them without a `useLib` line.
- More `.prism` globals: `songPosition`/`curStep`/`curBeat` for timing, `clamp`, `lerp`, `sign`,
  `random`, `randomInt`, `choose` and `snap` for maths, `keys`, `hasKey`, `join`, `append` and
  `format` for data, `sprite`, `text`, `add` and `remove` for objects, `shake` and `flash` for the
  camera, `tween` and `cancelTweens` for motion, and a per-script event bus with `on`, `once`,
  `off` and `emit`. Ease names in `tween` are `FlxEase` field names.
- Opt-in script function packs from other engines (`psychlua/ScriptLibs`). A script turns one on
  with `useLib('codename')` or `useLib('vslice')` in Lua, HScript or a `.prism` file, and that
  line adds the pack's globals for that script only. `hasLib`, `getLibs`, `listLibs` and
  `libDescription` report what is on. A pack never replaces a name the engine already has.
- Pluggable scoring: `backend/scoring/` holds Psych, Wife3, osu!mania and V-Slice rules behind one
  `ScoreSystem` interface, and the new `Score System:` row in Gameplay picks one. Psych is the
  default and keeps the exact maths this engine shipped, so an untouched save plays the same. The
  other three replace the score total and the accuracy percent, and the HUD, the rating name and
  the full-combo check all follow them.
- Health icon bounce styles (`healthIconBounce`): the beat punch and its settle moved into
  `HealthIcon`, and the `Health Icon Bounce:` row offers `Old`, `Lerp` and `Spring`, the three
  names PlusEngine uses. `Old` is the previous behaviour.
- Fever mode, ported from Unknown-Engine: `backend/Fever` is the state machine and
  `objects/FeverVisualizer` draws the rainbow spectrum over the HUD with a radix-2 FFT and a
  beat-driven fallback. The chart drives it with `Fever Enabled`, `Fever Mode` (misses, accuracy
  or combo), `Fever Check` and `Fever Launch`, and scripts get `onFeverStart` / `onFeverEnd` plus
  `feverActive` / `feverReady`. No art ships with it: the halos are built at runtime.
- Script hot reloading, ported from ALE-Psych: `debug/HotReload` watches every loaded `.lua`,
  `.hx` and `.prism` file with a 100 ms mtime check and rebuilds only the changed script. Off
  unless the new `Script Hot Reload` row in Gameplay is checked, and it holds still while a song
  is paused or counting down.
- Dark widget skin ported from Troll Engine's flixel-ui atlas: the 17 grey 9-slice images ship in
  `assets/embed/images/psych-ui/dark/`, and `backend/ui/PsychUITheme.hx` builds the checkbox, radio,
  stepper, dropdown, tab and box chrome from them. The `UI Theme` row in Visuals switches between
  `Dark` (the new default) and `Psych` (the old plain black boxes), and a missing image falls back
  to the old art.
- Freeplay grouping, `Default` / `Alphabetically` / `Modpack`, saved as `groupSongsBy` and shown in
  the hint row. `G` or a click on that row cycles it; the existing sort still orders rows inside a
  group. `Character Mix` is not offered: this tree has no `characters_weeks/` data to build it from.
- Favourite Songs as the menu theme (`favsAsMenuTheme`): the menus play a random starred song's
  instrumental, skipping a favourite whose files are gone, and fall back to `freakyMenu`.
- `Reduced Motion` row in Visuals and `backend/Motion`, the single switch behind camera zooms,
  screen shakes and decorative tweens. Camera shakes go through `PsychCamera.shake`, so a stage or
  a script cannot skip it.
- `backend/DesktopFx`, the Windows GDI and desktop payload that the `sl-windows-api` dependency
  already carried but nothing called: screen effects, screenshot, taskbar and desktop-icon hiding,
  wallpaper set and restore, window alpha and border colour, notifications. Every call is opt-in
  through the new `Desktop Effects` row and off by default, because these act on the desktop.
- `Native.getHWNDWindow()` (the game's window handle) and `Native.getRAM()` (installed physical
  memory in GB) for Windows C++ builds; both return 0 elsewhere.
- WebM and MKV video lookup next to MP4 (`Paths.VIDEO_EXTS`), so a mod that ships only `.webm`
  cutscenes now plays. hxvlc decodes all three containers.
- Mouse navigation in the Credits, Achievements and Mods menus: wheel steps or scrolls, hovering
  moves the selection, clicking activates the same thing the accept key does.
- Freeplay search bar, ported from Silence Engine: a centred panel with a `>` prompt and a
  "Search songs..." hint. Click the bar or press `/` to focus, type to filter, Backspace deletes
  and Escape clears the query without also leaving freeplay. It matches the song name and its
  erect name; sort modes, favourites and the music player are untouched.
- `Censor` chart event: while it is on, characters that ship `singX-censor` poses sing those
  instead of the plain ones (toggle with `Censor`, `on`/`off`, or from a script with
  `setProperty('boyfriend.censorAnims', true)`). Packs without censored poses are unaffected.
  Our shipped characters currently ship none, so it only shows up when a mod provides them.

### Changed

- Windows desktop effects default to off, and the UI now draws the dark widget set by default.
- Freeplay caches each song's key, category rank and order index, and the selected row's rating,
  instead of rebuilding them every frame and in every sort comparison.
- `MusicBeatState` writes the fullscreen flag to save data only when it actually changes.
- The main menu re-centres its entries only when the window width changes.
- Story mode rewrites the week score only when the displayed number changes.
- `Main` runs an incremental GC cadence: memory is sampled every few seconds, a minor pass runs
  on steady growth and a major pass on large growth, with a minimum free space set at boot.

### Fixed

- A stage JSON without a `filters` field hid every object in the stage. A missing field read as
  filter 0 (raise), so each object was dropped from the song. A missing field now means visible.
- One missing animation image crashed a whole stage. `addByPrefix` throws when the atlas has no
  frames with that prefix, and this ran unguarded in `BGSprite`, `MallCrowd`, `BackgroundDancer`,
  `BackgroundGirls` and the menu character. It now logs a warning and keeps the rest.
- A broken menu character JSON, or one without `image`, `idle_anim`, `scale` or `position`, made the
  character invisible or crashed the menu. It now falls back to safe values, or hides itself.
- The menu character editor put the image name into the two animation boxes when it loaded a file,
  so saving wrote that name back as an animation. It now shows the real animation names, and it
  saves "Save Character" without an image as `menucharacter.json` instead of `.json`.
- A week JSON that could not be read stopped every week from loading. That one week is now skipped
  and reported. Week lookups also no longer read past the end of the week list.
- A stage JSON with a short `scroll`, `scale` or `color` field threw while the song loaded, and the
  stage file loader had no `catch` at all. Both now fall back instead of throwing.
- A chart with a null section crashed the song time map. It is now skipped, like the beat counter
  already did.
- V-Slice import and export could loop forever on a chart with a zero or negative BPM, and a chart
  without `timeChanges` crashed. It now uses 100 BPM and always moves forward. The exported
  difficulty list was always empty, because a second local variable hid the one that was written.
- The F12 chart preview used section 0's time for every section, so a BPM change after section 0
  put notes at the wrong time. An empty chart no longer crashes it either.
- The shader behind Sserafim now uses its pulse strength. The setter wrote the value and never gave
  it to the shader, so the chorus light did nothing. This matches V-Slice and makes the stage
  brighter during the pulses.
- The overlay shader could not compile: its helper was written with typed parameters, which GLSL
  does not have. No stage uses it yet.
- A thrown spray can stayed invisible for the rest of Philly Streets, because the "Hit Pico"
  animation hid it and nothing made it visible again.
- Turning a spotlight off twice moved the camera further out each time. The zoom bonus now applies
  once.
- The Pico ending cutscene left its extra camera and its sound running after the song. Both are now
  removed when the cutscene ends.
- Holding left or right on a decimal option changed the number on screen but never saved it. The
  hold path had no case for decimals.
- A mod's settings that were never saved yet were loaded as an array instead of a map, so every
  read and write on them failed.
- The text input in the script panels ignored its length limit on paste, and Ctrl+C and Ctrl+X did
  nothing when the selection started on the first character.
- A slider with the same minimum and maximum put its handle at an invalid position, and changing a
  slider's range left the value outside it.
- Wife3 accuracy showed -1 ("nothing judged yet") for any run that dropped below the zero line, so
  the accuracy formula switched mid-song. It now shows the clamped value.
- A chart section saved with 0 beats froze the song. `updateSection()` advanced its step target
  by the section's beat count, so 0 never moved it and the loop never ended. Both the state and the
  substate version now treat a section under one beat as four.
- A note placed at or after the last section time crashed the chart editor when it saved. The
  section search read one entry past the end of the cached section times; it is now bounded.
- Charts with more than four lanes crashed on load. The arrow colour palette only holds four
  entries, and the note and strum constructors read its length before checking for a missing entry.
- A null entry in the note group froze the frame. The note walk skipped it without moving the index.
- Freeplay's SPACE preview threw when the song's chart file was missing. It now logs the error and
  plays the cancel sound, like the ACCEPT path already did.
- Freeplay now restores each song's own last difficulty. The condition that checked it asked for a
  difficulty that was absent and present at the same time, so it never ran.
- Story Mode crashed when every week was locked and hidden, because it read the first loaded week
  with none loaded. It now returns to the main menu. Lock icons also attached to the wrong row after
  a hidden week, because they stored the unfiltered week index.
- Asking for a high score that did not exist wrote the save file to disk. Freeplay asks for every
  listed song on open, so this was one write per song. The getters now only read.
- Lifetime stats could be wiped if they loaded before the save was open: the load marked itself done
  and left the counters at zero, and the next save wrote those zeros over the real values.
- An interrupted fade transition could switch state twice, because the fade-in shared the static
  callback that the fade-out left behind.
- The volume tray crashed at boot when `soundtray/volumebox` was missing. It now logs a warning and
  stays hidden.
- A `//@libs` name that does not exist is now reported instead of being dropped silently.
- A Prism event listener that threw was called a second time with no argument, so its side effects
  ran twice. It is now called once and the error is traced.
- Script hot reload kept a script that no longer compiled in place of the working one, and left the
  file unwatched. A failed build is now rejected and the old script keeps running.
- A Lua script with a compile error leaked its Lua state and stayed in the callback list. It is now
  closed and dropped, and `stop()` clears the script's timers so they stop when the script does.
- Resyncing the vocals compared both vocal tracks against the player's vocal length, so a shorter
  opponent track was played past its end and a longer one paused too early.
- Combo popups stayed in the combo group as dead sprites for the whole song on the default stacked
  setting, so the group grew with every hit. They are now removed when they fade out.
- The health icon rebuilt its hitbox every frame for the whole song when its character JSON set a
  bounce speed. The settle now snaps once it is back to its resting size.
- A null entry in a dialogue file froze the game, because the line lookup tested the same index
  forever. It now walks past empty entries and ends the dialogue when nothing is left.
- A dialogue character JSON with no readable file, no `position` or no `scale` no longer throws. It
  falls back to the default character, `[0, 0]` and a scale of 1, and names the file in the log.
- The legacy `DialogueBox` no longer throws on a line without a `name:` part or an empty file. Both
  dialogue boxes now stop the track they faded out, not whatever is playing a second later.
- A cutscene stops the track it started when it ends or is skipped. Before, that was left to each
  caller, so the cutscene music could play on under the countdown.
- The Credits screen no longer opens a null link or parses a null colour from a short `credits.txt`
  line, and the achievements reset keeps the achievement key, so a second reset still works.
- An empty achievements list returns to the main menu instead of reading `options[0]`.
- The title screen falls back to a default intro line when `data/introText.txt` gives nothing, and
  the menu music fades are now guarded against a missing track.
- A song that names a stage with no JSON no longer breaks the loading screen's girlfriend preload.
  The loading screen also takes the worker lock when it reads the finished bitmaps, and it reuses
  one thread pool instead of leaving the threads of the old one running after every load.
- Editors: a dialogue character with no animations, an animation index left from the previous
  character, and a week with no songs no longer crash. The stage editor only reads character
  offsets from real characters, reads the right camera value, and no longer copies an image over a
  file that already exists. The splash editor fills a missing offset list, and the file dialog's
  cancel button calls the cancel callback instead of the error one.
- Scripts: `removeFromGroup` with a bad index, `addInstance` in a menu, `getPropertyFromGroup` on a
  dotted name, a non-string argument to `callMethod`, `musicFadeIn`/`musicFadeOut` with no track,
  `updateHitboxFromGroup` with a bad index, and `switchState` with a class that is not a state are
  all handled instead of throwing or doing nothing.
- Stages: the rain shader no longer divides by a zero music length, the haunted mansion no longer
  plays a ghost's scared posedue to a missing bracket, the speaker animation plays once per hit
  instead of every frame, the limo cancels its old tween, the train blows its hair once, and the
  SSerafim stage destroys its members.
- The music player and the checkbox guard a missing track and a missing atlas. A skipped video
  skips once. A sprite atlas keeps the completion listeners other code added, the note splash
  allocates one callback instead of one per hit, and the fever bars follow a window resize.
- The ghost-note cleanup while a chart is built no longer skips the entry that shifts into the
  removed slot, so a duplicate note can no longer slip through.
- The pixel dialogue box no longer crashes when a line starts. The dark red lettering walked the
  group's members with a cast, which threw on a member that was null. It now colours the alphabet's
  own letters and the font text that non-Latin languages use.
- Favourite Songs Menu Theme reaches every menu, not just the main one. The exits from a finished
  song, a game over, the pause menu, the chart editor and the other editors all started `freakyMenu`
  themselves, so the menus after them played the stock track. They now start the same track the
  menus pick.
- Starring a song in Freeplay now reaches the menu music. `ensureMenuMusic()` only started a
  track when none was playing, so `freakyMenu` stayed until something rebuilt the music, even with
  `Favourite Songs Menu Theme` on. It now swaps when the picked favourite changes, at the volume
  the old track had.
- A menu theme that cannot start now falls back to `freakyMenu` instead of stopping the boot, and a chart or a title file with no BPM keeps the last good tempo instead of dividing by a zero crochet.
- Changing a character mid-song left the previous one drawn on top of the new one, so Stress kept
  the old tankman visible when it swapped him for the bloody version. The swapped-out character is
  now hidden and hands its visibility to the replacement.
- Le Sserafim stage: band members that had no pose yet when the band was placed failed the pose
  measurement and stayed at their constructor position, hundreds of pixels off the diner floor.
  Everyone now gets an idle pose before placing, and the band is re-placed whenever a show event
  runs so members that appear later are measured too.

### Performance

- Gameplay note walks in `PlayState.update()` and `keysCheck()` no longer allocate closures, and
  the player-sustain scan is skipped entirely when the chart has none and no script is loaded.
- Limo stage particle cleanup and its dancer walk use indexed loops instead of `forEach`.
- The FPS counter keeps a one-second frame window with a read cursor and periodic compaction
  instead of shifting the array on every frame.
- Freeplay hoists its per-row lerp and clip values out of the row loop.
