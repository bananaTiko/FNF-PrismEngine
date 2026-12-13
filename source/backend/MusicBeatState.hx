package backend;

import flixel.FlxSprite;
import flixel.FlxState;
import flixel.FlxSubState;
import openfl.media.Sound;
import backend.PsychCamera;

class MusicBeatState extends FlxState
{
	private var curSection:Int = 0;
	private var stepsToDo:Int = 0;

	private var curStep:Int = 0;
	private var curBeat:Int = 0;
	private var curMeasure:Int = 0;

	private var lastWidth:Int = 0;
	private var lastHeight:Int = 0;
	private var gameResizedCallback:Int->Int->Void;

	private var curDecStep:Float = 0;
	private var curDecBeat:Float = 0;
	public var controls(get, never):Controls;
	private function get_controls()
	{
		return Controls.instance;
	}

	var _psychCameraInitialized:Bool = false;

	public var variables:Map<String, Dynamic> = new Map<String, Dynamic>();
	public static function getVariables()
		return getState().variables;

	/**
	 * Makes sure the menu track is loaded, without restarting one that is already playing.
	 * Returns whether `FlxG.sound.music` is available: a missing or unreadable
	 * `freakyMenu` leaves it null, and the menus used to dereference that and crash.
	 */
	public static function ensureMenuMusic(volume:Float = 0):Bool
	{
		var previousKey:String = menuThemeKey;
		var wantedKey:String = wantedMenuThemeKey();

		//The picked favourite changed (a star was added or removed, or the option moved):
		//swap the track. Without this, the old track kept playing because it was never null.
		if (FlxG.sound.music != null && wantedKey != previousKey)
		{
			//Most menus call this with volume 0 because they fade the music themselves,
			//so keep the level the old track already had.
			var oldVolume:Float = FlxG.sound.music.volume;
			FlxG.sound.music.stop();
			startMenuMusic(Math.max(volume, oldVolume));
			return FlxG.sound.music != null;
		}

		if (FlxG.sound.music == null)
			startMenuMusic(volume);

		return FlxG.sound.music != null;
	}

	/**
	 * Starts the menu track, and never lets it stop the boot. A favourite used as the
	 * theme is a whole song, not the short `freakyMenu` loop: its file can be gone, this
	 * build may not decode it, or the audio device may refuse it. Such a track used to
	 * take the title screen down with it; now the menus keep playing `freakyMenu`.
	 */
	static function startMenuMusic(volume:Float):Void
	{
		try
		{
			FlxG.sound.playMusic(menuMusicTrack(), volume);
		}
		catch (e:Dynamic)
		{
			trace('[WARN] Menu theme failed to start, using freakyMenu: ' + e);
			try FlxG.sound.playMusic(Paths.music('freakyMenu'), volume)
			catch (e:Dynamic) trace('[WARN] freakyMenu failed to start: ' + e);
		}
	}

	/**
	 * The menu track to play. Normally the stock `freakyMenu`, but with the
	 * `favsAsMenuTheme` preference on it is a random freeplay favourite instead,
	 * which is what the FPO list calls "favourite songs as the menu theme".
	 * A favourite whose song files are gone is skipped, so a deleted mod cannot
	 * leave the menus silent.
	 */
	public static function menuMusicTrack():Sound
	{
		if (ClientPrefs.data == null) return Paths.music('freakyMenu');

		var song:Sound = favouriteTrack(wantedMenuThemeKey());
		return song != null ? song : Paths.music('freakyMenu');
	}

	/** Favourite key (`folder:song`) the menus picked, '' for the stock track. */
	static var menuThemeKey:String = '';
	static var menuThemeChosen:Bool = false;

	/** The favourite that should play now, or '' for `freakyMenu`. Picked once per list change. */
	public static function wantedMenuThemeKey():String
	{
		if (ClientPrefs.data == null || !ClientPrefs.data.favsAsMenuTheme)
		{
			menuThemeChosen = false;
			menuThemeKey = '';
			return '';
		}

		if (!menuThemeChosen)
		{
			menuThemeKey = pickMenuFavourite();
			menuThemeChosen = true;
		}
		return menuThemeKey;
	}

	/**
	 * Drops the picked favourite so the next menu state chooses again. Freeplay calls this when
	 * a star changes, and the option row calls it when the preference flips.
	 */
	public static function invalidateMenuTheme():Void
	{
		menuThemeChosen = false;
		menuThemeKey = '';
	}

	static function pickMenuFavourite():String
	{
		var favourites:Array<String> = ClientPrefs.data.favorites;
		if (favourites == null || favourites.length < 1) return '';

		//Favourite keys are `folder:song`. Pick without repeats by removing the entry
		//that was just tried.
		var picks:Array<String> = favourites.copy();
		while (picks.length > 0)
		{
			var key:String = picks.splice(FlxG.random.int(0, picks.length - 1), 1)[0];
			if (favouriteTrack(key) != null) return key;
		}
		return '';
	}

	/** The instrumental for a favourite key, or null when its files are gone. */
	static function favouriteTrack(key:String):Sound
	{
		if (key == null) return null;

		var separator:Int = key.indexOf(':');
		var folder:String = separator > -1 ? key.substr(0, separator) : '';
		var songName:String = separator > -1 ? key.substr(separator + 1) : key;

		#if MODS_ALLOWED
		var previousFolder:String = Mods.currentModDirectory;
		if (folder.length > 0) Mods.currentModDirectory = folder;
		#end

		var found:Bool = Paths.instPath(songName) != null;
		var song:Sound = found ? Paths.inst(songName) : null;

		#if MODS_ALLOWED
		Mods.currentModDirectory = previousFolder;
		#end

		return song;
	}

	/**
	 * Fills the window with a background sprite the way V-Slice does: scaled uniformly
	 * up or down until it covers the screen, then centered. Stretching the art to the
	 * window size squashes it on wide screens, and centering it unscaled leaves bars.
	 */
	public static function coverScreen(spr:FlxSprite, ?scaleMultiplier:Float = 1):Void
	{
		if (spr == null) return;

		var artWidth:Float = spr.frameWidth;
		var artHeight:Float = spr.frameHeight;
		if (artWidth <= 0 || artHeight <= 0) return;

		var cover:Float = Math.max(FlxG.width / artWidth, FlxG.height / artHeight) * scaleMultiplier;
		spr.scale.set(cover, cover);
		spr.updateHitbox();
		spr.x = (FlxG.width - spr.width) * 0.5;
		spr.y = (FlxG.height - spr.height) * 0.5;
	}

	override function create() {
		// a state change is also the moment to look the audio device up again:
		// unplugging headphones kills OpenAL's device without telling anyone. Only a
		// changed device is rebuilt, so the menu track normally keeps playing. A rebuild
		// tears it down, so it is started again at a level the state's own fade expects.
		var rebuilt:Bool = AudioRecovery.checkDevice();
		ensureMenuMusic(rebuilt ? 0.7 : 0);

		// idempotent, and the first state after the save is loaded is where the
		// widescreen option actually takes effect
		#if desktop
		Widescreen.refresh();
		#end

		var skip:Bool = FlxTransitionableState.skipNextTransOut;
		#if MODS_ALLOWED Mods.updatedOnState = false; #end

		if(!_psychCameraInitialized) initPsychCamera();

		super.create();

		lastWidth = FlxG.width;
		lastHeight = FlxG.height;
		gameResizedCallback = onGameResized; // keep the closure so destroy() can remove it
		FlxG.signals.gameResized.add(gameResizedCallback);

		if(!skip) Transitions.playIn();
		FlxTransitionableState.skipNextTransOut = false;
		timePassedOnState = 0;
	}

	public function initPsychCamera():PsychCamera
	{
		var camera = new PsychCamera();
		FlxG.cameras.reset(camera);
		FlxG.cameras.setDefaultDrawTarget(camera, true);
		_psychCameraInitialized = true;
		//trace('initialized psych camera ' + Sys.cpuTime());
		return camera;
	}

	public static var timePassedOnState:Float = 0;
	override function update(elapsed:Float)
	{
		//everyStep();
		var oldStep:Int = curStep;
		timePassedOnState += elapsed;

		//Script hot reloading: one watch table for every state, so menus reload too.
		#if sys
		if (debug.HotReload.enabled != ClientPrefs.data.scriptHotReload)
			debug.HotReload.setEnabled(ClientPrefs.data.scriptHotReload);
		debug.HotReload.poll(elapsed);
		#end

		updateCurStep();
		updateBeat();

		if (oldStep != curStep)
		{
			if(curStep > 0)
				stepHit();

			if(PlayState.SONG != null)
			{
				if (oldStep < curStep)
					updateSection();
				else
					rollbackSection();
			}
		}

		updateMeasure();

		// Writing to save data dirties it every frame; the flag only ever changes when the
		// player toggles it, so compare first and let the write happen then.
		if(FlxG.save.data != null && FlxG.save.data.fullscreen != FlxG.fullscreen)
			FlxG.save.data.fullscreen = FlxG.fullscreen;
		
		//Same walk and filter as stagesFunc, without building a closure every frame.
		for (i in 0...stages.length)
		{
			var stage:BaseStage = stages[i];
			if(stage != null && stage.exists && stage.active)
				stage.update(elapsed);
		}

		super.update(elapsed);
	}

	// Measures follow the song's time signature, unlike sections: a section can be 8 or 12
	// beats long, while a 4/4 measure is always 4. Can be overridden to run state logic.
	public function measureHit():Void {}

	private function updateMeasure():Void
	{
		if(curStep < 0) return;

		var perMeasure:Int = TimeSignature.stepsPerMeasure(TimeSignature.numeratorOf(PlayState.SONG), TimeSignature.denominatorOf(PlayState.SONG));
		if(perMeasure < 1) perMeasure = 16;

		var newMeasure:Int = Std.int(curStep / perMeasure);
		if(newMeasure == curMeasure) return;

		curMeasure = newMeasure;
		measureHit();
	}

	// Lua and HScript only exist while a PlayState is loaded, so every other state asks
	// it to dispatch for them instead of keeping its own list of scripts.
	public function dispatchScripts(func:String, ?args:Array<Dynamic>):Dynamic
	{
		if(PlayState.instance == null) return null;
		return PlayState.instance.callOnScripts(func, args);
	}

	override public function onFocus():Void
	{
		super.onFocus();
		dispatchScripts('onFocus');
	}

	override public function onFocusLost():Void
	{
		super.onFocusLost();
		dispatchScripts('onFocusLost');
	}

	private function onGameResized(width:Int, height:Int):Void
	{
		var oldWidth:Int = lastWidth;
		var oldHeight:Int = lastHeight;
		lastWidth = width;
		lastHeight = height;

		dispatchScripts('onResize', [width, height, oldWidth, oldHeight]);
	}

	// Both the fade and scripted transitions are engine plumbing, not a menu a script opened
	static function isTransitionSubstate(SubState:FlxSubState):Bool
	{
		if(Std.isOfType(SubState, CustomFadeTransition)) return true;

		#if HSCRIPT_ALLOWED
		return Std.isOfType(SubState, backend.ScriptTransition);
		#else
		return false;
		#end
	}

	override public function openSubState(SubState:FlxSubState)
	{
		if(SubState != null && !isTransitionSubstate(SubState))
			dispatchScripts('onOpenSubState', [Type.getClassName(Type.getClass(SubState))]);

		super.openSubState(SubState);
	}

	override function destroy():Void
	{
		FlxG.signals.gameResized.remove(gameResizedCallback);
		gameResizedCallback = null;
		super.destroy();
	}

	private function updateSection():Void
	{
		if(stepsToDo < 1) stepsToDo = Math.round(getBeatsOnSection() * 4);
		while(curStep >= stepsToDo)
		{
			curSection++;
			var beats:Float = getBeatsOnSection();
			stepsToDo += Math.round(beats * 4);
			sectionHit();
		}
	}

	private function rollbackSection():Void
	{
		if(curStep < 0) return;

		var lastSection:Int = curSection;
		curSection = 0;
		stepsToDo = 0;
		for (i in 0...PlayState.SONG.notes.length)
		{
			if (PlayState.SONG.notes[i] != null)
			{
				stepsToDo += Math.round(getBeatsOnSection() * 4);
				if(stepsToDo > curStep) break;
				
				curSection++;
			}
		}

		if(curSection > lastSection) sectionHit();
	}

	private function updateBeat():Void
	{
		curBeat = Math.floor(curStep / 4);
		curDecBeat = curDecStep/4;
	}

	private function updateCurStep():Void
	{
		var lastChange = Conductor.getBPMFromSeconds(Conductor.songPosition);

		var shit = ((Conductor.songPosition - ClientPrefs.data.noteOffset) - lastChange.songTime) / lastChange.stepCrochet;
		curDecStep = lastChange.stepTime + shit;
		curStep = lastChange.stepTime + Math.floor(shit);
	}

	public static function switchState(nextState:FlxState = null) {
		if(nextState == null) nextState = FlxG.state;
		if(nextState == FlxG.state)
		{
			resetState();
			return;
		}

		notifyStateSwitch(nextState);
		if(FlxTransitionableState.skipNextTransIn) FlxG.switchState(nextState);
		else startTransition(nextState);
		FlxTransitionableState.skipNextTransIn = false;
	}

	public static function resetState() {
		notifyStateSwitch(FlxG.state);
		if(FlxTransitionableState.skipNextTransIn) FlxG.resetState();
		else startTransition();
		FlxTransitionableState.skipNextTransIn = false;
	}

	static function notifyStateSwitch(nextState:FlxState):Void
	{
		var state:MusicBeatState = getState();
		if(state == null || nextState == null) return;

		state.dispatchScripts('onStateSwitch', [Type.getClassName(Type.getClass(nextState))]);
	}

	// Custom made Trans in
	public static function startTransition(nextState:FlxState = null)
	{
		if(nextState == null)
			nextState = FlxG.state;

		// The transition decides when it is over; then the switch goes through
		final target:FlxState = nextState;
		Transitions.playOut(function() {
			if(target == FlxG.state)
				FlxG.resetState();
			else
				FlxG.switchState(target);
		});
	}

	public static function getState():MusicBeatState {
		return cast (FlxG.state, MusicBeatState);
	}

	public function stepHit():Void
	{
		stagesFunc(function(stage:BaseStage) {
			stage.curStep = curStep;
			stage.curDecStep = curDecStep;
			stage.stepHit();
		});

		if (curStep % 4 == 0)
			beatHit();
	}

	public var stages:Array<BaseStage> = [];
	public function beatHit():Void
	{
		//trace('Beat: ' + curBeat);
		stagesFunc(function(stage:BaseStage) {
			stage.curBeat = curBeat;
			stage.curDecBeat = curDecBeat;
			stage.beatHit();
		});
	}

	public function sectionHit():Void
	{
		//trace('Section: ' + curSection + ', Beat: ' + curBeat + ', Step: ' + curStep);
		stagesFunc(function(stage:BaseStage) {
			stage.curSection = curSection;
			stage.sectionHit();
		});
	}

	function stagesFunc(func:BaseStage->Void)
	{
		for (stage in stages)
			if(stage != null && stage.exists && stage.active)
				func(stage);
	}

	function getBeatsOnSection():Float
	{
		var val:Null<Float> = null;
		if(PlayState.SONG != null && PlayState.SONG.notes[curSection] != null) val = PlayState.SONG.notes[curSection].sectionBeats;
		if(val == null && PlayState.SONG != null) val = TimeSignature.songBeatsPerMeasure(PlayState.SONG);
		//A section with 0 or less beats never moves `stepsToDo`, and updateSection()
		//would loop forever. A chart editor can save such a value.
		if(val == null || val < 1) return 4;
		return val;
	}
}
