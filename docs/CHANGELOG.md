# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Freeplay search bar, ported from Silence Engine: a centred panel with a `>` prompt and a
  "Search songs..." hint. Click the bar or press `/` to focus, type to filter, Backspace deletes
  and Escape clears the query without also leaving freeplay. It matches the song name and its
  erect name; sort modes, favourites and the music player are untouched.
- `Censor` chart event: while it is on, characters that ship `singX-censor` poses sing those
  instead of the plain ones (toggle with `Censor`, `on`/`off`, or from a script with
  `setProperty('boyfriend.censorAnims', true)`). Packs without censored poses are unaffected.
  Our shipped characters currently ship none, so it only shows up when a mod provides them.

### Changed

- Freeplay caches each song's key, category rank and order index, and the selected row's rating,
  instead of rebuilding them every frame and in every sort comparison.
- `MusicBeatState` writes the fullscreen flag to save data only when it actually changes.
- The main menu re-centres its entries only when the window width changes.
- Story mode rewrites the week score only when the displayed number changes.
- `Main` runs an incremental GC cadence: memory is sampled every few seconds, a minor pass runs
  on steady growth and a major pass on large growth, with a minimum free space set at boot.

### Fixed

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
