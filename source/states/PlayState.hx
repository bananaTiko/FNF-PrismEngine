package states;

import backend.Highscore;
import backend.StageData;
import backend.WeekData;
import backend.Song;
import backend.Rating;
import backend.Motion;

import flixel.FlxBasic;
import flixel.FlxObject;
import flixel.FlxSubState;
import flixel.util.FlxSort;
import flixel.util.FlxStringUtil;
import flixel.util.FlxSave;
import flixel.input.keyboard.FlxKey;
import flixel.animation.FlxAnimationController;
import lime.utils.Assets;
import openfl.utils.Assets as OpenFlAssets;
import openfl.events.KeyboardEvent;
import haxe.Json;

import objects.Subtitles;
import cutscenes.DialogueBoxPsych;

import states.StoryMenuState;
import states.FreeplayState;
import states.editors.ChartingState;
import states.editors.CharacterEditorState;

import substates.PauseSubState;
import substates.GameOverSubstate;
import backend.PlayStats;
import backend.StreamedSound;
import backend.Widescreen;

#if !flash
import openfl.filters.ShaderFilter;
#end

import shaders.ErrorHandledShader;

import objects.VideoSprite;
import objects.Note.EventNote;
import objects.*;
import states.stages.*;
import states.stages.objects.*;
import states.stages.erect.*;
import states.stages.scripts.PicoCapableStage;
import states.stages.scripts.VSliceEvents;

#if LUA_ALLOWED
import psychlua.*;
#else
import psychlua.LuaUtils;
import psychlua.HScript;
#end

#if HSCRIPT_ALLOWED
import psychlua.HScript.HScriptInfos;
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
#end

/**
 * This is where all the Gameplay stuff happens and is managed
 *
 * here's some useful tips if you are making a mod in source:
 *
 * If you want to add your stage to the game, copy states/stages/Template.hx,
 * and put your stage code there, then, on PlayState, search for
 * "switch (curStage)", and add your stage to that list.
 *
 * If you want to code Events, you can either code it on a Stage file or on PlayState, if you're doing the latter, search for:
 *
 * "function eventPushed" - Only called *one time* when the game loads, use it for precaching events that use the same assets, no matter the values
 * "function eventPushedUnique" - Called one time per event, use it for precaching events that uses different assets based on its values
 * "function eventEarlyTrigger" - Used for making your event start a few MILLISECONDS earlier
 * "function triggerEvent" - Called when the song hits your event's timestamp, this is probably what you were looking for
**/
typedef ScriptLogEntry =
{
	var text:String;
	var color:FlxColor;
}

class PlayState extends MusicBeatState
{
	public static var STRUM_X = 42;
	public static var STRUM_X_MIDDLESCROLL = -278;

	public static var ratingStuff:Array<Dynamic> = [
		['You Suck!', 0.2], //From 0% to 19%
		['Shit', 0.4], //From 20% to 39%
		['Bad', 0.5], //From 40% to 49%
		['Bruh', 0.6], //From 50% to 59%
		['Meh', 0.69], //From 60% to 68%
		['Nice', 0.7], //69%
		['Good', 0.8], //From 70% to 79%
		['Great', 0.9], //From 80% to 89%
		['Sick!', 1], //From 90% to 99%
		['Perfect!!', 1] //The value on this one isn't used actually, since Perfect is always "1"
	];

	//event variables
	private var isCameraOnForcedPos:Bool = false;

	public var boyfriendMap:Map<String, Character> = new Map<String, Character>();
	public var dadMap:Map<String, Character> = new Map<String, Character>();
	public var gfMap:Map<String, Character> = new Map<String, Character>();

	#if HSCRIPT_ALLOWED
	public var hscriptArray:Array<HScript> = [];
	#end

	public var BF_X:Float = 770;
	public var BF_Y:Float = 100;
	public var DAD_X:Float = 100;
	public var DAD_Y:Float = 100;
	public var GF_X:Float = 400;
	public var GF_Y:Float = 130;

	public var songSpeedTween:FlxTween;
	public var songSpeed(default, set):Float = 1;
	public var songSpeedType:String = "multiplicative";
	public var noteKillOffset:Float = 350;

	public var playbackRate(default, set):Float = 1;

	public var boyfriendGroup:FlxSpriteGroup;
	public var dadGroup:FlxSpriteGroup;
	public var gfGroup:FlxSpriteGroup;
	public static var curStage:String = '';
	public static var stageUI(default, set):String = "normal";
	public static var uiPrefix:String = "";
	public static var uiPostfix:String = "";
	public static var isPixelStage(get, never):Bool;

	@:noCompletion
	static function set_stageUI(value:String):String
	{
		uiPrefix = uiPostfix = "";
		if (value != "normal")
		{
			uiPrefix = value.split("-pixel")[0].trim();
			if (value == "pixel" || value.endsWith("-pixel")) uiPostfix = "-pixel";
		}
		return stageUI = value;
	}

	@:noCompletion
	static function get_isPixelStage():Bool
		return stageUI == "pixel" || stageUI.endsWith("-pixel");

	public static var SONG:SwagSong = null;
	public static var isStoryMode:Bool = false;
	public static var storyWeek:Int = 0;
	public static var storyPlaylist:Array<String> = [];
	public static var storyDifficulty:Int = 1;

	public var spawnTime:Float = 2000;

	public var inst:FlxSound;
	public var vocals:FlxSound;
	public var opponentVocals:FlxSound;

	public var dad:Character = null;
	public var gf:Character = null;
	public var boyfriend:Character = null;

	public var notes:FlxTypedGroup<Note>;
	public var unspawnNotes:Array<Note> = [];
	public var eventNotes:Array<EventNote> = [];

	public var camFollow:FlxObject;
	private static var prevCamFollow:FlxObject;

	public var strumLineNotes:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var opponentStrums:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var playerStrums:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var grpNoteSplashes:FlxTypedGroup<NoteSplash> = new FlxTypedGroup<NoteSplash>();

	public var camZooming:Bool = false;
	public var defaultStageZoom:Float = 1; // the zoom the stage was set up with, used by the "Zoom Camera" event

	// ---- Custom camera system (the functions live further down, after moveCamera) ----
	/** Movement the focused character's sing animations add to the camera. `pos` is written by the system. */
	public var camMove = {
		isEnabled: true,
		// Off by default: a leaning camera changes the stage framing on every note.
		isAngleEnabled: false,
		pos: {x: 0.0, y: 0.0},
		amount: 25.0,
		angle: 0.25,
		mult: 1.0
	};

	/** `auto` follows the chart sections. Any other value holds the camera where an event put it. */
	public var camFollowStyle:String = 'auto';

	/**
	 * Pixel stages only. The camera glides to the follow point and stays on a grid, so the
	 * pixel art does not shimmer between pixels. From the pixel-stage camera script.
	 */
	public var pixelCamera = {
		enabled: true,
		lerp: 0.07,
		offsetX: 600.0,
		offsetY: 380.0,
		grid: 12.0
	};

	public var cameraVars = {
		lerp: {follow: 0.04, zoom: 0.05},
		speed: 1.0,
		// The bop may not zoom in past base zoom * this. 1.15 keeps the shot on screen.
		maxZoomIn: 1.15,
		// The sing movement may not shift more than this part of the visible view.
		maxMove: 0.04
	};

	public var camZoomingVars = {
		zoomMult: 1.0,
		zoomDecay: 1.0,
		zoomInterval: 4.0,
		zoomStrength: 1.0,
		zoomEvery: 'BEAT',
		zoomOffset: 0.0,
		zoomDisabled: false,
		gameZoom: {'default': 1.0, bop: 0.015, mult: 1.0},
		hudZoom: {'default': 1.0, bop: 0.03, mult: 1.0},
		booping: true,
		zooming: true,
		maxZoom: 2.0
	};

	/** Camera points the system recalculates every frame, one per character. */
	public var charCamPos = {dadCam: [0.0, 0.0], gfCam: [0.0, 0.0], boyfriendCam: [0.0, 0.0]};

	public var boyfriendCameraExtraOff:Array<Float> = [0, 0];
	public var opponentCameraExtraOff:Array<Float> = [0, 0];
	public var girlfriendCameraExtraOff:Array<Float> = [0, 0];

	public var defaultAngleCam:Float = 0;
	public var camAngleOffset:Float = 0;
	public var camAngleLerp:Bool = true;

	/** Character the camera follows, or '' when an event holds it on a fixed point. */
	var cameraFocus:String = 'dad';
	var camPosTween:FlxTween;
	var camZoomTween:FlxTween;
	var camZoomTweenObj:Dynamic = null;
	var camZoomTweenField:String = '';

	// `default` is a keyword, so the field is read and written by name. Scripts still use
	// camZoomingVars.gameZoom.default, exactly as the camera wiki spells it.
	@:noCompletion inline function gameZoomDefault():Float
		return cast Reflect.field(camZoomingVars.gameZoom, 'default');
	@:noCompletion inline function hudZoomDefault():Float
		return cast Reflect.field(camZoomingVars.hudZoom, 'default');

	// Older names for the same zoom settings, so stages and the V-Slice events keep working.
	public var camZoomingMult(get, set):Float;
	public var camZoomingDecay(get, set):Float;
	public var camZoomingFrequency(get, set):Float;

	@:noCompletion inline function get_camZoomingMult():Float return camZoomingVars.zoomMult;
	@:noCompletion inline function set_camZoomingMult(value:Float):Float return camZoomingVars.zoomMult = value;
	@:noCompletion inline function get_camZoomingDecay():Float return camZoomingVars.zoomDecay;
	@:noCompletion inline function set_camZoomingDecay(value:Float):Float return camZoomingVars.zoomDecay = value;
	@:noCompletion inline function get_camZoomingFrequency():Float return camZoomingVars.zoomInterval;
	@:noCompletion inline function set_camZoomingFrequency(value:Float):Float return camZoomingVars.zoomInterval = value;
	private var curSong:String = "";

	public var gfSpeed:Int = 1;
	public var health(default, set):Float = 1;
	public var combo:Int = 0;

	public var healthBar:Bar;
	public var timeBar:Bar;
	var songPercent:Float = 0;

	public var ratingsData:Array<Rating> = Rating.loadDefault();

	private var generatedMusic:Bool = false;
	public var endingSong:Bool = false;
	public var startingSong:Bool = false;
	private var updateTime:Bool = true;
	public static var changedDifficulty:Bool = false;
	public static var chartingMode:Bool = false;

	//Gameplay settings
	public var healthGain:Float = 1;
	public var healthLoss:Float = 1;

	public var guitarHeroSustains:Bool = false;
	// Cached once the chart is generated: true when it contains at least one player hold note.
	// keysCheck() may only skip its sustain walk when this is false and no script is loaded.
	var hasPlayerSustains:Bool = false;
	// Set by the `Censor` event; carried over to characters swapped in mid-song.
	var censorAnims:Bool = false;
	public var instakillOnMiss:Bool = false;
	public var cpuControlled:Bool = false;
	public var practiceMode:Bool = false;
	public var pressMissDamage:Float = 0.05;

	public var botplaySine:Float = 0;
	public var botplayTxt:FlxText;

	public var iconP1:HealthIcon;
	public var iconP2:HealthIcon;

	/**
	 * The scoring rule for this song, built in `create()` from `ClientPrefs.data.scoreSystem`.
	 * Psych and Project SEKAI keep the maths in `popUpScore()`; the other three replace the
	 * score and the accuracy with their own totals.
	 */
	public static var scoreSystem(default, null):backend.scoring.ScoreSystem = null;
	public var camHUD:FlxCamera;
	public var camGame:FlxCamera;
	public var camOther:FlxCamera;
	public var cameraSpeed:Float = 1;

	public var songScore:Int = 0;
	public var songHits:Int = 0;
	public var songMisses:Int = 0;
	public var maxCombo:Int = 0;
	public var scoreTxt:FlxText;
	public var npsTxt:FlxText;

	/** Signed offset of the last hit note, in ms (negative = early). Used by the hit timing readout. */
	public var lastHitDiff:Float = 0;
	public var currentNPS:Float = 0;
	private var npsHitTimes:Array<Float> = [];

	// F3 debug overlay, in the spirit of Codename Engine's advanced F3 info panel
	var debugOverlay:FlxText;
	var debugOverlayOn:Bool = false;
	var fpsCounter:Int = 0;
	var fpsTimer:Float = 0;
	var currentFPS:Int = 0;
	var timeTxt:FlxText;
	var scoreTxtTween:FlxTween;

	public static var campaignScore:Int = 0;
	public static var campaignMisses:Int = 0;
	public static var seenCutscene:Bool = false;
	// True between a retry request and the recreated song state. Stages can use this
	// to skip intro cutscenes that should only play on the first attempt.
	public static var retrying:Bool = false;
	public static var deathCounter:Int = 0;

	/**
	 * V-Slice stages are drawn for the 1280x720 canvas, so a widescreen window would show
	 * empty space past their edges. Zooming the game camera by the extra aspect ratio keeps
	 * the stage filling the window: same framing, no bars, the stage crops top and bottom.
	 */
	public static function stageZoomFill():Float
	{
		#if desktop
		if(Widescreen.isActive() && FlxG.width > 0 && FlxG.height > 0)
		{
			var windowRatio:Float = FlxG.width / FlxG.height;
			var designRatio:Float = 1280 / 720;
			if(windowRatio > designRatio) return windowRatio / designRatio;
		}
		#end
		return 1;
	}

	public var defaultCamZoom:Float = 1.05;

	// how big to stretch the pixel art assets
	public static var daPixelZoom:Float = 6;
	private var singAnimations:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	public var inCutscene:Bool = false;
	public var skipCountdown:Bool = false;
	var songLength:Float = 0;

	public var boyfriendCameraOffset:Array<Float> = null;
	public var opponentCameraOffset:Array<Float> = null;
	public var girlfriendCameraOffset:Array<Float> = null;

	#if DISCORD_ALLOWED
	// Discord RPC variables
	var storyDifficultyText:String = "";
	var detailsText:String = "";
	var detailsPausedText:String = "";
	#end

	//Achievement shit
	var keysPressed:Array<Int> = [];
	var boyfriendIdleTime:Float = 0.0;
	var boyfriendIdled:Bool = false;

	// Lua shit
	public static var instance:PlayState;
	#if LUA_ALLOWED public var luaArray:Array<FunkinLua> = []; #end
	// History shown by the in-game script console (F1)
	public var scriptLog:Array<ScriptLogEntry> = [];

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	private var luaDebugGroup:FlxTypedGroup<psychlua.DebugLuaText>;
	#end
	public var introSoundsSuffix:String = '';

	// Less laggy controls
	private var keysArray:Array<String>;
	// keysCheck() runs every frame, so the three lane flags live here and are reused:
	// building them fresh was 3 allocations per frame for 4 booleans each.
	private var holdArray:Array<Bool> = [];
	private var pressArray:Array<Bool> = [];
	private var releaseArray:Array<Bool> = [];
	private var anyHold:Bool = false;
	private var anyPress:Bool = false;
	private var anyRelease:Bool = false;
	// The time bar text only changes once a second, so keep the last value it was built from.
	private var timeBarSeconds:Int = -1;
	private var timeBarType:String = '';
	public var songName:String;

	// Callbacks for stages
	public var startCallback:Void->Void = null;
	public var endCallback:Void->Void = null;

	private static var _lastLoadedModDirectory:String = '';
	public static var nextReloadAll:Bool = false;
	override public function create()
	{
		//trace('Playback Rate: ' + playbackRate);
		_lastLoadedModDirectory = Mods.currentModDirectory;
		Paths.clearStoredMemory();
		if(nextReloadAll)
		{
			Paths.clearUnusedMemory();
			Language.reloadPhrases();
		}
		nextReloadAll = false;

		startCallback = startCountdown;
		endCallback = endSong;

		// for lua
		instance = this;

		PauseSubState.songName = null; //Reset to default
		playbackRate = ClientPrefs.getGameplaySetting('songspeed');

		keysArray = [
			'note_left',
			'note_down',
			'note_up',
			'note_right'
		];

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();

		// Gameplay settings
		healthGain = ClientPrefs.getGameplaySetting('healthgain');
		healthLoss = ClientPrefs.getGameplaySetting('healthloss');
		instakillOnMiss = ClientPrefs.getGameplaySetting('instakill');
		practiceMode = ClientPrefs.getGameplaySetting('practice');
		cpuControlled = ClientPrefs.getGameplaySetting('botplay');
		guitarHeroSustains = ClientPrefs.data.guitarHeroSustains;

		// var gameCam:FlxCamera = FlxG.camera;
		camGame = initPsychCamera();
		// PsychCamera, not FlxCamera: it is the one that keeps the colourblind filter on the
		// camera, so the strums, notes and the rest of the HUD get filtered with the stage.
		camHUD = new backend.PsychCamera();
		camOther = new backend.PsychCamera();
		camHUD.bgColor.alpha = 0;
		camOther.bgColor.alpha = 0;

		FlxG.cameras.add(camHUD, false);
		FlxG.cameras.add(camOther, false);

		// The camera matrix and its fading shake run on the gameplay cameras only. Menus,
		// editors and cutscenes keep flixel's normal camera.
		(cast camGame:backend.PsychCamera).cameraShake.enabled = true;
		(cast camHUD:backend.PsychCamera).cameraShake.enabled = true;
		(cast camOther:backend.PsychCamera).cameraShake.enabled = true;

		persistentUpdate = true;
		persistentDraw = true;

		Conductor.mapBPMChanges(SONG);
		Conductor.bpm = SONG.bpm;

		#if DISCORD_ALLOWED
		// String that contains the mode defined here so it isn't necessary to call changePresence for each mode
		storyDifficultyText = Difficulty.getString();

		if (isStoryMode)
			detailsText = Language.getPhrase('rpc_story_mode', 'Story Mode: {1}', [WeekData.getCurrentWeek().weekName]);
		else
			detailsText = Language.getPhrase('rpc_freeplay', 'Freeplay');

		// String for when the game is paused
		detailsPausedText = Language.getPhrase('rpc_paused', 'Paused - {1}', [detailsText]);
		#end

		GameOverSubstate.resetVariables();
		songName = Paths.formatToSongPath(SONG.song);
		if(SONG.stage == null || SONG.stage.length < 1)
			SONG.stage = StageData.vanillaSongStage(Paths.formatToSongPath(Song.loadedSongName));

		curStage = SONG.stage;

		var stageData:StageFile = StageData.getStageFile(curStage);
		defaultCamZoom = stageData.defaultZoom;
		defaultStageZoom = defaultCamZoom;

		stageUI = "normal";
		if (stageData.stageUI != null && stageData.stageUI.trim().length > 0)
			stageUI = stageData.stageUI;
		else if (stageData.isPixelStage == true) //Backward compatibility
			stageUI = "pixel";

		BF_X = stageData.boyfriend[0];
		BF_Y = stageData.boyfriend[1];
		GF_X = stageData.girlfriend[0];
		GF_Y = stageData.girlfriend[1];
		DAD_X = stageData.opponent[0];
		DAD_Y = stageData.opponent[1];

		if(stageData.camera_speed != null)
			cameraSpeed = stageData.camera_speed;

		boyfriendCameraOffset = stageData.camera_boyfriend;
		if(boyfriendCameraOffset == null) //Fucks sake should have done it since the start :rolling_eyes:
			boyfriendCameraOffset = [0, 0];

		opponentCameraOffset = stageData.camera_opponent;
		if(opponentCameraOffset == null)
			opponentCameraOffset = [0, 0];

		girlfriendCameraOffset = stageData.camera_girlfriend;
		if(girlfriendCameraOffset == null)
			girlfriendCameraOffset = [0, 0];

		boyfriendGroup = new FlxSpriteGroup(BF_X, BF_Y);
		dadGroup = new FlxSpriteGroup(DAD_X, DAD_Y);
		gfGroup = new FlxSpriteGroup(GF_X, GF_Y);

		switch (curStage)
		{
			case 'stage': new StageWeek1(); 			//Week 1
			case 'spooky': new Spooky();				//Week 2
			case 'philly': new Philly();				//Week 3
			case 'limo': new Limo();					//Week 4
			case 'mall': new Mall();					//Week 5 - Cocoa, Eggnog
			case 'mallEvil': new MallEvil();			//Week 5 - Winter Horrorland
			case 'school': new School();				//Week 6 - Senpai, Roses
			case 'schoolEvil': new SchoolEvil();		//Week 6 - Thorns
			case 'tank': new Tank();					//Week 7 - Ugh, Guns, Stress
			case 'phillyStreets': new PhillyStreets(); 	//Weekend 1 - Darnell, Lit Up, 2Hot
			case 'phillyBlazin': new PhillyBlazin();	//Weekend 1 - Blazin
			case 'sserafim': new SSerafim();			//Spaghetti

			//Erect / V-Slice special stages
			case 'mainStageErect': erect(new MainStageErect());			//Week 1 Special
			case 'spookyMansionErect': erect(new SpookyMansionErect());	//Week 2 Special
			case 'phillyTrainErect': erect(new PhillyTrainErect());		//Week 3 Special
			case 'limoRideErect': erect(new LimoRideErect());			//Week 4 Special
			case 'mallXmasErect': erect(new MallXmasErect());			//Week 5 Special
			case 'schoolErect': erect(new SchoolErect());					//Week 6 Special - Erect Mode
			case 'schoolPico': erect(new SchoolErect());					//Week 6 Special - Pico
			case 'schoolEvilErect': erect(new SchoolEvilErect());		//Week 6 Special - Thorns
			case 'tankmanBattlefieldErect': erect(new TankErect());		//Week 7 Special
			case 'phillyStreetsErect': erect(new PhillyStreetsErect());	//Weekend 1 Special
		}

		// V-Slice style events (scroll speed, camera bopping, target camera, zoom camera)
		// work on every stage, like they do in P-Slice
		new VSliceEvents();
		if(isPixelStage) introSoundsSuffix = '-pixel';

		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		luaDebugGroup = new FlxTypedGroup<psychlua.DebugLuaText>();
		luaDebugGroup.cameras = [camOther];
		add(luaDebugGroup);
		#end

		if (!stageData.hide_girlfriend)
		{
			if(SONG.gfVersion == null || SONG.gfVersion.length < 1) SONG.gfVersion = 'gf'; //Fix for the Chart Editor
			gf = new Character(0, 0, SONG.gfVersion);
			startCharacterPos(gf);
			gfGroup.scrollFactor.set(0.95, 0.95);
			gfGroup.add(gf);
		}

		dad = new Character(0, 0, SONG.player2);
		startCharacterPos(dad, true);
		dadGroup.add(dad);

		boyfriend = new Character(0, 0, SONG.player1, true);
		startCharacterPos(boyfriend);
		boyfriendGroup.add(boyfriend);
		
		if(stageData.objects != null && stageData.objects.length > 0)
		{
			var list:Map<String, FlxSprite> = StageData.addObjectsToState(stageData.objects, !stageData.hide_girlfriend ? gfGroup : null, dadGroup, boyfriendGroup, this);
			for (key => spr in list)
				if(!StageData.reservedNames.contains(key))
					variables.set(key, spr);
		}
		else
		{
			add(gfGroup);
			add(dadGroup);
			add(boyfriendGroup);
		}
		
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// "SCRIPTS FOLDER" SCRIPTS
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'scripts/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx') || file.toLowerCase().endsWith('.prism'))
					initHScript(folder + file);
				#end
			}

		sortScriptsByPriority();
		#end
			
		var camPos:FlxPoint = FlxPoint.get(girlfriendCameraOffset[0], girlfriendCameraOffset[1]);
		if(gf != null)
		{
			var gfCam:Array<Float> = gf.getCameraPosition();
			camPos.x += gf.getGraphicMidpoint().x + gfCam[0];
			camPos.y += gf.getGraphicMidpoint().y + gfCam[1];
		}

		if(dad.curCharacter.startsWith('gf')) {
			dad.setPosition(GF_X, GF_Y);
			if(gf != null)
				gf.visible = false;
		}
		
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// STAGE SCRIPTS
		#if LUA_ALLOWED startLuasNamed('stages/' + curStage + '.lua'); #end
		#if HSCRIPT_ALLOWED startHScriptsNamed('stages/' + curStage + '.hx'); #end

		// CHARACTER SCRIPTS
		if(gf != null) startCharacterScripts(gf.curCharacter, gf);
		startCharacterScripts(dad.curCharacter, dad);
		startCharacterScripts(boyfriend.curCharacter, boyfriend);
		#end

		uiGroup = new FlxSpriteGroup();
		comboGroup = new FlxSpriteGroup();
		noteGroup = new FlxTypedGroup<FlxBasic>();
		add(comboGroup);
		add(uiGroup);
		add(noteGroup);

		Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
		var showTime:Bool = (ClientPrefs.data.timeBarType != 'Disabled');
		timeTxt = new FlxText(STRUM_X + (FlxG.width / 2) - 248, 19, 400, "", 32);
		timeTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		timeTxt.scrollFactor.set();
		timeTxt.alpha = 0;
		timeTxt.borderSize = 2;
		timeTxt.visible = updateTime = showTime;
		if(ClientPrefs.data.downScroll) timeTxt.y = FlxG.height - 44;
		if(ClientPrefs.data.timeBarType == 'Song Name') timeTxt.text = SONG.song;

		timeBar = new Bar(0, timeTxt.y + (timeTxt.height / 4), 'timeBar', function() return songPercent, 0, 1);
		timeBar.scrollFactor.set();
		timeBar.screenCenter(X);
		timeBar.alpha = 0;
		timeBar.visible = showTime;
		uiGroup.add(timeBar);
		uiGroup.add(timeTxt);

		// Faint lane panels behind each strumline, from OSEngine's Lane Underlay option.
		if (ClientPrefs.data.laneUnderlay && strumLineNotes.members.length >= 8)
		{
			var laneWidth:Int = Math.ceil(Note.swagWidth * 4);
			for (i in 0...2)
			{
				var firstStrum:StrumNote = cast strumLineNotes.members[i * 4];
				if (firstStrum == null) continue;

				var lane:FlxSprite = new FlxSprite(firstStrum.x, 0).makeGraphic(laneWidth, Std.int(FlxG.height), FlxColor.WHITE);
				lane.alpha = 0.08;
				lane.scrollFactor.set();
				noteGroup.add(lane);
			}
		}

		noteGroup.add(strumLineNotes);

		if(ClientPrefs.data.timeBarType == 'Song Name')
		{
			timeTxt.size = 24;
			timeTxt.y += 3;
		}

		generateSong();

		noteGroup.add(grpNoteSplashes);

		camFollow = new FlxObject();
		camFollow.setPosition(camPos.x, camPos.y);
		camPos.put();

		if (prevCamFollow != null)
		{
			camFollow = prevCamFollow;
			prevCamFollow = null;
		}
		add(camFollow);

		FlxG.camera.follow(camFollow, LOCKON, 0);
		FlxG.camera.zoom = defaultCamZoom * stageZoomFill();
		FlxG.camera.snapToTarget();

		// A scroll shake on the game camera moves its follow point, because the follow maths
		// rewrites the scroll every frame.
		(cast camGame:backend.PsychCamera).cameraShake.followObject = camFollow;

		// Pixel art shimmers when the camera sits between pixels, so pixel stages glide
		// on a grid instead of following with the normal camera lerp.
		if (isPixelStage && pixelCamera.enabled && Std.isOfType(camGame, backend.PsychCamera))
		{
			var pixelCam:backend.PsychCamera = cast camGame;
			pixelCam.pixelFollow = true;
			pixelCam.pixelLerp = pixelCamera.lerp;
			pixelCam.pixelOffset.set(pixelCamera.offsetX, pixelCamera.offsetY);
			pixelCam.pixelGrid = Math.max(pixelCamera.grid, 1);
			pixelCam.pixelPerfectRender = true;
		}

		FlxG.worldBounds.set(0, 0, FlxG.width, FlxG.height);
		moveCameraSection();

		healthBar = new Bar(0, FlxG.height * (!ClientPrefs.data.downScroll ? 0.89 : 0.11), 'healthBar', function() return health, 0, 2);
		healthBar.screenCenter(X);
		healthBar.leftToRight = false;
		healthBar.scrollFactor.set();
		healthBar.visible = !ClientPrefs.data.hideHud;
		healthBar.alpha = ClientPrefs.data.healthBarAlpha;
		reloadHealthBarColors();
		uiGroup.add(healthBar);

		iconP1 = new HealthIcon(boyfriend.healthIcon, true);
		iconP1.y = healthBar.y - 75;
		iconP1.visible = !ClientPrefs.data.hideHud;
		iconP1.alpha = ClientPrefs.data.healthBarAlpha;
		uiGroup.add(iconP1);

		iconP2 = new HealthIcon(dad.healthIcon, false);
		iconP2.y = healthBar.y - 75;
		iconP2.visible = !ClientPrefs.data.hideHud;
		iconP2.alpha = ClientPrefs.data.healthBarAlpha;
		uiGroup.add(iconP2);

		//Fever mode (Unknown-Engine): the rainbow spectrum sits on the HUD and is only
		//visible while it runs. The chart's four "Fever ..." events drive it (backend/Fever).
		var feverVisual:objects.FeverVisualizer = new objects.FeverVisualizer();
		feverVisual.cameras = [camHUD];
		add(feverVisual);
		backend.Fever.attach(feverVisual);
		backend.Fever.onStart = function() callOnScripts('onFeverStart', []);
		backend.Fever.onEnd = function() callOnScripts('onFeverEnd', []);
		backend.Fever.onChange = function()
		{
			setOnScripts('feverActive', backend.Fever.active);
			setOnScripts('feverReady', backend.Fever.ready);
		};

		//Pluggable scoring: each system keeps its own totals, and Psych keeps the maths below.
		scoreSystem = backend.scoring.ScoreSystems.create(ClientPrefs.data.scoreSystem);

		applyJudgementPreset();
		applySekaiScoring();

		scoreTxt = new FlxText(0, healthBar.y + 40, FlxG.width, "", 20);
		scoreTxt.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		scoreTxt.scrollFactor.set();
		scoreTxt.borderSize = 1.25;
		scoreTxt.visible = !ClientPrefs.data.hideHud && !ClientPrefs.data.hideScoreText;
		uiGroup.add(scoreTxt);

		// Optional HUD extras, inspired by Troll Engine's HUD customization options.
		// The NPS counter lives in the HUD text column, right under the score line.
		if (ClientPrefs.data.showNPS)
		{
			npsTxt = new FlxText(0, scoreTxt.y + 22, FlxG.width, "", 18);
			npsTxt.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			npsTxt.scrollFactor.set();
			npsTxt.borderSize = 1.25;
			npsTxt.visible = !ClientPrefs.data.hideHud;
			uiGroup.add(npsTxt);
		}

		debugOverlay = new FlxText(10, FlxG.height * 0.25, 560, '', 14);
		debugOverlay.setFormat(Paths.font('vcr.ttf'), 14, 0xFF7CFF7C, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		debugOverlay.borderSize = 1;
		debugOverlay.scrollFactor.set();
		debugOverlay.visible = false;
		uiGroup.add(debugOverlay);

		botplayTxt = new FlxText(400, healthBar.y - 90, FlxG.width - 800, Language.getPhrase("Botplay").toUpperCase(), 32);
		botplayTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		botplayTxt.scrollFactor.set();
		botplayTxt.borderSize = 1.25;
		botplayTxt.visible = cpuControlled;
		uiGroup.add(botplayTxt);
		if(ClientPrefs.data.downScroll)
			botplayTxt.y = healthBar.y + 70;

		uiGroup.cameras = [camHUD];
		noteGroup.cameras = [camHUD];
		comboGroup.cameras = [camHUD];

		startingSong = true;

		#if LUA_ALLOWED
		for (notetype in noteTypes)
			startLuasNamed('custom_notetypes/' + notetype + '.lua');
		for (event in eventsPushed)
			startLuasNamed('custom_events/' + event + '.lua');
		#end

		#if HSCRIPT_ALLOWED
		for (notetype in noteTypes)
			startHScriptsNamed('custom_notetypes/' + notetype + '.hx');
		for (event in eventsPushed)
			startHScriptsNamed('custom_events/' + event + '.hx');
		#end
		noteTypes = null;
		eventsPushed = null;

		// SONG SPECIFIC SCRIPTS
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'data/$songName/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx') || file.toLowerCase().endsWith('.prism'))
					initHScript(folder + file);
				#end
			}

		sortScriptsByPriority();
		#end

		if(eventNotes.length > 0)
		{
			for (event in eventNotes) event.strumTime -= eventEarlyTrigger(event);
			eventNotes.sort(sortByTime);
		}

		startCallback();
		RecalculateRating(false, false);

		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.addEventListener(KeyboardEvent.KEY_UP, onKeyRelease);

		//PRECACHING THINGS THAT GET USED FREQUENTLY TO AVOID LAGSPIKES
		if(ClientPrefs.data.hitsoundVolume > 0) Paths.sound('hitsound');
		if(!ClientPrefs.data.ghostTapping) for (i in 1...4) Paths.sound('missnote$i');
		Paths.image('alphabet');

		if (PauseSubState.songName != null)
			Paths.music(PauseSubState.songName);
		else if(Paths.formatToSongPath(ClientPrefs.data.pauseMusic) != 'none')
			Paths.music(Paths.formatToSongPath(ClientPrefs.data.pauseMusic));

		resetRPC();

		//Added last so the subtitles are drawn on top of the rest of the HUD
		if(ClientPrefs.data.subtitles)
		{
			var downScroll:Bool = ClientPrefs.data.downScroll;
			subtitles = new Subtitles(0, downScroll ? 4 : 90, downScroll ? 'top' : 'bottom');
			subtitles.cameras = [camHUD];
			add(subtitles);
		}

		stagesFunc(function(stage:BaseStage) stage.createPost());
		retrying = false; // the new stage has had its chance to read it
		callOnScripts('onCreatePost');
		
		var splash:NoteSplash = new NoteSplash();
		grpNoteSplashes.add(splash);
		splash.alpha = 0.000001; //cant make it invisible or it won't allow precaching

		super.create();
		Paths.clearUnusedMemory();

		cacheCountdown();
		cachePopUpScore();

		if(eventNotes.length < 1) checkEventNote();
	}

	function set_songSpeed(value:Float):Float
	{
		if(generatedMusic)
		{
			var ratio:Float = value / songSpeed; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) note.resizeByRatio(ratio);
			}
		}
		songSpeed = value;
		noteKillOffset = Math.max(Conductor.stepCrochet, 350 / songSpeed * playbackRate);
		return value;
	}

	function set_playbackRate(value:Float):Float
	{
		#if FLX_PITCH
		if(generatedMusic)
		{
			vocals.pitch = value;
			opponentVocals.pitch = value;
			FlxG.sound.music.pitch = value;

			var ratio:Float = playbackRate / value; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) note.resizeByRatio(ratio);
			}
		}
		playbackRate = value;
		FlxG.animationTimeScale = value;
		Conductor.offset = Reflect.hasField(PlayState.SONG, 'offset') ? (PlayState.SONG.offset / value) : 0;
		Conductor.safeZoneOffset = (ClientPrefs.data.safeFrames / 60) * 1000 * value;
		#if VIDEOS_ALLOWED
		if(videoCutscene != null && videoCutscene.videoSprite != null) videoCutscene.videoSprite.bitmap.rate = value;
		#end
		setOnScripts('playbackRate', playbackRate);
		#else
		playbackRate = 1.0; // ensuring -Crow
		#end
		return playbackRate;
	}

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	public function addTextToDebug(text:String, color:FlxColor) {
		var newText:psychlua.DebugLuaText = luaDebugGroup.recycle(psychlua.DebugLuaText);
		newText.text = text;
		newText.color = color;
		newText.disableTime = 6;
		newText.alpha = 1;
		newText.setPosition(10, 8 - newText.height);

		luaDebugGroup.forEachAlive(function(spr:psychlua.DebugLuaText) {
			spr.y += newText.height + 2;
		});
		luaDebugGroup.add(newText);

		scriptLog.push({text: text, color: color});
		if (scriptLog.length > 100)
			scriptLog.shift();

		Sys.println(text);
	}
	#end

	public function reloadHealthBarColors() {
		healthBar.setColors(FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]),
			FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2]));
	}

	/**
	 * The character we swapped away from stays inside its sprite group and keeps drawing,
	 * so changing tankman to tankman-bloody left both of them on top of each other. Hide
	 * the old one and pass its visibility on, so stages that show characters on cue still work.
	 */
	function swapOutCharacter(lastChar:Character, newChar:Character):Void
	{
		if(lastChar == null || newChar == null || lastChar == newChar) return;
		newChar.visible = lastChar.visible;
		lastChar.visible = false;
	}

	function setCensorAnims(on:Bool):Void
	{
		censorAnims = on;
		if(boyfriend != null) boyfriend.censorAnims = on;
		if(dad != null) dad.censorAnims = on;
		if(gf != null) gf.censorAnims = on;
	}

	public function addCharacterToList(newCharacter:String, type:Int) {		switch(type) {
			case 0:
				if(!boyfriendMap.exists(newCharacter)) {
					var newBoyfriend:Character = new Character(0, 0, newCharacter, true);
					boyfriendMap.set(newCharacter, newBoyfriend);
					boyfriendGroup.add(newBoyfriend);
					startCharacterPos(newBoyfriend);
					newBoyfriend.alpha = 0.00001;
					startCharacterScripts(newBoyfriend.curCharacter, newBoyfriend);
					newBoyfriend.censorAnims = censorAnims;
				}

			case 1:
				if(!dadMap.exists(newCharacter)) {
					var newDad:Character = new Character(0, 0, newCharacter);
					dadMap.set(newCharacter, newDad);
					dadGroup.add(newDad);
					startCharacterPos(newDad, true);
					newDad.alpha = 0.00001;
					startCharacterScripts(newDad.curCharacter, newDad);
					newDad.censorAnims = censorAnims;
				}

			case 2:
				if(gf != null && !gfMap.exists(newCharacter)) {
					var newGf:Character = new Character(0, 0, newCharacter);
					newGf.scrollFactor.set(0.95, 0.95);
					gfMap.set(newCharacter, newGf);
					gfGroup.add(newGf);
					startCharacterPos(newGf);
					newGf.alpha = 0.00001;
					startCharacterScripts(newGf.curCharacter, newGf);
					newGf.censorAnims = censorAnims;
				}
		}
	}

	function startCharacterScripts(name:String, ?character:Character)
	{
		// Lua
		#if LUA_ALLOWED
		var luaFile:Null<String> = findCharacterScriptFile('characters/$name.lua');
		if(luaFile == null) luaFile = findCharacterScriptFile('data/characters/$name.lua');

		if(luaFile != null)
		{
			var script:FunkinLua = null;
			for (loaded in luaArray)
			{
				if(loaded.scriptName == luaFile)
				{
					script = loaded;
					break;
				}
			}

			if(script == null) script = new FunkinLua(luaFile);

			if(character != null) character.addLuaScript(script);
		}
		#end

		// HScript
		#if HSCRIPT_ALLOWED
		var scriptFile:Null<String> = findCharacterScriptFile('characters/' + name + '.hx');
		if(scriptFile == null) scriptFile = findCharacterScriptFile('data/characters/' + name + '.hx');

		if(scriptFile != null)
		{
			var script:HScript = null;
			if(Iris.instances.exists(scriptFile))
				script = cast Iris.instances.get(scriptFile);
			else
			{
				// Passed before onCreate runs, so the script can use them right away
				initHScript(scriptFile, character != null ? {character: character, characterName: name} : null);
				if(Iris.instances.exists(scriptFile))
					script = cast Iris.instances.get(scriptFile);
			}

			if(script != null && character != null)
			{
				// Lets the script talk about the character that loaded it
				script.set('character', character);
				script.set('characterName', name);
				character.addHScript(script);
			}
		}
		#end
	}

	// characters/<name> is where these files usually live, data/characters/<name> works too
	function findCharacterScriptFile(file:String):Null<String>
	{
		#if MODS_ALLOWED
		var path:String = Paths.modFolders(file);
		if(FileSystem.exists(path)) return path;

		path = Paths.getSharedPath(file);
		if(FileSystem.exists(path)) return path;
		#else
		var path:String = Paths.getSharedPath(file);
		if(Assets.exists(path)) return path;
		#end
		return null;
	}

	public function getLuaObject(tag:String):Dynamic
		return variables.get(tag);

	function startCharacterPos(char:Character, ?gfCheck:Bool = false) {
		if(gfCheck && char.curCharacter.startsWith('gf')) { //IF DAD IS GIRLFRIEND, HE GOES TO HER POSITION
			char.setPosition(GF_X, GF_Y);
			char.scrollFactor.set(0.95, 0.95);
			char.danceEveryNumBeats = 2;
		}
		char.x += char.positionArray[0];
		char.y += char.positionArray[1];
	}

	public var videoCutscene:VideoSprite = null;
	public function startVideo(name:String, forMidSong:Bool = false, canSkip:Bool = true, loop:Bool = false, playOnLoad:Bool = true)
	{
		#if VIDEOS_ALLOWED
		inCutscene = !forMidSong;
		// Cutscenes are pausable, so the player can freeze or skip one without losing it.
		canPause = true;

		var foundFile:Bool = false;
		var fileName:String = Paths.video(name);

		#if sys
		if (FileSystem.exists(fileName))
		#else
		if (OpenFlAssets.exists(fileName))
		#end
		foundFile = true;

		if (foundFile)
		{
			var captionPath:String = 'songs/' + songName + '/subtitles/start-cutscene';
			var cutscene:VideoSprite = new VideoSprite(fileName, forMidSong, canSkip, loop, captionPath);
			videoCutscene = cutscene;
			if(forMidSong) cutscene.videoSprite.bitmap.rate = playbackRate;
			callOnScripts('onCutsceneStart', [name]);

			// Shared by the natural end and both skip paths. `finished` keeps a skip's
			// onSkip + onEndReached pair from reporting the end twice.
			var finished:Bool = false;
			function onVideoEnd(skipped:Bool)
			{
				if (finished) return;
				finished = true;

				if (!forMidSong && !isDead && generatedMusic && PlayState.SONG.notes[Std.int(curStep / 16)] != null && !endingSong && !isCameraOnForcedPos)
				{
					moveCameraSection();
					FlxG.camera.snapToTarget();
				}
				if (videoCutscene == cutscene) videoCutscene = null;
				canPause = true;
				inCutscene = false;

				callOnScripts('onCutsceneEnd', [name, skipped]);

				if (!forMidSong) startAndEnd();
			}
			cutscene.finishCallback = () -> onVideoEnd(false);
			cutscene.onSkip = () -> onVideoEnd(true);

			if (GameOverSubstate.instance != null && isDead) GameOverSubstate.instance.add(cutscene);
			else add(cutscene);

			if (playOnLoad)
				cutscene.play();
			return cutscene;
		}
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		else addTextToDebug(Language.getPhrase('debug_video_not_found', 'Video not found: {1}', [fileName]), FlxColor.RED);
		#else
		else FlxG.log.error(Language.getPhrase('debug_video_not_found', 'Video not found: {1}', [fileName]));
		#end
		//Nothing was played, so the song must not stay stuck in cutscene mode.
		inCutscene = false;
		canPause = true;
		#else
		FlxG.log.warn('Platform not supported!');
		startAndEnd();
		#end
		return null;
	}

	/** True while a cutscene that offers a skip (a video, not a dialogue) is playing. */
	public function hasSkippableCutscene():Bool
	{
		#if VIDEOS_ALLOWED
		return videoCutscene != null && videoCutscene.canSkip;
		#else
		return false;
		#end
	}

	/**
	 * Ends the running cutscene the same way holding accept does, and carries on:
	 * a pre-song video leads into the countdown, a mid-song one just lets the song
	 * continue from where it is. Nothing is restarted.
	 */
	public function skipCutscene():Void
	{
		#if VIDEOS_ALLOWED
		if(videoCutscene == null) return;

		var cutscene:VideoSprite = videoCutscene;
		videoCutscene = null;
		if(cutscene.onSkip != null)
			cutscene.onSkip();
		cutscene.destroy();
		#end
	}

	function startAndEnd()
	{
		if(endingSong)
			endSong();
		else
			startCountdown();
	}

	var dialogueCount:Int = 0;
	public var psychDialogue:DialogueBoxPsych;
	public var subtitles:Subtitles = null;
	//You don't have to add a song, just saying. You can just do "startDialogue(DialogueBoxPsych.parseDialogue(Paths.json(songName + '/dialogue')))" and it should load dialogue.json
	public function startDialogue(dialogueFile:DialogueFile, ?song:String = null):Void
	{
		// TO DO: Make this more flexible, maybe?
		if(psychDialogue != null) return;

		if(dialogueFile.dialogue.length > 0) {
			inCutscene = true;
			psychDialogue = new DialogueBoxPsych(dialogueFile, song);
			psychDialogue.scrollFactor.set();
			if(endingSong) {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					endSong();
				}
			} else {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					startCountdown();
				}
			}
			psychDialogue.nextDialogueThing = startNextDialogue;
			psychDialogue.skipDialogueThing = skipDialogue;
			psychDialogue.cameras = [camHUD];
			add(psychDialogue);
		} else {
			FlxG.log.warn('Your dialogue file is badly formatted!');
			startAndEnd();
		}
	}

	var startTimer:FlxTimer;
	var finishTimer:FlxTimer = null;

	// For being able to mess with the sprites on Lua
	public var countdownReady:FlxSprite;
	public var countdownSet:FlxSprite;
	public var countdownGo:FlxSprite;
	public static var startOnTime:Float = 0;

	function cacheCountdown()
	{
		var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
		var introImagesArray:Array<String> = switch(stageUI) {
			case "pixel": ['pixelUI/ready-pixel', 'pixelUI/set-pixel', 'pixelUI/date-pixel'];
			case "normal": ["ready", "set" ,"go"];
			default: ['${uiPrefix}UI/ready${uiPostfix}', '${uiPrefix}UI/set${uiPostfix}', '${uiPrefix}UI/go${uiPostfix}'];
		}
		introAssets.set(stageUI, introImagesArray);
		var introAlts:Array<String> = introAssets.get(stageUI);
		for (asset in introAlts) Paths.image(asset);

		Paths.sound('intro3' + introSoundsSuffix);
		Paths.sound('intro2' + introSoundsSuffix);
		Paths.sound('intro1' + introSoundsSuffix);
		Paths.sound('introGo' + introSoundsSuffix);
	}

	public function startCountdown()
	{
		if(startedCountdown) {
			callOnScripts('onStartCountdown');
			return false;
		}

		//A cutscene that faded its own track out must not keep fading the song once it starts.
		if (FlxG.sound.music != null && FlxG.sound.music.fadeTween != null)
			FlxG.sound.music.fadeTween.cancel();

		if (ClientPrefs.data.skipCountdown) skipCountdown = true;

		seenCutscene = true;
		inCutscene = false;
		var ret:Dynamic = callOnScripts('onStartCountdown', null, true);
		if(ret != LuaUtils.Function_Stop) {
			if (skipCountdown || startOnTime > 0) skipArrowStartTween = true;

			canPause = true;
			generateStaticArrows(0);
			generateStaticArrows(1);
			for (i in 0...playerStrums.length) {
				setOnScripts('defaultPlayerStrumX' + i, playerStrums.members[i].x);
				setOnScripts('defaultPlayerStrumY' + i, playerStrums.members[i].y);
			}
			for (i in 0...opponentStrums.length) {
				setOnScripts('defaultOpponentStrumX' + i, opponentStrums.members[i].x);
				setOnScripts('defaultOpponentStrumY' + i, opponentStrums.members[i].y);
				//if(ClientPrefs.data.middleScroll) opponentStrums.members[i].visible = false;
			}

			startedCountdown = true;
			Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
			setOnScripts('startedCountdown', true);
			callOnScripts('onCountdownStarted');

			var swagCounter:Int = 0;
			if (startOnTime > 0) {
				clearNotesBefore(startOnTime);
				setSongTime(startOnTime - 350);
				return true;
			}
			else if (skipCountdown)
			{
				// Charts converted from V-Slice start their notes at 0 ms, so dropping straight
				// into the song would swallow the first notes. Let them scroll in for two beats.
				var firstNoteTime:Float = unspawnNotes.length > 0 ? unspawnNotes[0].strumTime : 1;
				if (firstNoteTime <= 0) Conductor.songPosition = -Conductor.crochet * 2 + Conductor.offset;
				else setSongTime(0);
				return true;
			}

			//Same lead-in for the normal countdown: a chart whose first note sits at 0 ms
			//would otherwise be at the receptor on the exact frame the song starts.
			if (unspawnNotes.length > 0 && unspawnNotes[0].strumTime <= 0)
				Conductor.songPosition -= Conductor.crochet * 2;

			moveCameraSection();

			startTimer = new FlxTimer().start(Conductor.crochet / 1000 / playbackRate, function(tmr:FlxTimer)
			{
				characterBopper(tmr.loopsLeft);

				var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
				var introImagesArray:Array<String> = switch(stageUI) {
					case "pixel": ['pixelUI/ready-pixel', 'pixelUI/set-pixel', 'pixelUI/date-pixel'];
					case "normal": ["ready", "set" ,"go"];
					default: ['${uiPrefix}UI/ready${uiPostfix}', '${uiPrefix}UI/set${uiPostfix}', '${uiPrefix}UI/go${uiPostfix}'];
				}
				introAssets.set(stageUI, introImagesArray);

				var introAlts:Array<String> = introAssets.get(stageUI);
				var antialias:Bool = (ClientPrefs.data.antialiasing && !isPixelStage);
				var tick:Countdown = THREE;

				switch (swagCounter)
				{
					case 0:
						FlxG.sound.play(Paths.sound('intro3' + introSoundsSuffix), 0.6);
						tick = THREE;
					case 1:
						countdownReady = createCountdownSprite(introAlts[0], antialias);
						FlxG.sound.play(Paths.sound('intro2' + introSoundsSuffix), 0.6);
						tick = TWO;
					case 2:
						countdownSet = createCountdownSprite(introAlts[1], antialias);
						FlxG.sound.play(Paths.sound('intro1' + introSoundsSuffix), 0.6);
						tick = ONE;
					case 3:
						countdownGo = createCountdownSprite(introAlts[2], antialias);
						FlxG.sound.play(Paths.sound('introGo' + introSoundsSuffix), 0.6);
						tick = GO;
					case 4:
						tick = START;
				}

				if(!skipArrowStartTween)
				{
					notes.forEachAlive(function(note:Note) {
						if(ClientPrefs.data.opponentStrums || note.mustPress)
						{
							note.copyAlpha = false;
							note.alpha = note.multAlpha;
							if(ClientPrefs.data.middleScroll && !note.mustPress)
								note.alpha *= 0.35;
						}
					});
				}

				stagesFunc(function(stage:BaseStage) stage.countdownTick(tick, swagCounter));
				callOnLuas('onCountdownTick', [swagCounter]);
				callOnHScript('onCountdownTick', [tick, swagCounter]);
				// The number on screen: 3, 2, 1 then 0 for GO
				if(swagCounter < 4) callOnScripts('onCountdown', [3 - swagCounter]);

				swagCounter += 1;
			}, 5);
		}
		return true;
	}

	inline private function createCountdownSprite(image:String, antialias:Bool):FlxSprite
	{
		var spr:FlxSprite = new FlxSprite().loadGraphic(Paths.image(image));
		spr.cameras = [camHUD];
		spr.scrollFactor.set();
		spr.updateHitbox();

		if (PlayState.isPixelStage)
			spr.setGraphicSize(Std.int(spr.width * daPixelZoom));

		spr.screenCenter();
		spr.antialiasing = antialias;
		insert(members.indexOf(noteGroup), spr);
		FlxTween.tween(spr, {/*y: spr.y + 100,*/ alpha: 0}, Conductor.crochet / 1000, {
			ease: FlxEase.cubeInOut,
			onComplete: function(twn:FlxTween)
			{
				remove(spr);
				spr.destroy();
			}
		});
		return spr;
	}

	public function addBehindGF(obj:FlxBasic)
	{
		insert(members.indexOf(gfGroup), obj);
	}
	public function addBehindBF(obj:FlxBasic)
	{
		insert(members.indexOf(boyfriendGroup), obj);
	}
	public function addBehindDad(obj:FlxBasic)
	{
		insert(members.indexOf(dadGroup), obj);
	}

	public function clearNotesBefore(time:Float)
	{
		var i:Int = unspawnNotes.length - 1;
		while (i >= 0) {
			var daNote:Note = unspawnNotes[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;

				daNote.kill();
				unspawnNotes.remove(daNote);
				daNote.destroy();
			}
			--i;
		}

		i = notes.length - 1;
		while (i >= 0) {
			var daNote:Note = notes.members[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;
				invalidateNote(daNote);
			}
			--i;
		}
	}

	// fun fact: Dynamic Functions can be overriden by just doing this
	// `updateScore = function(miss:Bool = false) { ... }
	// its like if it was a variable but its just a function!
	// cool right? -Crow
	public dynamic function updateScore(miss:Bool = false, scoreBop:Bool = true)
	{
		var ret:Dynamic = callOnScripts('preUpdateScore', [miss], true);
		if (ret == LuaUtils.Function_Stop)
			return;

		updateScoreText();
		if (!miss && !cpuControlled && scoreBop)
			doScoreBop();

		callOnScripts('onUpdateScore', [miss]);
	}

	public dynamic function updateScoreText()
	{
		if (ClientPrefs.data.sekaiScoring)
		{
			var counts:String = Language.getPhrase('hud_judgements_sekai', '{1}: {2} | {3}: {4} | {5}: {6} | {7}: {8} | {9}: {10}', [
				sekaiLabel('sick'), ratingsData[0].hits,
				sekaiLabel('good'), ratingsData[1].hits,
				sekaiLabel('bad'), ratingsData[2].hits,
				sekaiLabel('shit'), ratingsData[3].hits,
				sekaiLabel('miss'), songMisses
			]);
			scoreTxt.text = Language.getPhrase('hud_score_sekai', 'Score: {1} | {2}', [formatScore(songScore), counts]);
			updateHudStats();
			return;
		}

		var str:String = Language.getPhrase('rating_$ratingName', ratingName);
		if(totalPlayed != 0)
		{
			var percent:Float = CoolUtil.floorDecimal(ratingPercent * 100, 2);
			str += ' (${percent}%) - ' + Language.getPhrase(ratingFC);
		}

		var tempScore:String;
		if(!instakillOnMiss) tempScore = Language.getPhrase('score_text', 'Score: {1} | Misses: {2} | Rating: {3}', [formatScore(songScore), songMisses, str]);
		else tempScore = Language.getPhrase('score_text_instakill', 'Score: {1} | Rating: {2}', [formatScore(songScore), str]);
		scoreTxt.text = tempScore;

		updateHudStats();
	}

	/** Refreshes the optional NPS readout. */
	public function updateHudStats():Void
	{
		if (npsTxt != null)
		{
			//Only the hits from the last second count, so the number drops back down when
			//the section stops feeding notes.
			var cutoff:Float = Conductor.songPosition - 1000;
			while (npsHitTimes.length > 0 && npsHitTimes[0] < cutoff)
				npsHitTimes.shift();

			currentNPS = npsHitTimes.length;
			npsTxt.text = Language.getPhrase('hud_nps', 'NPS: {1}', [currentNPS]);
		}
	}

	inline function noteHitRating():String
	{
		var absDiff:Float = Math.abs(lastHitDiff);
		if (ratingsData.length >= 3)
		{
			if (absDiff <= ratingsData[0].hitWindow) return 'sick';
			if (absDiff <= ratingsData[1].hitWindow) return 'good';
			if (absDiff <= ratingsData[2].hitWindow) return 'bad';
			return 'shit';
		}
		if (absDiff <= ClientPrefs.data.sickWindow) return 'sick';
		if (absDiff <= ClientPrefs.data.goodWindow) return 'good';
		if (absDiff <= ClientPrefs.data.badWindow) return 'bad';
		return 'shit';
	}

	/** F3 toggles a readout of FPS, memory, song progress and play state. */
	function handleDebugOverlay(elapsed:Float):Void
	{
		fpsCounter++;
		fpsTimer += elapsed;
		if (fpsTimer >= 1)
		{
			currentFPS = Math.round(fpsCounter / fpsTimer);
			fpsCounter = 0;
			fpsTimer = 0;
		}

		if (debugOverlay != null && FlxG.keys.justPressed.F3)
		{
			debugOverlayOn = !debugOverlayOn;
			debugOverlay.visible = debugOverlayOn;
		}

		if (!debugOverlayOn || debugOverlay == null) return;

		var mem:String = 'n/a';
		#if cpp
		mem = CoolUtil.floorDecimal(openfl.system.System.totalMemory / (1024 * 1024), 1) + ' MB';
		#end

		var length:Float = (FlxG.sound.music != null) ? FlxG.sound.music.length / 1000 : 0;
		var position:Float = Conductor.songPosition / 1000;
		var flags:String = '';
		if (practiceMode) flags += ' | ' + Language.getPhrase('debug_practice', 'PRACTICE');
		if (cpuControlled) flags += ' | ' + Language.getPhrase('debug_botplay', 'BOTPLAY');
		if (instakillOnMiss) flags += ' | ' + Language.getPhrase('debug_instakill', 'INSTAKILL');
		if (endingSong) flags += ' | ' + Language.getPhrase('debug_ending', 'ENDING');

		debugOverlay.text = Language.getPhrase('debug_overlay',
			'FPS: {1} | MEM: {2}\nSong: {3} ({4})\nTime: {5} / {6} | BPM: {7}\nNotes: {8} | Combo: {9} / {10} | Acc: {11}% | NPS: {12}{13}',
			[currentFPS, mem, SONG.song, Difficulty.getString(), formatTime(position), formatTime(length), Conductor.bpm,
			 notes.length, combo, maxCombo, CoolUtil.floorDecimal(ratingPercent * 100, 2), CoolUtil.floorDecimal(currentNPS, 1), flags]);
	}

	/** Andromeda-style judgement presets: override the rating windows without touching the saved sliders. */
	function applyJudgementPreset():Void
	{
		var windows:Array<Float> = switch (ClientPrefs.data.judgementPreset)
		{
			case 'Lenient': [50, 100, 150];
			case 'Kade': [45, 90, 135];
			case 'Strict': [30, 60, 90];
			case 'ITG': [22.5, 45, 90];
			default: null;
		}
		if (windows == null) return;

		for (i in 0...ratingsData.length)
		{
			if (i < windows.length) ratingsData[i].hitWindow = windows[i];
		}
	}

	/**
	 * Project SEKAI's judgement table, from the Rhythm game mechanics page:
	 * PERFECT +-41.7ms at 100%, GREAT to 83.3ms at 70%, GOOD to 108.3ms at 50%,
	 * BAD to 125ms at 0%. Rating art is reused from Prism's own set.
	 */
	function applySekaiScoring():Void
	{
		if (!ClientPrefs.data.sekaiScoring) return;

		ratingsData = [
			sekaiRating('sick', 41.7, 1.0, 1000, true),
			sekaiRating('good', 83.3, 0.7, 700, false),
			sekaiRating('bad', 108.3, 0.5, 500, false),
			sekaiRating('shit', 125.0, 0.0, 0, false)
		];
	}

	function sekaiRating(name:String, window:Float, mod:Float, scoreValue:Int, splash:Bool):Rating
	{
		var rating:Rating = new Rating(name);
		rating.hitWindow = window;
		rating.ratingMod = mod;
		rating.score = scoreValue;
		rating.noteSplash = splash;
		rating.hits = 0;
		return rating;
	}

	/** SEKAI's combo bonus: 1.0, plus 0.01 per 100 combo, capped at 1.1. */
	function sekaiComboMultiplier(currentCombo:Int):Float
	{
		var bonus:Float = Math.floor(currentCombo / 100) * 0.01;
		if (bonus > 0.1) bonus = 0.1;
		return 1 + bonus;
	}

	/** Tints the judgement popup to match the rating, like Mr Meowzz's Color Ratings. */
	function ratingTint(rating:String):Int
	{
		return switch (rating)
		{
			case 'sick': 0xFF7CFF7C;
			case 'good': 0xFF9BD2FF;
			case 'bad': 0xFFFFD07C;
			default: 0xFFFF8080;
		}
	}

	/** SEKAI calls Prism's four judgements PERFECT/GREAT/GOOD/BAD. */
	public static function sekaiLabel(rating:String):String
	{
		return switch (rating)
		{
			case 'sick', 'perfect': Language.getPhrase('judge_perfect', 'PERFECT');
			case 'good', 'great': Language.getPhrase('judge_great', 'GREAT');
			case 'bad', 'good2': Language.getPhrase('judge_good', 'GOOD');
			case 'shit', 'bad2': Language.getPhrase('judge_bad', 'BAD');
			case 'miss': Language.getPhrase('judge_miss', 'MISS');
			default: rating.toUpperCase();
		}
	}

	/** Psych Plus' abbreviated score readout. */
	function formatScore(value:Int):String
	{
		if (!ClientPrefs.data.abbreviateScore || value < 1000) return Std.string(value);
		if (value >= 1000000000) return CoolUtil.floorDecimal(value / 1000000000, 1) + 'B';
		if (value >= 1000000) return CoolUtil.floorDecimal(value / 1000000, 1) + 'M';
		return CoolUtil.floorDecimal(value / 1000, 1) + 'K';
	}

	inline function formatTime(seconds:Float):String
	{
		var total:Int = Std.int(Math.max(seconds, 0));
		var mins:Int = Std.int(total / 60);
		var secs:Int = total % 60;
		return (mins < 10 ? '0' : '') + mins + ':' + (secs < 10 ? '0' : '') + secs;
	}

	public dynamic function fullComboFunction()
	{
		var sicks:Int = ratingsData[0].hits;
		var goods:Int = ratingsData[1].hits;
		var bads:Int = ratingsData[2].hits;
		var shits:Int = ratingsData[3].hits;

		ratingFC = "";
		if(songMisses == 0)
		{
			if (bads > 0 || shits > 0) ratingFC = 'FC';
			else if (goods > 0) ratingFC = 'GFC';
			else if (sicks > 0) ratingFC = 'SFC';
		}
		else {
			if (songMisses < 10) ratingFC = 'SDCB';
			else ratingFC = 'Clear';
		}
	}

	public function doScoreBop():Void {
		if(!ClientPrefs.data.scoreZoom)
			return;

		if(scoreTxtTween != null)
			scoreTxtTween.cancel();

		scoreTxt.scale.x = 1.075;
		scoreTxt.scale.y = 1.075;
		scoreTxtTween = FlxTween.tween(scoreTxt.scale, {x: 1, y: 1}, 0.2, {
			onComplete: function(twn:FlxTween) {
				scoreTxtTween = null;
			}
		});
	}

	public function setSongTime(time:Float)
	{
		FlxG.sound.music.pause();
		vocals.pause();
		opponentVocals.pause();

		FlxG.sound.music.time = time - Conductor.offset;
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		FlxG.sound.music.play();

		if (Conductor.songPosition < vocals.length)
		{
			vocals.time = time - Conductor.offset;
			#if FLX_PITCH vocals.pitch = playbackRate; #end
			vocals.play();
		}
		else vocals.pause();

		if (Conductor.songPosition < opponentVocals.length)
		{
			opponentVocals.time = time - Conductor.offset;
			#if FLX_PITCH opponentVocals.pitch = playbackRate; #end
			opponentVocals.play();
		}
		else opponentVocals.pause();
		Conductor.songPosition = time;
	}

	public function startNextDialogue() {
		dialogueCount++;
		stagesFunc(function(stage:BaseStage) stage.startNextDialogue(dialogueCount));
		callOnScripts('onNextDialogue', [dialogueCount]);
	}

	public function skipDialogue() {
		stagesFunc(function(stage:BaseStage) stage.onSkipDialogue(dialogueCount));
		callOnScripts('onSkipDialogue', [dialogueCount]);
	}

	/**
	 * Adds the shared ABot/Nene speaker stage once, drawn behind the characters.
	 * Used by the erect stages, and exposed to Lua/HScript as `markAsPicoCapable()`
	 * so modded stages can opt into the speakers too.
	 */
	public function addPicoSpeakers(forceABot:Bool = false):PicoCapableStage
	{
		if (PicoCapableStage.instance == null)
		{
			var pico:PicoCapableStage = new PicoCapableStage(forceABot);
			stages.remove(pico);
			stages.insert(stages.length - 2, pico);
		}
		return PicoCapableStage.instance;
	}

	// Marks the stage as an erect one: they all share the ABot/Nene speakers
	function erect(stage:BaseStage):BaseStage
	{
		addPicoSpeakers();
		return stage;
	}

	function makeGameOverSubstate():GameOverSubstate
	{
		var subState:GameOverSubstate = new GameOverSubstate(boyfriend);
		stagesFunc(function(stage:BaseStage) stage.gameOverStart(subState));
		return subState;
	}

	function startSong():Void
	{
		startingSong = false;
		if(scoreSystem != null) scoreSystem.reset();

		if(inst is StreamedSound)
			(cast inst : StreamedSound).playAsMusic(1, false);
		else
		{
			@:privateAccess
			FlxG.sound.playMusic(inst._sound, 1, false);
		}
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		FlxG.sound.music.onComplete = finishSong.bind();
		vocals.play();
		opponentVocals.play();

		if(subtitles != null)
			subtitles.assignSubtitles('songs/' + songName + '/subtitles/song-lyrics', FlxG.sound.music);

		setSongTime(Math.max(0, startOnTime - 500) + Conductor.offset);
		startOnTime = 0;

		if(paused) {
			//trace('Oopsie doopsie! Paused sound');
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}

		stagesFunc(function(stage:BaseStage) stage.startSong());

		// Song duration in a float, useful for the time left feature
		songLength = FlxG.sound.music.length;
		FlxTween.tween(timeBar, {alpha: 1}, 0.5, {ease: FlxEase.circOut});
		FlxTween.tween(timeTxt, {alpha: 1}, 0.5, {ease: FlxEase.circOut});

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence (with Time Left)
		if(autoUpdateRPC) DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter(), true, songLength);
		#end
		setOnScripts('songLength', songLength);
		callOnScripts('onSongStart');
	}

	private var noteTypes:Array<String> = [];
	private var eventsPushed:Array<String> = [];
	private var totalColumns: Int = 4;

	private function generateSong():Void
	{
		// FlxG.log.add(ChartParser.parse());
		songSpeed = PlayState.SONG.speed;
		songSpeedType = ClientPrefs.getGameplaySetting('scrolltype');
		switch(songSpeedType)
		{
			case "multiplicative":
				songSpeed = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed');
			case "constant":
				songSpeed = ClientPrefs.getGameplaySetting('scrollspeed');
		}

		var songData = SONG;
		Conductor.bpm = songData.bpm;

		curSong = songData.song;

		vocals = new FlxSound();
		opponentVocals = new FlxSound();
		try
		{
			if (songData.needsVoices)
			{
				var playerPostfix:String = (boyfriend.vocalsFile == null || boyfriend.vocalsFile.length < 1) ? 'Player' : boyfriend.vocalsFile;
				var playerVocals:FlxSound = StreamedSound.vocalTrack(songData.song, playerPostfix, true);
				if(playerVocals != null) vocals = playerVocals;
				
				var oppPostfix:String = (dad.vocalsFile == null || dad.vocalsFile.length < 1) ? 'Opponent' : dad.vocalsFile;
				var oppVocals:FlxSound = StreamedSound.vocalTrack(songData.song, oppPostfix);
				if(oppVocals != null) opponentVocals = oppVocals;
			}
		}
		catch (e:Dynamic) {}

		#if FLX_PITCH
		vocals.pitch = playbackRate;
		opponentVocals.pitch = playbackRate;
		#end
		FlxG.sound.list.add(vocals);
		FlxG.sound.list.add(opponentVocals);

		try
		{
			inst = StreamedSound.instTrack(songData.song);
		}
		catch (e:Dynamic) {}
		if(inst == null) inst = new FlxSound();
		// A streamed inst becomes FlxG.sound.music in startSong(), which Flixel updates on its own.
		if(!(inst is StreamedSound)) FlxG.sound.list.add(inst);

		notes = new FlxTypedGroup<Note>();
		noteGroup.add(notes);

		try
		{
			var eventsChart:SwagSong = Song.getChart('events', songName);
			if(eventsChart != null)
				for (event in eventsChart.events) //Event Notes
					for (i in 0...event[1].length)
						makeEvent(event, i);
		}
		catch(e:Dynamic) {}

		var oldNote:Note = null;
		var sectionsData:Array<SwagSection> = PlayState.SONG.notes;
		var ghostNotesCaught:Int = 0;
		var daBpm:Float = Conductor.bpm;
	
		for (section in sectionsData)
		{
			if (section.changeBPM != null && section.changeBPM && section.bpm != null && daBpm != section.bpm)
				daBpm = section.bpm;

			for (i in 0...section.sectionNotes.length)
			{
				final songNotes: Array<Dynamic> = section.sectionNotes[i];
				var spawnTime: Float = songNotes[0];
				var noteColumn: Int = Std.int(songNotes[1] % totalColumns);
				var holdLength: Float = songNotes[2];
				var noteType: String = !Std.isOfType(songNotes[3], String) ? Note.defaultNoteTypes[songNotes[3]] : songNotes[3];
				if (Math.isNaN(holdLength))
					holdLength = 0.0;

				var gottaHitNote:Bool = (songNotes[1] < totalColumns);

				if (i != 0) {
					// CLEAR ANY POSSIBLE GHOST NOTES
					// Walked backwards: removing an entry while iterating forwards skipped the
					// element that shifted into its slot, so a duplicate could be missed.
					var evil:Int = unspawnNotes.length - 1;
					while(evil >= 0)
					{
						var evilNote:Note = unspawnNotes[evil];
						var matches: Bool = (noteColumn == evilNote.noteData && gottaHitNote == evilNote.mustPress && evilNote.noteType == noteType);
						if (matches && Math.abs(spawnTime - evilNote.strumTime) < flixel.math.FlxMath.EPSILON) {
							if (evilNote.tail.length > 0)
								for (tail in evilNote.tail)
								{
									tail.destroy();
									unspawnNotes.remove(tail);
								}
							evilNote.destroy();
							unspawnNotes.remove(evilNote);
							ghostNotesCaught++;
						}
						evil--;
					}
				}

				var swagNote:Note = new Note(spawnTime, noteColumn, oldNote);
				var isAlt: Bool = section.altAnim && !gottaHitNote;
				swagNote.gfNote = (section.gfSection && gottaHitNote == section.mustHitSection);
				swagNote.animSuffix = isAlt ? "-alt" : "";
				swagNote.mustPress = gottaHitNote;
				swagNote.sustainLength = holdLength;
				swagNote.noteType = noteType;
	
				swagNote.scrollFactor.set();
				unspawnNotes.push(swagNote);

				// Only head notes, sustains are generated from them below
				callOnLuas('onNoteCreation', [swagNote.noteData, swagNote.noteType, swagNote.strumTime, swagNote.mustPress]);
				callOnHScript('onNoteCreation', [swagNote]);

				var curStepCrochet:Float = 60 / daBpm * 1000 / 4.0;
				final roundSus:Int = Math.round(swagNote.sustainLength / curStepCrochet);
				if(roundSus > 0)
				{
					for (susNote in 0...roundSus)
					{
						oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];

						var sustainNote:Note = new Note(spawnTime + (curStepCrochet * susNote), noteColumn, oldNote, true);
						sustainNote.animSuffix = swagNote.animSuffix;
						sustainNote.mustPress = swagNote.mustPress;
						sustainNote.gfNote = swagNote.gfNote;
						sustainNote.noteType = swagNote.noteType;
						sustainNote.scrollFactor.set();
						sustainNote.parent = swagNote;
						unspawnNotes.push(sustainNote);
						swagNote.tail.push(sustainNote);

						sustainNote.correctionOffset = swagNote.height / 2;
						if(!PlayState.isPixelStage)
						{
							if(oldNote.isSustainNote)
							{
								oldNote.scale.y *= Note.SUSTAIN_SIZE / oldNote.frameHeight;
								oldNote.scale.y /= playbackRate;
								oldNote.resizeByRatio(curStepCrochet / Conductor.stepCrochet);
							}

							if(ClientPrefs.data.downScroll)
								sustainNote.correctionOffset = 0;
						}
						else if(oldNote.isSustainNote)
						{
							oldNote.scale.y /= playbackRate;
							oldNote.resizeByRatio(curStepCrochet / Conductor.stepCrochet);
						}

						if (sustainNote.mustPress) sustainNote.x += FlxG.width / 2; // general offset
						else if(ClientPrefs.data.middleScroll)
						{
							sustainNote.x += 310;
							if(noteColumn > 1) //Up and Right
								sustainNote.x += FlxG.width / 2 + 25;
						}
					}
				}

				if (swagNote.mustPress)
				{
					swagNote.x += FlxG.width / 2; // general offset
				}
				else if(ClientPrefs.data.middleScroll)
				{
					swagNote.x += 310;
					if(noteColumn > 1) //Up and Right
					{
						swagNote.x += FlxG.width / 2 + 25;
					}
				}
				if(!noteTypes.contains(swagNote.noteType))
					noteTypes.push(swagNote.noteType);

				oldNote = swagNote;
			}
		}
		trace('["${SONG.song.toUpperCase()}" CHART INFO]: Ghost Notes Cleared: $ghostNotesCaught');
		for (event in songData.events) //Event Notes
			for (i in 0...event[1].length)
				makeEvent(event, i);

		unspawnNotes.sort(sortByTime);

		// Holds are fixed once the chart is generated, so work out here whether the sustain walk in
		// keysCheck() has anything to look at. Scripts are handled separately, because they can
		// spawn notes at runtime, and a scripted song never takes the fast path.
		hasPlayerSustains = false;
		for (holdNote in unspawnNotes)
		{
			if (holdNote != null && holdNote.isSustainNote && holdNote.mustPress)
			{
				hasPlayerSustains = true;
				break;
			}
		}

		generatedMusic = true;
	}

	// called only once per different event (Used for precaching)
	function eventPushed(event:EventNote) {
		eventPushedUnique(event);
		if(eventsPushed.contains(event.event)) {
			return;
		}

		stagesFunc(function(stage:BaseStage) stage.eventPushed(event));
		eventsPushed.push(event.event);
	}

	// called by every event with the same name
	function eventPushedUnique(event:EventNote) {
		switch(event.event) {
			case "Change Character":
				var charType:Int = 0;
				switch(event.value1.toLowerCase()) {
					case 'gf' | 'girlfriend':
						charType = 2;
					case 'dad' | 'opponent':
						charType = 1;
					default:
						var val1:Int = Std.parseInt(event.value1);
						if(Math.isNaN(val1)) val1 = 0;
						charType = val1;
				}

				var newCharacter:String = event.value2;
				addCharacterToList(newCharacter, charType);

			case 'Play Sound':
				Paths.sound(event.value1); //Precache sound
		}
		stagesFunc(function(stage:BaseStage) stage.eventPushedUnique(event));
	}

	function eventEarlyTrigger(event:EventNote):Float {
		var returnedValue:Null<Float> = callOnScripts('eventEarlyTrigger', [event.event, event.value1, event.value2, event.strumTime], true);
		if(returnedValue != null && returnedValue != 0) {
			return returnedValue;
		}

		switch(event.event) {
			case 'Kill Henchmen': //Better timing so that the kill sound matches the beat intended
				return 280; //Plays 280ms before the actual position
		}
		return 0;
	}

	public static function sortByTime(Obj1:Dynamic, Obj2:Dynamic):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.strumTime, Obj2.strumTime);

	function makeEvent(event:Array<Dynamic>, i:Int)
	{
		var subEvent:EventNote = {
			strumTime: event[0] + ClientPrefs.data.noteOffset,
			event: event[1][i][0],
			value1: event[1][i][1],
			value2: event[1][i][2]
		};
		eventNotes.push(subEvent);
		eventPushed(subEvent);
		callOnScripts('onEventPushed', [subEvent.event, subEvent.value1 != null ? subEvent.value1 : '', subEvent.value2 != null ? subEvent.value2 : '', subEvent.strumTime]);
	}

	public var skipArrowStartTween:Bool = false; //for lua
	private function generateStaticArrows(player:Int):Void
	{
		var strumLineX:Float = ClientPrefs.data.middleScroll ? STRUM_X_MIDDLESCROLL : STRUM_X;
		var strumLineY:Float = ClientPrefs.data.downScroll ? (FlxG.height - 150) : 50;
		for (i in 0...4)
		{
			// FlxG.log.add(i);
			var targetAlpha:Float = 1;
			if (player < 1)
			{
				if(!ClientPrefs.data.opponentStrums) targetAlpha = 0;
				else if(ClientPrefs.data.middleScroll) targetAlpha = 0.35;
			}

			var babyArrow:StrumNote = new StrumNote(strumLineX, strumLineY, i, player);
			babyArrow.downScroll = ClientPrefs.data.downScroll;
			if (!isStoryMode && !skipArrowStartTween)
			{
				//babyArrow.y -= 10;
				babyArrow.alpha = 0;
				FlxTween.tween(babyArrow, {/*y: babyArrow.y + 10,*/ alpha: targetAlpha}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
			}
			else babyArrow.alpha = targetAlpha;

			if (player == 1)
				playerStrums.add(babyArrow);
			else
			{
				if(ClientPrefs.data.middleScroll)
				{
					babyArrow.x += 310;
					if(i > 1) { //Up and Right
						babyArrow.x += FlxG.width / 2 + 25;
					}
				}
				opponentStrums.add(babyArrow);
			}

			strumLineNotes.add(babyArrow);
			babyArrow.playerPosition();

			// Objects can't cross into Lua, so it gets the direction and player instead
			callOnLuas('onStrumCreation', [i, player]);
			callOnHScript('onStrumCreation', [babyArrow]);
		}
	}

	override function openSubState(SubState:FlxSubState)
	{
		stagesFunc(function(stage:BaseStage) stage.openSubState(SubState));
		if (paused)
		{
			backend.Fever.pause();
			if (FlxG.sound.music != null)
			{
				FlxG.sound.music.pause();
				vocals.pause();
				opponentVocals.pause();
			}
			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = false);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = false);
		}

		super.openSubState(SubState);
	}

	public var canResync:Bool = true;
	override function closeSubState()
	{
		super.closeSubState();
		
		stagesFunc(function(stage:BaseStage) stage.closeSubState());
		if (paused)
		{
			backend.Fever.resume();
			if (FlxG.sound.music != null && !startingSong && canResync)
			{
				resyncVocals();
			}
			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = true);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = true);

			paused = false;
			callOnScripts('onResume');
			resetRPC(startTimer != null && startTimer.finished);
		}
	}

	#if DISCORD_ALLOWED
	override public function onFocus():Void
	{
		super.onFocus();
		if (!paused && health > 0)
		{
			resetRPC(Conductor.songPosition > 0.0);
		}
	}

	override public function onFocusLost():Void
	{
		super.onFocusLost();
		if (!paused && health > 0 && autoUpdateRPC)
		{
			DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		}
	}
	#end

	// Updating Discord Rich Presence.
	public var autoUpdateRPC:Bool = true; //performance setting for custom RPC things
	function resetRPC(?showTime:Bool = false)
	{
		#if DISCORD_ALLOWED
		if(!autoUpdateRPC) return;

		if (showTime)
			DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter(), true, songLength - Conductor.songPosition - ClientPrefs.data.noteOffset);
		else
			DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		#end
	}

	function resyncVocals():Void
	{
		if(finishTimer != null) return;

		trace('resynced vocals at ' + Math.floor(Conductor.songPosition));

		FlxG.sound.music.play();
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		Conductor.songPosition = FlxG.sound.music.time + Conductor.offset;

		var checkVocals = [vocals, opponentVocals];
		for (voc in checkVocals)
		{
			if (FlxG.sound.music.time < voc.length)
			{
				voc.time = FlxG.sound.music.time;
				#if FLX_PITCH voc.pitch = playbackRate; #end
				voc.play();
			}
			else voc.pause();
		}
	}

	public var paused:Bool = false;
	public var canReset:Bool = true;
	var startedCountdown:Bool = false;
	var canPause:Bool = true;
	var freezeCamera:Bool = false;
	var allowDebugKeys:Bool = true;

	override public function update(elapsed:Float)
	{
		handleDebugOverlay(elapsed);

		if(!inCutscene && !paused && !freezeCamera) {
			FlxG.camera.followLerp = cameraVars.lerp.follow * cameraVars.speed * cameraSpeed * playbackRate;
			var idleAnim:Bool = (boyfriend.getAnimationName().startsWith('idle') || boyfriend.getAnimationName().startsWith('danceLeft') || boyfriend.getAnimationName().startsWith('danceRight'));
			if(!startingSong && !endingSong && idleAnim) {
				boyfriendIdleTime += elapsed;
				if(boyfriendIdleTime >= 0.15) { // Kind of a mercy thing for making the achievement easier to get as it's apparently frustrating to some playerss
					boyfriendIdled = true;
				}
			} else {
				boyfriendIdleTime = 0;
			}
		}
		else FlxG.camera.followLerp = 0;
		callOnScripts('onUpdate', [elapsed]);

		super.update(elapsed);

		setOnScripts('curDecStep', curDecStep);
		setOnScripts('curDecBeat', curDecBeat);

		if(botplayTxt != null && botplayTxt.visible) {
			botplaySine += 180 * elapsed;
			botplayTxt.alpha = 1 - MathUtils.sinDeg(botplaySine);
		}

		// `startedCountdown` is still false while a pre-song cutscene runs, hence inCutscene.
		if (controls.PAUSE && canPause && (startedCountdown || inCutscene))
		{
			var ret:Dynamic = callOnScripts('onPause', null, true);
			if(ret != LuaUtils.Function_Stop) {
				openPauseMenu();
			}
		}

		if(!endingSong && !inCutscene && allowDebugKeys)
		{
			if (controls.justPressed('debug_1'))
				openChartEditor();
			else if (controls.justPressed('debug_2'))
				openCharacterEditor();
		}

		if (healthBar.bounds.max != null && health > healthBar.bounds.max)
			health = healthBar.bounds.max;

		updateIconsScale(elapsed);
		updateIconsPosition();
		backend.Fever.tick(elapsed);

		if (startedCountdown && !paused)
		{
			Conductor.songPosition += elapsed * 1000 * playbackRate;
			if (Conductor.songPosition >= Conductor.offset)
			{
				Conductor.songPosition = FlxMath.lerp(FlxG.sound.music.time + Conductor.offset, Conductor.songPosition, Math.exp(-elapsed * 5));
				var timeDiff:Float = Math.abs((FlxG.sound.music.time + Conductor.offset) - Conductor.songPosition);
				if (timeDiff > 1000 * playbackRate)
					Conductor.songPosition = Conductor.songPosition + 1000 * FlxMath.signOf(timeDiff);
			}
		}

		if (startingSong)
		{
			if (startedCountdown && Conductor.songPosition >= Conductor.offset)
				startSong();
			else if(!startedCountdown)
				Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
		}
		else if (!paused && updateTime)
		{
			var curTime:Float = Math.max(0, Conductor.songPosition - ClientPrefs.data.noteOffset);
			songPercent = (curTime / songLength);

			var songCalc:Float = (songLength - curTime);
			if(ClientPrefs.data.timeBarType == 'Time Elapsed') songCalc = curTime;

			var secondsTotal:Int = Math.floor(songCalc / 1000);
			if(secondsTotal < 0) secondsTotal = 0;

			var barType:String = ClientPrefs.data.timeBarType;
			// formatTime() concatenates a new string, and the value only changes once a
			// second, so skip the rebuild until the second (or the bar type) changes.
			if(barType != 'Song Name' && (secondsTotal != timeBarSeconds || barType != timeBarType))
			{
				timeTxt.text = FlxStringUtil.formatTime(secondsTotal, false);
				timeBarSeconds = secondsTotal;
				timeBarType = barType;
			}
		}

		updateCameraSystem(elapsed);

		FlxG.watch.addQuick("secShit", curSection);
		FlxG.watch.addQuick("beatShit", curBeat);
		FlxG.watch.addQuick("stepShit", curStep);

		// RESET = Quick Game Over Screen
		if (!ClientPrefs.data.noReset && controls.RESET && canReset && !inCutscene && startedCountdown && !endingSong)
		{
			health = 0;
			trace("RESET = True");
		}
		doDeathCheck();

		if (unspawnNotes[0] != null)
		{
			var time:Float = spawnTime * playbackRate;
			if(songSpeed < 1) time /= songSpeed;
			if(unspawnNotes[0].multSpeed < 1) time /= unspawnNotes[0].multSpeed;

			while (unspawnNotes.length > 0 && unspawnNotes[0].strumTime - Conductor.songPosition < time)
			{
				//shift() takes the same element indexOf+splice removed, without the scan.
				var dunceNote:Note = unspawnNotes.shift();
				notes.insert(0, dunceNote);
				dunceNote.spawned = true;

				//The index below is a scan of the whole note group, so only pay for it
				//when a script is loaded to read it.
				if(scriptsPresent())
				{
					callOnLuas('onSpawnNote', [notes.members.indexOf(dunceNote), dunceNote.noteData, dunceNote.noteType, dunceNote.isSustainNote, dunceNote.strumTime]);
					callOnHScript('onSpawnNote', [dunceNote]);
				}
			}
		}

		if (generatedMusic)
		{
			if(!inCutscene)
			{
				if(!cpuControlled)
					keysCheck();
				else
					playerDance();

				if(notes.length > 0)
				{
					if(startedCountdown)
					{
						var fakeCrochet:Float = (60 / SONG.bpm) * 1000;
						var i:Int = 0;
						while(i < notes.length)
						{
							var daNote:Note = notes.members[i];
							if(daNote == null)
							{
								//A group can hold null slots; without i++ this loop would spin forever.
								i++;
								continue;
							}

							var strumGroup:FlxTypedGroup<StrumNote> = playerStrums;
							if(!daNote.mustPress) strumGroup = opponentStrums;

							var strum:StrumNote = strumGroup.members[daNote.noteData];
							daNote.followStrumNote(strum, fakeCrochet, songSpeed / playbackRate);

							if(daNote.mustPress)
							{
								if(cpuControlled && !daNote.blockHit && daNote.canBeHit && (daNote.isSustainNote || daNote.strumTime <= Conductor.songPosition))
									goodNoteHit(daNote);
							}
							else if (daNote.wasGoodHit && !daNote.hitByOpponent && !daNote.ignoreNote)
								opponentNoteHit(daNote);

							if(daNote.isSustainNote && strum.sustainReduce) daNote.clipToStrumNote(strum);

							// Kill extremely late notes and cause misses
							if (Conductor.songPosition - daNote.strumTime > noteKillOffset)
							{
								if (daNote.mustPress && !cpuControlled && !daNote.ignoreNote && !endingSong && (daNote.tooLate || !daNote.wasGoodHit))
									noteMiss(daNote);

								daNote.active = daNote.visible = false;
								invalidateNote(daNote);
							}
							if(daNote.exists) i++;
						}
					}
					else
					{
						// Indexed walk instead of forEachAlive: this runs every frame until the countdown
						// starts and the closure was the last allocation left in the note path.
						var resetIndex:Int = 0;
						var resetMembers:Array<Note> = notes.members;
						while (resetIndex < notes.length)
						{
							var resetNote:Note = resetMembers[resetIndex];
							if (resetNote != null && resetNote.exists)
							{
								resetNote.canBeHit = false;
								resetNote.wasGoodHit = false;
							}
							resetIndex++;
						}
					}
				}
			}
			checkEventNote();
		}

		#if debug
		if(!endingSong && !startingSong) {
			if (FlxG.keys.justPressed.ONE) {
				KillNotes();
				FlxG.sound.music.onComplete();
			}
			if(FlxG.keys.justPressed.TWO) { //Go 10 seconds into the future :O
				setSongTime(Conductor.songPosition + 10000);
				clearNotesBefore(Conductor.songPosition);
			}
		}
		#end

		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// Scripting quality of life: F1 opens the script console, F5 hot-reloads every loaded script
		if (!inCutscene && !startingSong && !paused)
		{
			if (FlxG.keys.justPressed.F1)
				openSubState(new psychlua.ScriptConsole());
			else if (FlxG.keys.justPressed.F5)
				reloadScripts();
		}
		#end

		setOnScripts('botPlay', cpuControlled);
		callOnScripts('onUpdatePost', [elapsed]);
	}

	// Health icon updaters
	public dynamic function updateIconsScale(elapsed:Float)
	{
		//The settle style lives in HealthIcon now ('Old' / 'Lerp' / 'Spring').
		iconP1.updateBounce(elapsed, playbackRate);
		iconP2.updateBounce(elapsed, playbackRate);
	}

	/** True while the active scoring rule is Psych or Project SEKAI, whose maths PlayState keeps. */
	public function usesBuiltInScoring():Bool
	{
		if (scoreSystem == null) return true;
		return ClientPrefs.data.sekaiScoring || scoreSystem.id == 'psych';
	}

	public dynamic function updateIconsPosition()
	{
		var iconOffset:Int = 26;
		iconP1.x = healthBar.barCenter + (150 * iconP1.scale.x - 150) / 2 - iconOffset;
		iconP2.x = healthBar.barCenter - (150 * iconP2.scale.x) / 2 - iconOffset * 2;
	}

	var iconsAnimations:Bool = true;
	function set_health(value:Float):Float // You can alter how icon animations work here
	{
		value = FlxMath.roundDecimal(value, 5); //Fix Float imprecision
		if(!iconsAnimations || healthBar == null || !healthBar.enabled || healthBar.valueFunction == null)
		{
			health = value;
			return health;
		}

		// update health bar
		health = value;
		var newPercent:Null<Float> = FlxMath.remapToRange(FlxMath.bound(healthBar.valueFunction(), healthBar.bounds.min, healthBar.bounds.max), healthBar.bounds.min, healthBar.bounds.max, 0, 100);
		healthBar.percent = (newPercent != null ? newPercent : 0);

		iconP1.animation.curAnim.curFrame = (healthBar.percent < 20) ? 1 : 0; //If health is under 20%, change player icon to frame 1 (losing icon), otherwise, frame 0 (normal)
		iconP2.animation.curAnim.curFrame = (healthBar.percent > 80) ? 1 : 0; //If health is over 80%, change opponent icon to frame 1 (losing icon), otherwise, frame 0 (normal)
		return health;
	}

	function openPauseMenu()
	{
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		persistentDraw = true;
		paused = true;

		// Freeze the cutscene video as well, otherwise it keeps playing under the menu.
		#if VIDEOS_ALLOWED
		if(videoCutscene != null) videoCutscene.pause();
		#end

		if(FlxG.sound.music != null) {
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}
		if(!cpuControlled)
		{
			for (note in playerStrums)
				if(note.animation.curAnim != null && note.animation.curAnim.name != 'static')
				{
					note.playAnim('static');
					note.resetAnim = 0;
				}
		}
		openSubState(new PauseSubState());

		#if DISCORD_ALLOWED
		if(autoUpdateRPC) DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		#end
	}

	function openChartEditor()
	{
		canResync = false;
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		chartingMode = true;
		paused = true;

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if(vocals != null)
			vocals.pause();
		if(opponentVocals != null)
			opponentVocals.pause();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Chart Editor", null, null, true);
		DiscordClient.resetClientID();
		#end

		MusicBeatState.switchState(new ChartingState());
	}

	function openCharacterEditor()
	{
		canResync = false;
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		paused = true;

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if(vocals != null)
			vocals.pause();
		if(opponentVocals != null)
			opponentVocals.pause();

		#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
		MusicBeatState.switchState(new CharacterEditorState(SONG.player2));
	}

	public var isDead:Bool = false; //Don't mess with this on Lua!!!
	public var gameOverTimer:FlxTimer;
	function doDeathCheck(?skipHealthCheck:Bool = false) {
		if (((skipHealthCheck && instakillOnMiss) || health <= 0) && !practiceMode && !isDead && gameOverTimer == null)
		{
			var ret:Dynamic = callOnScripts('onGameOver', null, true);
			if(ret != LuaUtils.Function_Stop)
			{
				FlxG.animationTimeScale = 1;
				boyfriend.stunned = true;
				deathCounter++;

				paused = true;
				canResync = false;
				canPause = false;
				#if VIDEOS_ALLOWED
				if(videoCutscene != null)
				{
					videoCutscene.destroy();
					videoCutscene = null;
				}
				#end

				persistentUpdate = false;
				persistentDraw = false;
				FlxTimer.globalManager.clear();
				FlxTween.globalManager.clear();
				FlxG.camera.setFilters([]);

				if(GameOverSubstate.deathDelay > 0)
				{
					gameOverTimer = new FlxTimer().start(GameOverSubstate.deathDelay, function(_)
					{
						vocals.stop();
						opponentVocals.stop();
						FlxG.sound.music.stop();
						openSubState(makeGameOverSubstate());
						gameOverTimer = null;
					});
				}
				else
				{
					vocals.stop();
					opponentVocals.stop();
					FlxG.sound.music.stop();
					openSubState(makeGameOverSubstate());
				}

				// MusicBeatState.switchState(new GameOverState(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));

				#if DISCORD_ALLOWED
				// Game Over doesn't get his its variable because it's only used here
				if(autoUpdateRPC) DiscordClient.changePresence("Game Over - " + detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
				#end
				isDead = true;
				return true;
			}
		}
		return false;
	}

	public function checkEventNote() {
		while(eventNotes.length > 0) {
			var leStrumTime:Float = eventNotes[0].strumTime;
			if(Conductor.songPosition < leStrumTime) {
				return;
			}

			var value1:String = '';
			if(eventNotes[0].value1 != null)
				value1 = eventNotes[0].value1;

			var value2:String = '';
			if(eventNotes[0].value2 != null)
				value2 = eventNotes[0].value2;

			triggerEvent(eventNotes[0].event, value1, value2, leStrumTime);
			eventNotes.shift();
		}
	}

	public function triggerEvent(eventName:String, value1:String, value2:String, strumTime:Float) {
		eventName = normalizeEventName(eventName);

		//Fever mode's four chart events are handled in one place, so the switch below stays short.
		if (backend.Fever.handleEvent(eventName, value1, value2)) return;
		var flValue1:Null<Float> = Std.parseFloat(value1);
		var flValue2:Null<Float> = Std.parseFloat(value2);
		if(Math.isNaN(flValue1)) flValue1 = null;
		if(Math.isNaN(flValue2)) flValue2 = null;

					switch(eventName) {
			case 'Censor':
				// Swear-censored singing: while on, characters that ship `singX-censor`
				// poses use them. Charts toggle it with a `Censor` event (value1 off/on).
				var censorOn:Bool = true;
				if(value1 != null) {
					var censorValue:String = value1.trim().toLowerCase();
					if(censorValue == 'off' || censorValue == 'false' || censorValue == '0') censorOn = false;
				}
				setCensorAnims(censorOn);

			case 'Hey!':
				var value:Int = 2;
				switch(value1.toLowerCase().trim()) {
					case 'bf' | 'boyfriend' | '0':
						value = 0;
					case 'gf' | 'girlfriend' | '1':
						value = 1;
				}

				if(flValue2 == null || flValue2 <= 0) flValue2 = 0.6;

				if(value != 0) {
					if(dad.curCharacter.startsWith('gf')) { //Tutorial GF is actually Dad! The GF is an imposter!! ding ding ding ding ding ding ding, dindinding, end my suffering
						dad.playAnim('cheer', true);
						dad.specialAnim = true;
						dad.heyTimer = flValue2;
					} else if (gf != null) {
						gf.playAnim('cheer', true);
						gf.specialAnim = true;
						gf.heyTimer = flValue2;
					}
				}
				if(value != 1) {
					boyfriend.playAnim('hey', true);
					boyfriend.specialAnim = true;
					boyfriend.heyTimer = flValue2;
				}

			case 'Set GF Speed':
				if(flValue1 == null || flValue1 < 1) flValue1 = 1;
				gfSpeed = Math.round(flValue1);

			case 'Add Camera Zoom':
				// The old limit of 1.35 assumed a stage zoom near 1. Use the stage's own zoom
				// instead, or a 0.5 zoom stage would zoom in far past its framing.
				if(Motion.zooms() && FlxG.camera.zoom < cameraGameZoomCap()) {
					if(flValue1 == null) flValue1 = 0.015;
					if(flValue2 == null) flValue2 = 0.03;

					FlxG.camera.zoom = Math.min(FlxG.camera.zoom + flValue1, cameraGameZoomCap());
					camHUD.zoom += flValue2;
				}

			case 'Camera Functions':
				// V1 names the setting, V2 gives the value.
				switch ((value1 == null) ? '' : value1.toLowerCase().trim())
				{
					case 'camera follow style' | 'follow style' | 'camfollowstyle':
						cameraFollowStyle(value2);
				}

			case 'Camera Event':
				// V1 names the action, V2 holds its comma separated values.
				var cameraArgs:Array<String> = (value2 == null) ? [] : value2.split(',');
				switch ((value1 == null) ? '' : value1.toLowerCase().trim())
				{
					case 'focus camera moviment' | 'focus camera movement':
						focusCameraMoviment(cameraArg(cameraArgs, 0, 'dad'), cameraArg(cameraArgs, 1, 'CLASSIC'),
							cameraArgFloat(cameraArgs, 2, 0), cameraArgFloat(cameraArgs, 3, 0),
							cameraArg(cameraArgs, 4, 'linear'), cameraArg(cameraArgs, 5, ''), cameraArgFloat(cameraArgs, 6, 4));
					case 'focus camera position':
						focusCameraPosition(cameraArgFloat(cameraArgs, 0, 0), cameraArgFloat(cameraArgs, 1, 0),
							cameraArg(cameraArgs, 2, 'CLASSIC'), cameraArgBool(cameraArgs, 3, false),
							cameraArg(cameraArgs, 4, 'linear'), cameraArg(cameraArgs, 5, ''), cameraArgFloat(cameraArgs, 6, 4));
					case 'add camera zoom':
						addCameraZoom(cameraArgFloat(cameraArgs, 0, 0.015), cameraArg(cameraArgs, 1, 'both'));
					case 'camera bop':
						cameraBop(cameraArgFloat(cameraArgs, 0, -1));
					case 'camera modulo change':
						cameraModuloChange(cameraArgFloat(cameraArgs, 0, 4), cameraArgFloat(cameraArgs, 1, 1),
							cameraArg(cameraArgs, 2, 'BEAT'), cameraArgFloat(cameraArgs, 3, 0));
					case 'camera flash':
						onCameraFlash(cameraArg(cameraArgs, 4, 'camGame'), cameraArg(cameraArgs, 1, 'FFFFFF'),
							cameraArgFloat(cameraArgs, 2, 1), cameraArgFloat(cameraArgs, 3, 1),
							cameraArgBool(cameraArgs, 5, false), cameraArgBool(cameraArgs, 0, false));
					case 'camera fade':
						onCameraFade(cameraArg(cameraArgs, 3, 'camGame'), cameraArg(cameraArgs, 0, '000000'),
							cameraArgFloat(cameraArgs, 1, 1), cameraArgFloat(cameraArgs, 2, 1), cameraArgBool(cameraArgs, 4, false));
					case 'set camera zoom':
						setCameraZoom(cameraArgFloat(cameraArgs, 0, 1), cameraArg(cameraArgs, 1, 'camGame'),
							cameraArg(cameraArgs, 2, 'INSTANT'), cameraArgFloat(cameraArgs, 3, 0),
							cameraArg(cameraArgs, 4, 'linear'), cameraArg(cameraArgs, 5, ''),
							cameraArg(cameraArgs, 6, 'DIRECT'), cameraArgBool(cameraArgs, 7, false));
				}

			case 'Play Animation':
				//trace('Anim to play: ' + value1);
				var char:Character = dad;
				switch(value2.toLowerCase().trim()) {
					case 'bf' | 'boyfriend':
						char = boyfriend;
					case 'gf' | 'girlfriend':
						char = gf;
					default:
						if(flValue2 == null) flValue2 = 0;
						switch(Math.round(flValue2)) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					//Some events target a slot a stage has swapped out (Stress swaps the opponent
					//mid-song), so play on whichever character actually owns the animation.
					if(!char.hasAnimation(value1))
					{
						if(boyfriend.hasAnimation(value1)) char = boyfriend;
						else if(dad.hasAnimation(value1)) char = dad;
						else if(gf.hasAnimation(value1)) char = gf;
					}

					if(char.hasAnimation(value1))
					{
						char.playAnim(value1, true);
						char.specialAnim = true;
					}
					else FlxG.log.warn('Play Animation: ${char.curCharacter} has no "$value1" animation');
				}

			case 'Camera Follow Pos':
				if(camFollow != null)
				{
					if(flValue1 != null || flValue2 != null)
					{
						if(flValue1 == null) flValue1 = 0;
						if(flValue2 == null) flValue2 = 0;
						focusCameraPosition(flValue1, flValue2, 'CLASSIC', false);
					}
					else cameraFollowStyle('auto');
				}

			case 'Alt Idle Animation':
				var char:Character = dad;
				switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						char = gf;
					case 'boyfriend' | 'bf':
						char = boyfriend;
					default:
						var val:Int = Std.parseInt(value1);
						if(Math.isNaN(val)) val = 0;

						switch(val) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					char.idleSuffix = value2;
					char.recalculateDanceIdle();
				}

			case 'Screen Shake':
				var valuesArray:Array<String> = [value1, value2];
				var targetsArray:Array<FlxCamera> = [camGame, camHUD];
				for (i in 0...targetsArray.length) {
					var split:Array<String> = valuesArray[i].split(',');
					var duration:Float = 0;
					var intensity:Float = 0;
					if(split[0] != null) duration = Std.parseFloat(split[0].trim());
					if(split[1] != null) intensity = Std.parseFloat(split[1].trim());
					if(Math.isNaN(duration)) duration = 0;
					if(Math.isNaN(intensity)) intensity = 0;

					if(duration > 0 && intensity != 0 && Motion.shake()) {
						targetsArray[i].shake(intensity, duration);
					}
				}


			case 'Change Character':
				var charType:Int = 0;
				switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						charType = 2;
					case 'dad' | 'opponent':
						charType = 1;
					default:
						charType = Std.parseInt(value1);
						if(Math.isNaN(charType)) charType = 0;
				}

				switch(charType) {
					case 0:
						if(boyfriend.curCharacter != value2) {
							if(!boyfriendMap.exists(value2)) {
								addCharacterToList(value2, charType);
							}

							var lastAlpha:Float = boyfriend.alpha;
							var lastBoyfriend:Character = boyfriend;
							boyfriend.alpha = 0.00001;
							boyfriend = boyfriendMap.get(value2);
							boyfriend.alpha = lastAlpha;
							boyfriend.censorAnims = censorAnims;
							swapOutCharacter(lastBoyfriend, boyfriend);
							iconP1.changeIcon(boyfriend.healthIcon);
						}
						setOnScripts('boyfriendName', boyfriend.curCharacter);

					case 1:
						if(dad.curCharacter != value2) {
							if(!dadMap.exists(value2)) {
								addCharacterToList(value2, charType);
							}

							var wasGf:Bool = dad.curCharacter.startsWith('gf-') || dad.curCharacter == 'gf';
							var lastAlpha:Float = dad.alpha;
							var lastDad:Character = dad;
							dad.alpha = 0.00001;
							dad = dadMap.get(value2);
							if(!dad.curCharacter.startsWith('gf-') && dad.curCharacter != 'gf') {
								if(wasGf && gf != null) {
									gf.visible = true;
								}
							} else if(gf != null) {
								gf.visible = false;
							}
							dad.alpha = lastAlpha;
							dad.censorAnims = censorAnims;
							swapOutCharacter(lastDad, dad);
							iconP2.changeIcon(dad.healthIcon);
						}
						setOnScripts('dadName', dad.curCharacter);

					case 2:
						if(gf != null)
						{
							if(gf.curCharacter != value2)
							{
								if(!gfMap.exists(value2)) {
									addCharacterToList(value2, charType);
								}

								var lastAlpha:Float = gf.alpha;
								var lastGf:Character = gf;
								gf.alpha = 0.00001;
								gf = gfMap.get(value2);
								gf.alpha = lastAlpha;
								gf.censorAnims = censorAnims;
								swapOutCharacter(lastGf, gf);
							}
							setOnScripts('gfName', gf.curCharacter);
						}
				}
				reloadHealthBarColors();

			case 'Change Scroll Speed':
				if (songSpeedType != "constant")
				{
					if(flValue1 == null) flValue1 = 1;
					if(flValue2 == null) flValue2 = 0;

					var newValue:Float = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed') * flValue1;
					if(flValue2 <= 0)
						songSpeed = newValue;
					else
						songSpeedTween = FlxTween.tween(this, {songSpeed: newValue}, flValue2 / playbackRate, {ease: FlxEase.linear, onComplete:
							function (twn:FlxTween)
							{
								songSpeedTween = null;
							}
						});
				}

			case 'Set Property':
				try
				{
					var trueValue:Dynamic = value2.trim();
					if (trueValue == 'true' || trueValue == 'false') trueValue = trueValue == 'true';
					else if (flValue2 != null) trueValue = flValue2;
					else trueValue = value2;

					var split:Array<String> = value1.split('.');
					if(split.length > 1) {
						LuaUtils.setVarInArray(LuaUtils.getPropertyLoop(split), split[split.length-1], trueValue);
					} else {
						LuaUtils.setVarInArray(this, value1, trueValue);
					}
				}
				catch(e:Dynamic)
				{
					var len:Int = e.message.indexOf('\n') + 1;
					if(len <= 0) len = e.message.length;
					#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
					addTextToDebug('ERROR ("Set Property" Event) - ' + e.message.substr(0, len), FlxColor.RED);
					#else
					FlxG.log.warn('ERROR ("Set Property" Event) - ' + e.message.substr(0, len));
					#end
				}

			case 'Play Sound':
				if(flValue2 == null) flValue2 = 1;
				FlxG.sound.play(Paths.sound(value1), flValue2);
		}

		stagesFunc(function(stage:BaseStage) stage.eventCalled(eventName, value1, value2, flValue1, flValue2, strumTime));
		callOnScripts('onEvent', [eventName, value1, value2, strumTime]);
	}

	/**
	 * Charts converted from V-Slice kept some event names in another casing (`ZOOM_CAMERA`,
	 * `SET_CAMERA_BOP`), and a couple of old typos. Every handler is case sensitive, so the
	 * names are folded to their canonical spelling before anything sees them.
	 */
	static function normalizeEventName(eventName:String):String
	{
		if(eventName == null) return '';

		switch(eventName.trim().toLowerCase())
		{
			case 'zoom_camera': return 'Zoom Camera';
			case 'target_camera': return 'Target Camera';
			case 'set_camera_bop' | 'setcamerabop' | 'set camera bop': return 'Set Camera Bopping';
			case 'trgger bg ghouls': return 'Trigger BG Ghouls';
			case 'camera follow pos': return 'Camera Follow Pos';
			case 'play animation': return 'Play Animation';
			case 'change character': return 'Change Character';
			case 'censor': return 'Censor';
			case 'add camera zoom': return 'Add Camera Zoom';
		}
		return eventName;
	}

	public function moveCameraSection(?sec:Null<Int>):Void {
		if(sec == null) sec = curSection;
		if(sec < 0) sec = 0;

		if(SONG.notes[sec] == null) return;

		// A focus event or a held position owns the camera until it goes back to 'auto'.
		if(camFollowStyle != 'auto' || isCameraOnForcedPos) return;

		if (gf != null && SONG.notes[sec].gfSection)
		{
			cameraFocus = 'gf';
			moveCameraToGirlfriend();
			callOnScripts('onMoveCamera', ['gf']);
			return;
		}

		var isDad:Bool = (SONG.notes[sec].mustHitSection != true);
		cameraFocus = isDad ? 'dad' : 'boyfriend';
		moveCamera(isDad);
		callOnScripts('onMoveCamera', [cameraFocus]);
	}
	
	public function moveCameraToGirlfriend()
	{
		if(gf == null) return;
		var camPos:Array<Float> = getCameraPos('gf');
		camFollow.setPosition(camPos[0], camPos[1]);
		tweenCamIn();
	}

	var cameraTwn:FlxTween;
	public function moveCamera(isDad:Bool)
	{
		cameraFocus = isDad ? 'dad' : 'boyfriend';
		if(isDad)
		{
			if(dad == null) return;
			var camPos:Array<Float> = getCameraPos('dad');
			camFollow.setPosition(camPos[0], camPos[1]);
			tweenCamIn();
		}
		else
		{
			if(boyfriend == null) return;
			var camPos:Array<Float> = getCameraPos('boyfriend');
			camFollow.setPosition(camPos[0], camPos[1]);

			if (songName == 'tutorial' && Motion.zooms() && cameraTwn == null && FlxG.camera.zoom != 1)
			{
				cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
					function (twn:FlxTween)
					{
						cameraTwn = null;
					}
				});
			}
		}
	}

	public function tweenCamIn() {
		if (songName == 'tutorial' && Motion.zooms() && cameraTwn == null && FlxG.camera.zoom != 1.3) {
			cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1.3}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
				function (twn:FlxTween) {
					cameraTwn = null;
				}
			});
		}
	}

	// =====================================================================
	// CUSTOM CAMERA SYSTEM
	// =====================================================================
	// One place for the follow style, the character camera points, the
	// movement that sing animations add, the camera angle and the zoom bop.
	// Scripts reach these fields and functions by name, so keep the names.

	/** Follow point of a character, with the stage and extra offsets included. */
	public function getCameraPos(char:String):Array<Float>
	{
		var out:Array<Float> = [0.0, 0.0];
		fillCameraPos(char, out);
		return out;
	}

	function fillCameraPos(char:String, out:Array<Float>):Bool
	{
		var who:String = (char == null) ? 'dad' : char.toLowerCase().trim();
		switch (who)
		{
			case 'gf' | 'girlfriend' | '2':
				if (gf == null) return false;
				var gfCam:Array<Float> = gf.getCameraPosition();
				out[0] = gf.getMidpoint().x + gfCam[0] + girlfriendCameraOffset[0] + girlfriendCameraExtraOff[0];
				out[1] = gf.getMidpoint().y + gfCam[1] + girlfriendCameraOffset[1] + girlfriendCameraExtraOff[1];
			case 'bf' | 'boyfriend' | 'player' | '0':
				if (boyfriend == null) return false;
				var bfCam:Array<Float> = boyfriend.getCameraPosition();
				out[0] = boyfriend.getMidpoint().x - 100 - bfCam[0] + boyfriendCameraOffset[0] + boyfriendCameraExtraOff[0];
				out[1] = boyfriend.getMidpoint().y - 100 + bfCam[1] + boyfriendCameraOffset[1] + boyfriendCameraExtraOff[1];
			default:
				if (dad == null) return false;
				var dadCam:Array<Float> = dad.getCameraPosition();
				out[0] = dad.getMidpoint().x + 150 + dadCam[0] + opponentCameraOffset[0] + opponentCameraExtraOff[0];
				out[1] = dad.getMidpoint().y - 100 + dadCam[1] + opponentCameraOffset[1] + opponentCameraExtraOff[1];
		}
		return true;
	}

	/** Per frame work: character points, sing movement, zoom recovery and angle. */
	function updateCameraSystem(elapsed:Float):Void
	{
		if (camGame == null || camFollow == null) return;

		if (dad != null) fillCameraPos('dad', charCamPos.dadCam);
		if (gf != null) fillCameraPos('gf', charCamPos.gfCam);
		if (boyfriend != null) fillCameraPos('boyfriend', charCamPos.boyfriendCam);

		updateCamMove();

		// The bop adds zoom, this pulls it back to the base every frame.
		if (camZooming)
		{
			var zoomBase:Float = defaultCamZoom * stageZoomFill() * gameZoomDefault() * camZoomingVars.gameZoom.mult + camZoomingVars.zoomOffset;
			var hudBase:Float = hudZoomDefault() * camZoomingVars.hudZoom.mult;

			if (Motion.reduced() || camZoomingVars.zoomDisabled || !camZoomingVars.zooming)
			{
				camGame.zoom = zoomBase;
				if (camHUD != null) camHUD.zoom = hudBase;
			}
			else
			{
				var recover:Float = Math.max(camZoomingVars.zoomDecay, 0) * (cameraVars.lerp.zoom / 0.05);
				var step:Float = Math.exp(-elapsed * 3.125 * recover * playbackRate);
				camGame.zoom = FlxMath.lerp(zoomBase, camGame.zoom, step);
				if (camHUD != null) camHUD.zoom = FlxMath.lerp(hudBase, camHUD.zoom, step);
			}
		}

		// The angle leans with left and right notes, events set the base angle.
		var targetAngle:Float = defaultAngleCam + (camMove.isAngleEnabled ? camAngleOffset : 0);
		if (camAngleLerp && !Motion.reduced())
			camGame.angle = FlxMath.lerp(camGame.angle, targetAngle, 1 - Math.exp(-elapsed * 8));
		else camGame.angle = targetAngle;
	}

	/** Reads the focused character's animation and writes camMove.pos and camAngleOffset. */
	function updateCamMove():Void
	{
		var pos:Dynamic = camMove.pos;
		var angle:Float = 0;
		var moving:Bool = camMove.isEnabled && !Motion.reduced() && cameraFocus != null && cameraFocus.length > 0;

		if (moving)
		{
			var focus:Character = dad;
			switch (cameraFocus)
			{
				case 'gf' | 'girlfriend': focus = gf;
				case 'boyfriend' | 'bf' | 'player': focus = boyfriend;
			}

			if (focus != null)
			{
				var anim:String = focus.getAnimationName();
				if (anim == null) anim = '';

				var amount:Float = camMove.amount * camMove.mult;
				if (anim.startsWith('singLEFT'))
				{
					pos.x = -amount;
					angle = -camMove.angle * camMove.mult;
				}
				else if (anim.startsWith('singRIGHT'))
				{
					pos.x = amount;
					angle = camMove.angle * camMove.mult;
				}
				else if (anim.startsWith('singUP')) pos.y = -amount;
				else if (anim.startsWith('singDOWN')) pos.y = amount;
				else
				{
					pos.x = 0;
					pos.y = 0;
				}
			}
			else
			{
				pos.x = 0;
				pos.y = 0;
			}
		}
		else
		{
			pos.x = 0;
			pos.y = 0;
		}

		// Keep the shift inside a small part of the view, so the stage framing stays put.
		if (cameraVars.maxMove > 0 && camGame.zoom > 0)
		{
			var limitX:Float = (FlxG.width / camGame.zoom) * cameraVars.maxMove;
			var limitY:Float = (FlxG.height / camGame.zoom) * cameraVars.maxMove;
			pos.x = Math.max(-limitX, Math.min(limitX, pos.x));
			pos.y = Math.max(-limitY, Math.min(limitY, pos.y));
		}

		camAngleOffset = angle;
		// The camera adds this after its follow maths, so stage tweens on camFollow still win.
		if (Std.isOfType(camGame, backend.PsychCamera))
			cast(camGame, backend.PsychCamera).followOffset.set(pos.x, pos.y);
	}

	/** `auto` hands the camera back to the chart sections. */
	public function cameraFollowStyle(style:String):Void
	{
		if (camFollow == null) return;

		camFollowStyle = (style == null || style.length < 1) ? 'auto' : style.toLowerCase().trim();
		if (camFollowStyle == 'auto')
		{
			isCameraOnForcedPos = false;
			if (camPosTween != null)
			{
				camPosTween.cancel();
				camPosTween = null;
			}
			moveCameraSection();
		}
		else isCameraOnForcedPos = true;
	}

	/** Puts the camera on a character, with an extra offset in pixels. */
	public function focusCameraMoviment(char:String = 'dad', mode:String = 'CLASSIC', xOffset:Float = 0, yOffset:Float = 0,
		ease:String = 'linear', easeType:String = '', tweenSteps:Float = 4):Void
	{
		var who:String = (char == null || char.length < 1) ? 'dad' : char.toLowerCase().trim();
		var pos:Array<Float> = [0.0, 0.0];
		if (!fillCameraPos(who, pos)) return;

		focusCameraPosition(pos[0] + xOffset, pos[1] + yOffset, mode, false, ease, easeType, tweenSteps, who);
	}

	/** Puts the camera on a point. `mode` is CLASSIC, INSTANT or TWEEN. */
	public function focusCameraPosition(x:Float = 0, y:Float = 0, mode:String = 'CLASSIC', isOffset:Bool = false,
		ease:String = 'linear', easeType:String = '', tweenSteps:Float = 4, ?focus:String = null):Void
	{
		if (camFollow == null) return;

		var how:String = (mode == null || mode.length < 1) ? 'CLASSIC' : mode.toUpperCase().trim();
		var targetX:Float = isOffset ? camFollow.x + x : x;
		var targetY:Float = isOffset ? camFollow.y + y : y;

		if (camPosTween != null)
		{
			camPosTween.cancel();
			camPosTween = null;
		}

		isCameraOnForcedPos = true;
		cameraFocus = (focus == null) ? '' : focus;

		switch (how)
		{
			case 'TWEEN':
				camFollowStyle = 'focusPositionTweenEvent';
				var duration:Float = (Conductor.stepCrochet / 1000) * Math.max(tweenSteps, 0) / Math.max(playbackRate, 0.01);
				var easeFn:Float->Float = cameraEase(ease, easeType);
				camPosTween = FlxTween.tween(camFollow, {x: targetX, y: targetY}, duration, {
					ease: easeFn,
					onComplete: function(_) {
						camPosTween = null;
					}
				});
			default:
				camFollowStyle = 'focusPositionEvent';
				camFollow.setPosition(targetX, targetY);
				if (how == 'INSTANT' && FlxG.camera != null) FlxG.camera.snapToTarget();
		}
	}

	/** Jumps the camera to a point. `lockPosition` keeps it there. */
	public function snapCamToPos(x:Float = 0, y:Float = 0, lockPosition:Bool = false):Void
	{
		if (camFollow == null) return;

		camFollow.setPosition(x, y);
		if (FlxG.camera != null) FlxG.camera.snapToTarget();

		if (lockPosition)
		{
			camFollowStyle = 'frozen';
			isCameraOnForcedPos = true;
			cameraFocus = '';
		}
	}

	/** One zoom pulse. No value uses the game and HUD amounts from camZoomingVars. */
	public function cameraBop(?value:Float = -1):Void
	{
		if (value == null || value < 0) applyBop(camZoomingVars.gameZoom.bop, camZoomingVars.hudZoom.bop);
		else applyBop(value, value);
	}

	inline function applyBop(gameAdd:Float, hudAdd:Float):Void
	{
		if (camGame == null || camHUD == null) return;
		if (camZoomingVars.zoomDisabled || !camZoomingVars.booping || !Motion.zooms()) return;

		var strength:Float = camZoomingVars.zoomStrength * camZoomingVars.zoomMult;
		var gameAmount:Float = gameAdd * strength * camZoomingVars.gameZoom.mult;
		var cap:Float = cameraGameZoomCap();

		// A zoom a stage or a script set stays as it is: only add under the cap.
		if (gameAmount > 0)
		{
			if (camGame.zoom < cap) camGame.zoom = Math.min(camGame.zoom + gameAmount, cap);
		}
		else camGame.zoom += gameAmount;

		camHUD.zoom += hudAdd * strength * camZoomingVars.hudZoom.mult;
		if (camZoomingVars.maxZoom > 0) camHUD.zoom = Math.min(camHUD.zoom, camZoomingVars.maxZoom);
	}

	/**
	 * Highest zoom the bop and the zoom events may add. The stage was framed for its
	 * default zoom, so a bop that kept adding would crop the shot more and more.
	 */
	public function cameraGameZoomCap():Float
	{
		var base:Float = defaultCamZoom * stageZoomFill() * gameZoomDefault() * camZoomingVars.gameZoom.mult + camZoomingVars.zoomOffset;
		var margin:Float = (cameraVars.maxZoomIn > 0) ? cameraVars.maxZoomIn : 1;
		var cap:Float = base * margin;

		if (camZoomingVars.maxZoom > 0 && camZoomingVars.maxZoom < cap) cap = camZoomingVars.maxZoom;
		return cap;
	}

	/** Runs the automatic bop when the song reaches the configured STEP, BEAT or SECTION. */
	function cameraBopCheck():Void
	{
		if (!camZooming || camZoomingVars.zoomDisabled || !camZoomingVars.booping || !camZoomingVars.zooming || !Motion.zooms()) return;

		var every:String = (camZoomingVars.zoomEvery == null) ? 'BEAT' : camZoomingVars.zoomEvery.toUpperCase().trim();
		var interval:Int = Math.round(camZoomingVars.zoomInterval);
		if (interval < 1) interval = 1;

		var due:Bool = switch (every)
		{
			case 'STEP': curStep % interval == 0;
			case 'SECTION': curSection % interval == 0;
			default: curBeat % interval == 0;
		};

		if (due) applyBop(camZoomingVars.gameZoom.bop, camZoomingVars.hudZoom.bop);
	}

	/** Adds zoom on top of the current zoom. Target: both, camGame or camHUD. */
	public function addCameraZoom(value:Float = 0.015, target:String = 'both'):Void
	{
		if (camGame == null || camHUD == null || !Motion.zooms()) return;

		var which:String = (target == null) ? 'both' : target.toLowerCase().trim();
		if (which == 'both' || which == 'camgame' || which == 'game' || which == 'camera')
		{
			var cap:Float = cameraGameZoomCap();
			if (value > 0)
			{
				if (camGame.zoom < cap) camGame.zoom = Math.min(camGame.zoom + value, cap);
			}
			else camGame.zoom += value;
		}
		if (which == 'both' || which == 'camhud' || which == 'hud' || which == 'ui') camHUD.zoom += value;
	}

	/**
	 * Sets the zoom the camera returns to. `base` is DIRECT, DEFAULT, STAGE or CURRENT;
	 * `relative` adds the value to the current zoom instead of replacing it.
	 */
	public function setCameraZoom(zoom:Float = 1, target:String = 'camGame', mode:String = 'INSTANT', duration:Float = 0,
		ease:String = 'linear', easeType:String = '', base:String = 'DIRECT', relative:Bool = false):Void
	{
		var which:String = (target == null) ? 'camgame' : target.toLowerCase().trim();
		var baseMode:String = (base == null) ? 'DIRECT' : base.toUpperCase().trim();
		var how:String = (mode == null) ? 'INSTANT' : mode.toUpperCase().trim();

		if (which == 'both' || which == 'camgame' || which == 'game' || which == 'camera')
		{
			var from:Float = switch (baseMode)
			{
				case 'DEFAULT': defaultStageZoom * gameZoomDefault();
				case 'STAGE': defaultStageZoom;
				case 'CURRENT': (camGame == null) ? defaultCamZoom : camGame.zoom;
				default: 1;
			}
			setZoomField(this, 'defaultCamZoom', relative ? defaultCamZoom + zoom : from * zoom, how, duration, ease, easeType);
		}

		if (which == 'both' || which == 'camhud' || which == 'hud' || which == 'ui')
		{
			var hud:Float = hudZoomDefault();
			var from:Float = switch (baseMode)
			{
				case 'DEFAULT' | 'STAGE': hudZoomDefault();
				case 'CURRENT': (camHUD == null) ? hud : camHUD.zoom;
				default: 1;
			}
			setZoomField(camZoomingVars.hudZoom, 'default', relative ? hud + zoom : from * zoom, how, duration, ease, easeType);
		}
	}

	/** Sets the zoom the camera returns to, for `game` or `hud`. */
	public function defaultZoom(tag:String = 'game', value:Float = 1, mode:String = 'INSTANT', duration:Float = 0):Void
	{
		setCameraZoom(value, tag, mode, duration, 'linear', '', 'DIRECT', false);
	}

	/** Adds to the zoom the camera returns to, for `game` or `hud`. */
	public function addZoom(tag:String = 'game', value:Float = 0.1, mode:String = 'INSTANT', duration:Float = 0):Void
	{
		var which:String = (tag == null) ? 'game' : tag.toLowerCase().trim();
		var how:String = (mode == null) ? 'INSTANT' : mode.toUpperCase().trim();

		if (which == 'both' || which == 'game' || which == 'camgame' || which == 'camera')
			setZoomField(this, 'defaultCamZoom', defaultCamZoom + value, how, duration, 'linear', '');
		if (which == 'both' || which == 'hud' || which == 'camhud' || which == 'ui')
			setZoomField(camZoomingVars.hudZoom, 'default', hudZoomDefault() + value, how, duration, 'linear', '');
	}

	function setZoomField(obj:Dynamic, field:String, value:Float, how:String, duration:Float = 0, ease:String = 'linear', easeType:String = ''):Void
	{
		if (camZoomTween != null && camZoomTweenObj == obj && camZoomTweenField == field)
		{
			camZoomTween.cancel();
			camZoomTween = null;
		}

		if (how == 'TWEEN' && duration > 0 && !Motion.reduced())
		{
			var props:Dynamic = {};
			Reflect.setField(props, field, value);
			camZoomTweenObj = obj;
			camZoomTweenField = field;
			camZoomTween = FlxTween.tween(obj, props, duration, {
				ease: cameraEase(ease, easeType),
				onComplete: function(_) {
					camZoomTween = null;
				}
			});
		}
		else Reflect.setField(obj, field, value);
	}

	/** Changes a zoom setting by its display name, as the old wiki lists them. */
	public function cameraProperty(prop:String, value:Dynamic):Void
	{
		var name:String = (prop == null) ? '' : prop.toLowerCase().trim();
		var number:Float = Math.isNaN(Std.parseFloat(Std.string(value))) ? 0 : Std.parseFloat(Std.string(value));
		var flag:Bool = (value == true) || Std.string(value).toLowerCase() == 'true';

		switch (name)
		{
			case 'camera speed': cameraVars.speed = number;
			case 'camera zooming': camZooming = flag;
			case 'camera zooming mult': camZoomingVars.zoomMult = number;
			case 'camera zooming decay': camZoomingVars.zoomDecay = number;
			case 'camera zooming interval': camZoomingVars.zoomInterval = number;
			case 'camera zooming strength': camZoomingVars.zoomStrength = number;
			case 'camera zooming every': camZoomingVars.zoomEvery = Std.string(value).toUpperCase().trim();
			case 'camera zooming offset': camZoomingVars.zoomOffset = number;
			case 'camera booping': camZoomingVars.booping = flag;
			case 'camera game zoom mult': camZoomingVars.gameZoom.mult = number;
			case 'camera hud zoom mult': camZoomingVars.hudZoom.mult = number;
			case 'camera game zoom': setZoomField(camZoomingVars.gameZoom, 'default', number, 'INSTANT');
			case 'camera hud zoom': setZoomField(camZoomingVars.hudZoom, 'default', number, 'INSTANT');
			case 'max zoom': camZoomingVars.maxZoom = number;
			case 'zoom disabled': camZoomingVars.zoomDisabled = flag;
		}
	}

	/** Changes when and how hard the automatic bop plays. */
	public function cameraModuloChange(interval:Float = 4, strength:Float = 1, every:String = 'BEAT', offset:Float = 0):Void
	{
		camZoomingVars.zoomInterval = interval;
		camZoomingVars.zoomStrength = strength;
		camZoomingVars.zoomEvery = (every == null) ? 'BEAT' : every.toUpperCase().trim();
		camZoomingVars.zoomOffset = offset;
	}

	public function onCameraFlash(cam:String = 'camGame', colorHex:String = 'FFFFFF', alpha:Float = 1, timeStep:Float = 1,
		forced:Bool = false, isReversed:Bool = false):Void
	{
		var target:FlxCamera = cameraFromName(cam);
		if (target == null) return;
		target.flash(cameraColor(colorHex), timeStep, null, forced);
	}

	public function onCameraFade(cam:String = 'camGame', colorHex:String = '000000', alpha:Float = 1, timeStep:Float = 1,
		fadeInOrOut:Bool = false):Void
	{
		var target:FlxCamera = cameraFromName(cam);
		if (target == null) return;
		target.fade(cameraColor(colorHex), timeStep, fadeInOrOut);
	}

	public function cameraFromName(name:String):FlxCamera
	{
		switch ((name == null) ? 'camgame' : name.toLowerCase().trim())
		{
			case 'camhud' | 'hud' | 'ui': return camHUD;
			case 'camother' | 'other': return camOther;
			default: return camGame;
		}
	}

	public function setCameraAngle(angle:Float = 0, instant:Bool = false):Void
	{
		defaultAngleCam = angle;
		if (instant && camGame != null) camGame.angle = defaultAngleCam + camAngleOffset;
	}

	public function addCameraAngle(angle:Float = 0, instant:Bool = false):Void
		setCameraAngle(defaultAngleCam + angle, instant);

	public function resetCameraAngle(instant:Bool = false):Void
		setCameraAngle(0, instant);

	public function setCameraAngleLerp(enabled:Bool = true):Void
		camAngleLerp = enabled;

	static function cameraEase(ease:String, ?easeType:String):Float->Float
	{
		var base:String = (ease == null || ease.length < 1) ? 'linear' : ease.trim();
		var variant:String = (easeType == null) ? '' : easeType.trim();
		var found:Dynamic = Reflect.field(FlxEase, base + variant);
		if (found == null) found = Reflect.field(FlxEase, base);
		return (found == null) ? FlxEase.linear : cast found;
	}

	static function cameraColor(hex:String):FlxColor
	{
		if (hex == null || hex.length < 1) return FlxColor.WHITE;

		var text:String = hex.trim();
		if (text.startsWith('0x') || text.startsWith('0X')) text = text.substr(2);
		if (!text.startsWith('#')) text = '#' + text;

		var color:Null<FlxColor> = FlxColor.fromString(text);
		return (color == null) ? FlxColor.WHITE : color;
	}

	static function cameraArg(args:Array<String>, index:Int, fallback:String):String
	{
		if (args == null || index < 0 || index >= args.length) return fallback;
		var value:String = args[index].trim();
		return (value.length < 1) ? fallback : value;
	}

	static function cameraArgFloat(args:Array<String>, index:Int, fallback:Float):Float
	{
		var text:String = cameraArg(args, index, '');
		if (text.length < 1) return fallback;
		var value:Float = Std.parseFloat(text);
		return Math.isNaN(value) ? fallback : value;
	}

	static function cameraArgBool(args:Array<String>, index:Int, fallback:Bool):Bool
	{
		var text:String = cameraArg(args, index, '').toLowerCase();
		if (text == 'true' || text == '1') return true;
		if (text == 'false' || text == '0') return false;
		return fallback;
	}

	public function finishSong(?ignoreNoteOffset:Bool = false):Void
	{
		updateTime = false;
		FlxG.sound.music.volume = 0;

		vocals.volume = 0;
		vocals.pause();
		opponentVocals.volume = 0;
		opponentVocals.pause();

		if(ClientPrefs.data.noteOffset <= 0 || ignoreNoteOffset) {
			endCallback();
		} else {
			finishTimer = new FlxTimer().start(ClientPrefs.data.noteOffset / 1000, function(tmr:FlxTimer) {
				endCallback();
			});
		}
	}


	public var transitioning = false;
	public function endSong()
	{
		//Should kill you if you tried to cheat
		if(!startingSong)
		{
			notes.forEachAlive(function(daNote:Note)
			{
				if(daNote.strumTime < songLength - Conductor.safeZoneOffset)
					health -= 0.05 * healthLoss;
			});
			for (daNote in unspawnNotes)
			{
				if(daNote != null && daNote.strumTime < songLength - Conductor.safeZoneOffset)
					health -= 0.05 * healthLoss;
			}

			if(doDeathCheck()) {
				return false;
			}
		}

		timeBar.visible = false;
		timeTxt.visible = false;
		if(subtitles != null) subtitles.clearSubtitles();
		canPause = false;
		endingSong = true;
		camZooming = false;
		inCutscene = false;
		updateTime = false;

		deathCounter = 0;
		seenCutscene = false;

		#if ACHIEVEMENTS_ALLOWED
		var weekNoMiss:String = WeekData.getWeekFileName() + '_nomiss';
		//Sp. Collab 1 is keyed by its week name ("collab1") instead of its file name.
		if(WeekData.getWeekFileName() == 'spaghetti') weekNoMiss = 'collab1_nomiss';
		checkForAchievement([weekNoMiss, 'ur_bad', 'ur_good', 'hype', 'two_keys', 'toastie' #if BASE_GAME_FILES, 'debugger' #end]);
		#end

		var ret:Dynamic = callOnScripts('onEndSong', null, true);
		if(ret != LuaUtils.Function_Stop && !transitioning)
		{
			var playedSeconds:Float = Conductor.songPosition / 1000;
			if (playedSeconds < 0) playedSeconds = 0;
			PlayStats.addSong(Std.int(Math.max(totalPlayed - songMisses, 0)), songMisses, playedSeconds);
			PlayStats.recordRecent(Paths.formatToSongPath(SONG.song) + '|' + storyDifficulty);

			#if !switch
			var percent:Float = ratingPercent;
			if(Math.isNaN(percent)) percent = 0;
			Highscore.saveScore(Song.loadedSongName, songScore, storyDifficulty, percent);
			#end
			playbackRate = 1;

			if (chartingMode)
			{
				openChartEditor();
				return false;
			}

			continueAfterSong();
		}
		return true;
	}

	/** Story mode progression, or back to freeplay. */
	public function continueAfterSong():Void
	{
		if (isStoryMode)
		{
			campaignScore += songScore;
			campaignMisses += songMisses;

			storyPlaylist.remove(storyPlaylist[0]);

			if (storyPlaylist.length <= 0)
			{
				Mods.loadTopMod();
				FlxG.sound.playMusic(MusicBeatState.menuMusicTrack());
				#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end

				canResync = false;
				MusicBeatState.switchState(new StoryMenuState());

				// if ()
				if(!ClientPrefs.getGameplaySetting('practice') && !ClientPrefs.getGameplaySetting('botplay')) {
					StoryMenuState.weekCompleted.set(WeekData.weeksList[storyWeek], true);
					Highscore.saveWeekScore(WeekData.getWeekFileName(), campaignScore, storyDifficulty);

					FlxG.save.data.weekCompleted = StoryMenuState.weekCompleted;
					FlxG.save.flush();
				}
				changedDifficulty = false;
			}
			else
			{
				var difficulty:String = Difficulty.getFilePath();

				trace('LOADING NEXT SONG');
				trace(Paths.formatToSongPath(PlayState.storyPlaylist[0]) + difficulty);

				FlxTransitionableState.skipNextTransIn = true;
				FlxTransitionableState.skipNextTransOut = true;
				prevCamFollow = camFollow;

				Song.loadFromJson(PlayState.storyPlaylist[0] + difficulty, PlayState.storyPlaylist[0]);
				FlxG.sound.music.stop();

				canResync = false;
				LoadingState.prepareToSong();
				LoadingState.loadAndSwitchState(new PlayState(), false, false);
			}
		}
		else
		{
			trace('WENT BACK TO FREEPLAY??');
			Mods.loadTopMod();
			#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end

			canResync = false;
			MusicBeatState.switchState(new FreeplayState());
			FlxG.sound.playMusic(MusicBeatState.menuMusicTrack());
			changedDifficulty = false;
		}
		transitioning = true;
	}

	public function KillNotes() {
		while(notes.length > 0) {
			var daNote:Note = notes.members[0];
			daNote.active = false;
			daNote.visible = false;
			invalidateNote(daNote);
		}
		unspawnNotes = [];
		eventNotes = [];
	}

	public var totalPlayed:Int = 0;
	public var totalNotesHit:Float = 0.0;

	public var showCombo:Bool = false;
	public var showComboNum:Bool = true;
	public var showRating:Bool = true;

	// Stores Ratings and Combo Sprites in a group
	public var comboGroup:FlxSpriteGroup;
	// Stores HUD Objects in a Group
	public var uiGroup:FlxSpriteGroup;
	// Stores Note Objects in a Group
	public var noteGroup:FlxTypedGroup<FlxBasic>;

	private function cachePopUpScore()
	{
		var uiFolder:String = "";
		if (stageUI != "normal")
			uiFolder = uiPrefix + "UI/";

		for (rating in ratingsData)
			Paths.image(uiFolder + rating.image + uiPostfix);
		for (i in 0...10)
			Paths.image(uiFolder + 'num' + i + uiPostfix);
	}

	private function popUpScore(note:Note = null):Void
	{
		lastHitDiff = note.strumTime - Conductor.songPosition + ClientPrefs.data.ratingOffset;
		var noteDiff:Float = Math.abs(lastHitDiff);
		vocals.volume = 1;

		if (npsTxt != null)
		{
			npsHitTimes.push(Conductor.songPosition);
			var cutoff:Float = Conductor.songPosition - 1000;
			while (npsHitTimes.length > 0 && npsHitTimes[0] < cutoff)
				npsHitTimes.shift();
			currentNPS = npsHitTimes.length;
		}

		if (!ClientPrefs.data.comboStacking && comboGroup.members.length > 0)
		{
			//Splice the members out, so the group really shrinks. remove() alone
			//leaves null slots behind, and this group is iterated every frame.
			while(comboGroup.members.length > 0)
			{
				var oldSpr:FlxSprite = comboGroup.members[0];
				comboGroup.remove(oldSpr, true);
				if(oldSpr != null) oldSpr.destroy();
			}
		}

		var placement:Float = FlxG.width * 0.35;
		var rating:FlxSprite = new FlxSprite();
		var score:Int = 350;

		//tryna do MS based judgment due to popular demand
		var daRating:Rating = Conductor.judgeNote(ratingsData, noteDiff / playbackRate);

		totalNotesHit += daRating.ratingMod;
		note.ratingMod = daRating.ratingMod;
		if(!note.ratingDisabled)
		{
			daRating.hits++;
		}
		note.rating = daRating.name;
		score = daRating.score;

		// Psych Plus lets bad and worse hits break the combo; a miss still breaks it via noteMiss.
		// Project SEKAI breaks on GOOD and BAD too, but never on GREAT.
		if ((ClientPrefs.data.badShitBreakCombo || ClientPrefs.data.sekaiScoring)
			&& (daRating.name == 'bad' || daRating.name == 'shit'))
			combo = 0;

		if(daRating.noteSplash && !note.noteSplashData.disabled)
			spawnNoteSplashOnNote(note);

		if(!cpuControlled) {
			songScore += ClientPrefs.data.sekaiScoring ? Math.floor(score * sekaiComboMultiplier(combo)) : score;
			if(!note.ratingDisabled)
			{
				songHits++;
				totalPlayed++;
				if(scoreSystem != null)
				{
					scoreSystem.onHit(daRating.name, daRating.ratingMod, lastHitDiff / playbackRate, combo, false);
					//Wife3, osu!mania and V-Slice keep their own total; Psych keeps the line above.
					if(!usesBuiltInScoring()) songScore = scoreSystem.getScore();
				}
				RecalculateRating(false);
			}
		}

		var uiFolder:String = "";
		var antialias:Bool = ClientPrefs.data.antialiasing;
		if (stageUI != "normal")
		{
			uiFolder = uiPrefix + "UI/";
			antialias = !isPixelStage;
		}

		rating.loadGraphic(Paths.image(uiFolder + daRating.image + uiPostfix));
		if (ClientPrefs.data.colorRatings) rating.color = ratingTint(daRating.name);
		rating.screenCenter();
		rating.x = placement - 40;
		rating.y -= 60;
		rating.acceleration.y = 550 * playbackRate * playbackRate;
		rating.velocity.y -= FlxG.random.int(140, 175) * playbackRate;
		rating.velocity.x -= FlxG.random.int(0, 10) * playbackRate;
		rating.visible = (!ClientPrefs.data.hideHud && showRating);
		rating.x += ClientPrefs.data.comboOffset[0];
		rating.y -= ClientPrefs.data.comboOffset[1];
		rating.antialiasing = antialias;

		var comboSpr:FlxSprite = new FlxSprite().loadGraphic(Paths.image(uiFolder + 'combo' + uiPostfix));
		comboSpr.screenCenter();
		comboSpr.x = placement;
		comboSpr.acceleration.y = FlxG.random.int(200, 300) * playbackRate * playbackRate;
		comboSpr.velocity.y -= FlxG.random.int(140, 160) * playbackRate;
		comboSpr.visible = (!ClientPrefs.data.hideHud && showCombo);
		comboSpr.x += ClientPrefs.data.comboOffset[0];
		comboSpr.y -= ClientPrefs.data.comboOffset[1];
		comboSpr.antialiasing = antialias;
		comboSpr.y += 60;
		comboSpr.velocity.x += FlxG.random.int(1, 10) * playbackRate;
		comboGroup.add(rating);

		if (!PlayState.isPixelStage)
		{
			rating.setGraphicSize(Std.int(rating.width * 0.7));
			comboSpr.setGraphicSize(Std.int(comboSpr.width * 0.7));
		}
		else
		{
			rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.85));
			comboSpr.setGraphicSize(Std.int(comboSpr.width * daPixelZoom * 0.85));
		}

		comboSpr.updateHitbox();
		rating.updateHitbox();

		//Hit time rides just under the rating, moving with it
		if (ClientPrefs.data.showHitTiming && !ClientPrefs.data.hideHud)
		{
			var rounded:Int = Math.round(lastHitDiff);
			var timingSpr:FlxText = new FlxText(0, 0, 0, Language.getPhrase('hud_hit_ms', '{1}ms', [(rounded > 0 ? '+' : '') + rounded]), 20);
			timingSpr.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			timingSpr.borderSize = 1.25;
			timingSpr.antialiasing = antialias;
			timingSpr.scrollFactor.set();
			timingSpr.color = switch (daRating.name) {
				case 'sick': 0xFF66FF99;
				case 'good': 0xFF99CCFF;
				case 'bad': 0xFFFFCC66;
				default: 0xFFFF8888;
			}
			timingSpr.x = rating.x + (rating.width - timingSpr.width) * 0.5;
			timingSpr.y = rating.y + rating.height + 4;
			timingSpr.acceleration.y = rating.acceleration.y;
			timingSpr.velocity.y = rating.velocity.y;
			timingSpr.velocity.x = rating.velocity.x;
			comboGroup.add(timingSpr);
			FlxTween.tween(timingSpr, {alpha: 0}, 0.2 / playbackRate, {
				onComplete: function(tween:FlxTween)
				{
										comboGroup.remove(timingSpr, true);
					timingSpr.destroy();
				},
				startDelay: Conductor.crochet * 0.001 / playbackRate
			});
		}

		var daLoop:Int = 0;
		var xThing:Float = 0;
		if (showCombo)
			comboGroup.add(comboSpr);

		var separatedScore:String = Std.string(combo).lpad('0', 3);
		for (i in 0...separatedScore.length)
		{
			var numScore:FlxSprite = new FlxSprite().loadGraphic(Paths.image(uiFolder + 'num' + Std.parseInt(separatedScore.charAt(i)) + uiPostfix));
			numScore.screenCenter();
			numScore.x = placement + (43 * daLoop) - 90 + ClientPrefs.data.comboOffset[2];
			numScore.y += 80 - ClientPrefs.data.comboOffset[3];

			if (!PlayState.isPixelStage) numScore.setGraphicSize(Std.int(numScore.width * 0.5));
			else numScore.setGraphicSize(Std.int(numScore.width * daPixelZoom));
			numScore.updateHitbox();

			numScore.acceleration.y = FlxG.random.int(200, 300) * playbackRate * playbackRate;
			numScore.velocity.y -= FlxG.random.int(140, 160) * playbackRate;
			numScore.velocity.x = FlxG.random.float(-5, 5) * playbackRate;
			numScore.visible = !ClientPrefs.data.hideHud;
			numScore.antialiasing = antialias;

			//if (combo >= 10 || combo == 0)
			if(showComboNum)
				comboGroup.add(numScore);

			FlxTween.tween(numScore, {alpha: 0}, 0.2 / playbackRate, {
				onComplete: function(tween:FlxTween)
				{
					comboGroup.remove(numScore, true);
					numScore.destroy();
				},
				startDelay: Conductor.crochet * 0.002 / playbackRate
			});

			daLoop++;
			if(numScore.x > xThing) xThing = numScore.x;
		}
		comboSpr.x = xThing + 50;
		FlxTween.tween(rating, {alpha: 0}, 0.2 / playbackRate, {
			startDelay: Conductor.crochet * 0.001 / playbackRate
		});

		FlxTween.tween(comboSpr, {alpha: 0}, 0.2 / playbackRate, {
			onComplete: function(tween:FlxTween)
			{
				comboGroup.remove(comboSpr, true);
				comboGroup.remove(rating, true);
				comboSpr.destroy();
				rating.destroy();
			},
			startDelay: Conductor.crochet * 0.002 / playbackRate
		});
	}

	public var strumsBlocked:Array<Bool> = [];
	private function onKeyPress(event:KeyboardEvent):Void
	{

		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);

		if (!controls.controllerMode)
		{
			#if debug
			//Prevents crash specifically on debug without needing to try catch shit
			@:privateAccess if (!FlxG.keys._keyListMap.exists(eventKey)) return;
			#end

			if(FlxG.keys.checkStatus(eventKey, JUST_PRESSED)) keyPressed(key);
		}
	}

	private function keyPressed(key:Int)
	{
		if(cpuControlled || paused || inCutscene || key < 0 || key >= playerStrums.length || !generatedMusic || endingSong || boyfriend.stunned) return;

		var ret:Dynamic = callOnScripts('onKeyPressPre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		// more accurate hit time for the ratings?
		var lastTime:Float = Conductor.songPosition;
		if(Conductor.songPosition >= 0) Conductor.songPosition = FlxG.sound.music.time + Conductor.offset;

		// obtain notes that the player can hit: only the two earliest are ever read, in the
		// order sortHitNotes() would place them (normal priority first, then strum time).
		// One walk replaces copying and sorting the whole note group.
		var funnyNote:Note = null; // front note
		var doubleNote:Note = null;
		var noteMember:Array<Note> = notes.members;
		var noteCount:Int = notes.length;
		var scan:Int = 0;
		while (scan < noteCount)
		{
			var n:Note = noteMember[scan++];
			if (n == null || strumsBlocked[n.noteData] || !n.canBeHit || !n.mustPress || n.tooLate
				|| n.wasGoodHit || n.blockHit || n.isSustainNote || n.noteData != key)
				continue;

			if (funnyNote == null || sortHitNotes(n, funnyNote) < 0)
			{
				doubleNote = funnyNote;
				funnyNote = n;
			}
			else if (doubleNote == null || sortHitNotes(n, doubleNote) < 0)
				doubleNote = n;
		}

		if (funnyNote != null) {
			// if the second note has a 0ms distance (is on top of the front note), kill it
			if (doubleNote != null && Math.abs(doubleNote.strumTime - funnyNote.strumTime) < 1.0)
				invalidateNote(doubleNote);

			goodNoteHit(funnyNote);
		}
		else
		{
			if (ClientPrefs.data.ghostTapping)
				callOnScripts('onGhostTap', [key]);
			else
				noteMissPress(key);
		}

		// Needed for the  "Just the Two of Us" achievement.
		//									- Shadow Mario
		if(!keysPressed.contains(key)) keysPressed.push(key);

		//more accurate hit time for the ratings? part 2 (Now that the calculations are done, go back to the time it was before for not causing a note stutter)
		Conductor.songPosition = lastTime;

		var spr:StrumNote = playerStrums.members[key];
		if(strumsBlocked[key] != true && spr != null && spr.animation.curAnim.name != 'confirm')
		{
			spr.playAnim('pressed');
			spr.resetAnim = 0;
		}
		callOnScripts('onKeyPress', [key]);
	}

	public static function sortHitNotes(a:Note, b:Note):Int
	{
		if (a.lowPriority && !b.lowPriority)
			return 1;
		else if (!a.lowPriority && b.lowPriority)
			return -1;

		return FlxSort.byValues(FlxSort.ASCENDING, a.strumTime, b.strumTime);
	}

	private function onKeyRelease(event:KeyboardEvent):Void
	{
		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);
		if(!controls.controllerMode && key > -1) keyReleased(key);
	}

	private function keyReleased(key:Int)
	{
		if(cpuControlled || !startedCountdown || paused || key < 0 || key >= playerStrums.length) return;

		var ret:Dynamic = callOnScripts('onKeyReleasePre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		var spr:StrumNote = playerStrums.members[key];
		if(spr != null)
		{
			spr.playAnim('static');
			spr.resetAnim = 0;
		}
		callOnScripts('onKeyRelease', [key]);
	}

	public static function getKeyFromEvent(arr:Array<String>, key:FlxKey):Int
	{
		if(key != NONE)
		{
			for (i in 0...arr.length)
			{
				var note:Array<FlxKey> = Controls.instance.keyboardBinds[arr[i]];
				for (noteKey in note)
					if(key == noteKey)
						return i;
			}
		}
		return -1;
	}

	// Hold notes
	// True when anything could add notes to the chart at runtime, which invalidates hasPlayerSustains.
	inline function scriptsPresent():Bool
	{
		#if LUA_ALLOWED
		if (luaArray != null && luaArray.length > 0) return true;
		#end
		return hscriptArray != null && hscriptArray.length > 0;
	}

	/** Grows or trims a reused boolean lane list to `length`, filling new slots with `fill`. */
	private static inline function syncBoolArray(arr:Array<Bool>, length:Int, fill:Bool):Void
	{
		while(arr.length < length) arr.push(fill);
		while(arr.length > length) arr.pop();
	}

	private function keysCheck():Void
	{
		// HOLDING
		var laneCount:Int = keysArray.length;
		syncBoolArray(holdArray, laneCount, false);
		syncBoolArray(pressArray, laneCount, false);
		syncBoolArray(releaseArray, laneCount, false);

		anyHold = anyPress = anyRelease = false;
		for (lane in 0...laneCount)
		{
			var key:String = keysArray[lane];
			var held:Bool = controls.pressed(key);
			var pressed:Bool = controls.justPressed(key);
			var released:Bool = controls.justReleased(key);

			holdArray[lane] = held;
			pressArray[lane] = pressed;
			releaseArray[lane] = released;

			if(held) anyHold = true;
			if(pressed) anyPress = true;
			if(released) anyRelease = true;
		}
		// TO DO: Find a better way to handle controller inputs, this should work for now
		if(controls.controllerMode && anyPress)
			for (i in 0...pressArray.length)
				if(pressArray[i] && strumsBlocked[i] != true)
					keyPressed(i);

		if (startedCountdown && !inCutscene && !boyfriend.stunned && generatedMusic)
		{
			// Nothing in this walk can fire without a player hold, so skip it outright on charts that
			// have none - unless a script is loaded, since scripts can spawn notes later on.
			if (notes.length > 0 && (hasPlayerSustains || scriptsPresent())) {
				var noteIndex:Int = 0;
				var noteMembers:Array<Note> = notes.members;
				while (noteIndex < notes.length) { // I can't do a filter here, that's kinda awesome
					var n:Note = noteMembers[noteIndex];

					if (n != null && n.exists) {
						var canHit:Bool = (!strumsBlocked[n.noteData] && n.canBeHit
							&& n.mustPress && !n.tooLate && !n.wasGoodHit && !n.blockHit);

						if (guitarHeroSustains)
							canHit = canHit && n.parent != null && n.parent.wasGoodHit;

						if (canHit && n.isSustainNote) {
							var released:Bool = !holdArray[n.noteData];

							if (!released)
								goodNoteHit(n);
						}
					}

					if (n == null || n.exists) noteIndex++;
				}
			}

			if (!anyHold || endingSong)
				playerDance();

			#if ACHIEVEMENTS_ALLOWED
			else checkForAchievement(['oversinging']);
			#end
		}

		// TO DO: Find a better way to handle controller inputs, this should work for now
		if((controls.controllerMode || strumsBlocked.contains(true)) && anyRelease)
			for (i in 0...releaseArray.length)
				if(releaseArray[i] || strumsBlocked[i] == true)
					keyReleased(i);
	}

	function noteMiss(daNote:Note):Void { //You didn't hit the key and let it go offscreen, also used by Hurt Notes
		//Dupe note remove
		notes.forEachAlive(function(note:Note) {
			if (daNote != note && daNote.mustPress && daNote.noteData == note.noteData && daNote.isSustainNote == note.isSustainNote && Math.abs(daNote.strumTime - note.strumTime) < 1)
				invalidateNote(note);
		});

		noteMissCommon(daNote.noteData, daNote);
		stagesFunc(function(stage:BaseStage) stage.noteMiss(daNote));
		var result:Dynamic = callOnLuas('noteMiss', [notes.members.indexOf(daNote), daNote.noteData, daNote.noteType, daNote.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript('noteMiss', [daNote]);
	}

	function noteMissPress(direction:Int = 1):Void //You pressed a key when there was no notes to press for this key
	{
		if(ClientPrefs.data.ghostTapping) return; //fuck it

		noteMissCommon(direction);
		FlxG.sound.play(Paths.soundRandom('missnote', 1, 3), FlxG.random.float(0.1, 0.2));
		stagesFunc(function(stage:BaseStage) stage.noteMissPress(direction));
		callOnScripts('noteMissPress', [direction]);
	}

	function noteMissCommon(direction:Int, note:Note = null)
	{
		// score and data
		var subtract:Float = pressMissDamage;
		if(note != null) subtract = note.missHealth;

		// Mr Meowzz's Miss Sounds option, using Psych's own missnote1-3.
		if (ClientPrefs.data.missSounds)
			FlxG.sound.play(Paths.sound('missnote' + FlxG.random.int(1, 3)), 0.6);

		// GUITAR HERO SUSTAIN CHECK LOL!!!!
		if (note != null && guitarHeroSustains && note.parent == null) {
			if(note.tail.length > 0) {
				note.alpha = 0.35;
				for(childNote in note.tail) {
					childNote.alpha = note.alpha;
					childNote.missed = true;
					childNote.canBeHit = false;
					childNote.ignoreNote = true;
					childNote.tooLate = true;
				}
				note.missed = true;
				note.canBeHit = false;

				//subtract += 0.385; // you take more damage if playing with this gameplay changer enabled.
				// i mean its fair :p -Crow
				subtract *= note.tail.length + 1;
				// i think it would be fair if damage multiplied based on how long the sustain is -[REDACTED]
			}

			if (note.missed)
				return;
		}
		if (note != null && guitarHeroSustains && note.parent != null && note.isSustainNote) {
			if (note.missed)
				return;

			var parentNote:Note = note.parent;
			if (parentNote.wasGoodHit && parentNote.tail.length > 0) {
				for (child in parentNote.tail) if (child != note) {
					child.missed = true;
					child.canBeHit = false;
					child.ignoreNote = true;
					child.tooLate = true;
				}
			}
		}

		if(instakillOnMiss)
		{
			vocals.volume = 0;
			opponentVocals.volume = 0;
			doDeathCheck(true);
		}

		var lastCombo:Int = combo;
		combo = 0;

		health -= subtract * healthLoss;
		songScore -= 10;
		if(scoreSystem != null)
		{
			scoreSystem.onHit('miss', 0, 0, lastCombo, true);
			if(!usesBuiltInScoring()) songScore = scoreSystem.getScore();
		}
		if(!endingSong) songMisses++;
		totalPlayed++;
		RecalculateRating(true);

		// play character anims
		var char:Character = boyfriend;
		if((note != null && note.gfNote) || (SONG.notes[curSection] != null && SONG.notes[curSection].gfSection)) char = gf;

		if(char != null && !char.skipSing && (note == null || !note.noMissAnimation) && char.hasMissAnimations)
		{
			var postfix:String = '';
			if(note != null) postfix = note.animSuffix;

			var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, direction)))] + 'miss' + postfix;
			char.playAnim(animToPlay, true);

			if(char != gf && lastCombo > 5 && gf != null && gf.hasAnimation('sad'))
			{
				gf.playAnim('sad');
				gf.specialAnim = true;
			}
		}
		vocals.volume = 0;
	}

	function opponentNoteHit(note:Note):Void
	{
		var result:Dynamic = callOnLuas('opponentNoteHitPre', [scriptsPresent() ? notes.members.indexOf(note) : -1, Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) result = callOnHScript('opponentNoteHitPre', [note]);

		if(result == LuaUtils.Function_Stop) return;

		if (songName != 'tutorial')
			camZooming = true;

		if(note.noteType == 'Hey!' && dad.hasAnimation('hey'))
		{
			dad.playAnim('hey', true);
			dad.specialAnim = true;
			dad.heyTimer = 0.6;
		}
		else if(!note.noAnimation)
		{
			var char:Character = dad;
			var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, note.noteData)))] + note.animSuffix;
			if(note.gfNote) char = gf;

							if(char != null)
				{
					var canPlay:Bool = true;
					if(note.isSustainNote)
					{
						var holdAnim:String = animToPlay + '-hold';
						if(char.animation.exists(holdAnim)) animToPlay = holdAnim;
						if(char.getAnimationName() == holdAnim || char.getAnimationName() == holdAnim + '-loop') canPlay = false;
					}

					//An event animation (Tankman's "pretty good", "ugh") owns the sprite until it
					//finishes; notes landing on the same beat must not cut it off.
					if(char.specialAnim && !char.isAnimationFinished()) canPlay = false;

					if(canPlay && !char.skipSing) char.playAnim(animToPlay, true);
					char.holdTimer = 0;
				}
			}

			if(opponentVocals.length <= 0) vocals.volume = 1;
		strumPlayAnim(true, Std.int(Math.abs(note.noteData)), Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
		note.hitByOpponent = true;
		
		stagesFunc(function(stage:BaseStage) stage.opponentNoteHit(note));
		var result:Dynamic = callOnLuas('opponentNoteHit', [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript('opponentNoteHit', [note]);

		if (!note.isSustainNote) invalidateNote(note);
	}

	public function goodNoteHit(note:Note):Void
	{
		if(note.wasGoodHit) return;
		if(cpuControlled && note.ignoreNote) return;

		var isSus:Bool = note.isSustainNote; //GET OUT OF MY HEAD, GET OUT OF MY HEAD, GET OUT OF MY HEAD
		var leData:Int = Math.round(Math.abs(note.noteData));
		var leType:String = note.noteType;

		//Both script calls below want the note's index in the group, and that scan is O(n):
		//find it once, and only when a script is loaded to read it.
		var noteIndex:Int = scriptsPresent() ? notes.members.indexOf(note) : -1;

		var result:Dynamic = callOnLuas('goodNoteHitPre', [noteIndex, leData, leType, isSus]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) result = callOnHScript('goodNoteHitPre', [note]);

		if(result == LuaUtils.Function_Stop) return;

		note.wasGoodHit = true;

		if (note.hitsoundVolume > 0 && !note.hitsoundDisabled)
			FlxG.sound.play(Paths.sound(note.hitsound), note.hitsoundVolume);

		if(!note.hitCausesMiss) //Common notes
		{
			if(!note.noAnimation)
			{
				var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, note.noteData)))] + note.animSuffix;

				var char:Character = boyfriend;
				var animCheck:String = 'hey';
				if(note.gfNote)
				{
					char = gf;
					animCheck = 'cheer';
				}

				if(char != null)
				{
					var canPlay:Bool = true;
					if(note.isSustainNote)
					{
						var holdAnim:String = animToPlay + '-hold';
						if(char.animation.exists(holdAnim)) animToPlay = holdAnim;
						if(char.getAnimationName() == holdAnim || char.getAnimationName() == holdAnim + '-loop') canPlay = false;
					}
	
					if(char.specialAnim && !char.isAnimationFinished()) canPlay = false;
					if(canPlay && !char.skipSing) char.playAnim(animToPlay, true);
					char.holdTimer = 0;

					if(note.noteType == 'Hey!')
					{
						if(char.hasAnimation(animCheck))
						{
							char.playAnim(animCheck, true);
							char.specialAnim = true;
							char.heyTimer = 0.6;
						}
					}
				}
			}

			if(!cpuControlled)
			{
				var spr = playerStrums.members[note.noteData];
				if(spr != null) spr.playAnim('confirm', true);
			}
			else strumPlayAnim(false, Std.int(Math.abs(note.noteData)), Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
			vocals.volume = 1;

			if (!note.isSustainNote)
			{
				combo++;
				if(combo > maxCombo) maxCombo = combo;
				popUpScore(note);
			}
			var gainHealth:Bool = true; // prevent health gain, *if* sustains are treated as a singular note
			if (guitarHeroSustains && note.isSustainNote) gainHealth = false;
			if (gainHealth) health += note.hitHealth * healthGain;

		}
		else //Notes that count as a miss if you hit them (Hurt notes for example)
		{
			if(!note.noMissAnimation)
			{
				switch(note.noteType)
				{
					case 'Hurt Note':
						if(boyfriend.hasAnimation('hurt'))
						{
							boyfriend.playAnim('hurt', true);
							boyfriend.specialAnim = true;
						}
				}
			}

			noteMiss(note);
			if(!note.noteSplashData.disabled && !note.isSustainNote) spawnNoteSplashOnNote(note);
		}

		stagesFunc(function(stage:BaseStage) stage.goodNoteHit(note));
		var result:Dynamic = callOnLuas('goodNoteHit', [noteIndex, leData, leType, isSus]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript('goodNoteHit', [note]);
		if(!note.isSustainNote) invalidateNote(note);
	}

	public function invalidateNote(note:Note):Void {
		note.kill();
		notes.remove(note, true);
		note.destroy();
	}

	public function spawnNoteSplashOnNote(note:Note) {
		if(note != null) {
			var strum:StrumNote = playerStrums.members[note.noteData];
			if(strum != null)
				spawnNoteSplash(strum.x, strum.y, note.noteData, note, strum);
		}
	}

	public function spawnNoteSplash(x:Float = 0, y:Float = 0, ?data:Int = 0, ?note:Note, ?strum:StrumNote) {
		var splash:NoteSplash = grpNoteSplashes.recycle(NoteSplash);
		splash.babyArrow = strum;
		splash.spawnSplashNote(x, y, data, note);
		grpNoteSplashes.add(splash);
	}

	override function destroy() {
		backend.Fever.onStart = null;
		backend.Fever.onEnd = null;
		backend.Fever.onChange = null;
		backend.Fever.detach();
		scoreSystem = null;

		if (psychlua.CustomSubstate.instance != null)
		{
			closeSubState();
			resetSubState();
		}

		#if LUA_ALLOWED
		for (lua in luaArray)
		{
			lua.call('onDestroy', []);
			lua.stop();
		}
		luaArray = null;
		FunkinLua.customFunctions.clear();
		#end

		#if HSCRIPT_ALLOWED
		for (script in hscriptArray)
			if(script != null)
			{
				if(script.exists('onDestroy')) script.call('onDestroy');
				script.destroy();
			}

		hscriptArray = null;
		#end
		stagesFunc(function(stage:BaseStage) stage.destroy());

		#if VIDEOS_ALLOWED
		if(videoCutscene != null)
		{
			videoCutscene.destroy();
			videoCutscene = null;
		}
		#end

		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyRelease);

		FlxG.camera.setFilters([]);

		#if FLX_PITCH FlxG.sound.music.pitch = 1; #end
		FlxG.animationTimeScale = 1;

		Note.globalRgbShaders = [];
		backend.NoteTypesConfig.clearNoteTypesData();

		NoteSplash.configs.clear();
		instance = null;
		super.destroy();
	}

	var lastStepHit:Int = -1;
	override function stepHit()
	{
		super.stepHit();

		if(curStep == lastStepHit) {
			return;
		}

		lastStepHit = curStep;
		cameraBopCheck();
		setOnScripts('curStep', curStep);
		callOnScripts('onStepHit');
	}

	var lastBeatHit:Int = -1;

	override function beatHit()
	{
		if(lastBeatHit >= curBeat) {
			//trace('BEAT HIT: ' + curBeat + ', LAST HIT: ' + lastBeatHit);
			return;
		}

		if (generatedMusic)
			notes.sort(FlxSort.byY, ClientPrefs.data.downScroll ? FlxSort.ASCENDING : FlxSort.DESCENDING);

		//The punch and its settle style live in HealthIcon, so the option applies to both icons.
		iconP1.bounce();
		iconP2.bounce();

		characterBopper(curBeat);
		cameraBopCheck();

		super.beatHit();
		lastBeatHit = curBeat;

		setOnScripts('curBeat', curBeat);
		callOnScripts('onBeatHit');
	}

	public function characterBopper(beat:Int):Void
	{
		if (gf != null && beat % Math.round(gfSpeed * gf.danceEveryNumBeats) == 0 && !gf.getAnimationName().startsWith('sing') && !gf.stunned)
			gf.dance();
		if (boyfriend != null && beat % boyfriend.danceEveryNumBeats == 0 && !boyfriend.getAnimationName().startsWith('sing') && !boyfriend.stunned)
			boyfriend.dance();
		if (dad != null && beat % dad.danceEveryNumBeats == 0 && !dad.getAnimationName().startsWith('sing') && !dad.stunned)
			dad.dance();
	}

	public function playerDance():Void
	{
		var anim:String = boyfriend.getAnimationName();
		if(boyfriend.holdTimer > Conductor.stepCrochet * (0.0011 #if FLX_PITCH / FlxG.sound.music.pitch #end) * boyfriend.singDuration && anim.startsWith('sing') && !anim.endsWith('miss'))
			boyfriend.dance();
	}

	override function sectionHit()
	{
		if (SONG.notes[curSection] != null)
		{
			if (generatedMusic && !endingSong && !isCameraOnForcedPos)
				moveCameraSection();

			cameraBopCheck();

			if (SONG.notes[curSection].changeBPM)
			{
				Conductor.bpm = SONG.notes[curSection].bpm;
				setOnScripts('curBpm', Conductor.bpm);
				setOnScripts('crochet', Conductor.crochet);
				setOnScripts('stepCrochet', Conductor.stepCrochet);
			}
			setOnScripts('mustHitSection', SONG.notes[curSection].mustHitSection);
			setOnScripts('altAnim', SONG.notes[curSection].altAnim);
			setOnScripts('gfSection', SONG.notes[curSection].gfSection);
		}
		super.sectionHit();

		setOnScripts('curSection', curSection);
		callOnScripts('onSectionHit');
	}

	override function measureHit()
	{
		super.measureHit();

		setOnScripts('curMeasure', curMeasure);
		callOnScripts('onMeasureHit', [curMeasure]);
	}

	#if LUA_ALLOWED
	public function startLuasNamed(luaFile:String)
	{
		#if MODS_ALLOWED
		var luaToLoad:String = Paths.modFolders(luaFile);
		if(!FileSystem.exists(luaToLoad))
			luaToLoad = Paths.getSharedPath(luaFile);

		if(FileSystem.exists(luaToLoad))
		#elseif sys
		var luaToLoad:String = Paths.getSharedPath(luaFile);
		if(OpenFlAssets.exists(luaToLoad))
		#end
		{
			for (script in luaArray)
				if(script.scriptName == luaToLoad) return false;

			new FunkinLua(luaToLoad);
			sortScriptsByPriority();
			return true;
		}
		return false;
	}
	#end

	#if HSCRIPT_ALLOWED
	public function startHScriptsNamed(scriptFile:String)
	{
		#if MODS_ALLOWED
		var scriptToLoad:String = Paths.modFolders(scriptFile);
		if(!FileSystem.exists(scriptToLoad))
			scriptToLoad = Paths.getSharedPath(scriptFile);
		#else
		var scriptToLoad:String = Paths.getSharedPath(scriptFile);
		#end

		if(FileSystem.exists(scriptToLoad))
		{
			if (Iris.instances.exists(scriptToLoad)) return false;

			initHScript(scriptToLoad);
			sortScriptsByPriority();
			return true;
		}
		return false;
	}

	public function initHScript(file:String, ?varsToBring:Any = null)
	{
		var newScript:HScript = null;
		try
		{
			newScript = file.toLowerCase().endsWith('.prism') ? new PrismScript(null, file, varsToBring) : new HScript(null, file, varsToBring);
			if (newScript.exists('onCreate')) newScript.call('onCreate');
			trace('initialized hscript interp successfully: $file');
			hscriptArray.push(newScript);
		}
		catch(e:IrisError)
		{
			var pos:HScriptInfos = cast {fileName: file, showLine: false};
			Iris.error(Printer.errorToString(e, false), pos);
			var newScript:HScript = cast (Iris.instances.get(file), HScript);
			if(newScript != null)
				newScript.destroy();
		}
	}
	#end

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	/**
	 * Destroys every loaded Lua/HScript file and runs it again from disk.
	 * Lets scripters iterate without restarting the song.
	 */
	public function reloadScripts():Int
	{
		var loaded:Int = 0;

		#if LUA_ALLOWED
		var luaPaths:Array<String> = [];
		for (lua in luaArray)
			if (lua.scriptName != null && lua.scriptName.length > 0 && !luaPaths.contains(lua.scriptName))
				luaPaths.push(lua.scriptName);

		var oldLuas:Array<FunkinLua> = luaArray.copy();
		luaArray = [];
		for (lua in oldLuas)
		{
			try {
				lua.call('onDestroy', []);
			} catch(e:Dynamic) {}
			lua.stop();
		}

		for (path in luaPaths)
		{
			try {
				new FunkinLua(path);
				loaded++;
			} catch(e:Dynamic) {
				addTextToDebug('Failed to reload $path: $e', FlxColor.RED);
			}
		}
		#end

		#if HSCRIPT_ALLOWED
		var hscriptPaths:Array<String> = [];
		for (script in hscriptArray)
			if (script != null && script.origin != null && script.origin.length > 0 && !hscriptPaths.contains(script.origin))
				hscriptPaths.push(script.origin);

		var oldScripts:Array<HScript> = hscriptArray.copy();
		hscriptArray = [];
		for (script in oldScripts)
		{
			if (script == null) continue;
			try {
				if (script.exists('onDestroy')) script.call('onDestroy');
			} catch(e:Dynamic) {}
			script.destroy();
		}

		for (path in hscriptPaths)
		{
			try {
				initHScript(path);
				loaded++;
			} catch(e:Dynamic) {
				addTextToDebug('Failed to reload $path: $e', FlxColor.RED);
			}
		}
		#end

		addTextToDebug('Reloaded $loaded script(s).', FlxColor.LIME);
		return loaded;
	}
	#end

	public function callOnScripts(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;
		if(args == null) args = [];
		if(exclusions == null) exclusions = [];
		if(excludeValues == null) excludeValues = [LuaUtils.Function_Continue];

		var result:Dynamic = callOnLuas(funcToCall, args, ignoreStops, exclusions, excludeValues);
		if(result == null || excludeValues.contains(result)) result = callOnHScript(funcToCall, args, ignoreStops, exclusions, excludeValues);
		return result;
	}

	/**
	 * Sends a custom event to every script except the sender, which listens for it with
	 * `onScriptEvent(name, data)`. This is how scripts talk to each other.
	 */
	public function dispatchScriptEvent(name:String, ?data:Dynamic, ?exclusion:Array<String> = null):Void
	{
		callOnScripts('onScriptEvent', [name, data], true, exclusion);
	}

	/** Calls `func` on one named script, matching by file name or path. */
	public function callNamedScript(scriptName:String, func:String, ?args:Array<Dynamic>):Dynamic
	{
		var target:Dynamic = findScriptNamed(scriptName);
		if(target == null) return null;

		#if LUA_ALLOWED
		if(Std.isOfType(target, FunkinLua)) return (cast target : FunkinLua).call(func, args == null ? [] : args);
		#end
		#if HSCRIPT_ALLOWED
		if(Std.isOfType(target, HScript)) return (cast target : HScript).call(func, args);
		#end
		return null;
	}

	public function hasScriptNamed(scriptName:String):Bool
		return findScriptNamed(scriptName) != null;

	public function findScriptNamed(scriptName:String):Dynamic
	{
		if(scriptName == null || scriptName.length < 1) return null;

		#if LUA_ALLOWED
		for (script in luaArray)
			if(script != null && !script.closed && matchesScriptName(script.scriptName, scriptName)) return script;
		#end
		#if HSCRIPT_ALLOWED
		for (script in hscriptArray)
		{
			if(script == null) continue;
			var path:String = script.filePath != null ? script.filePath : script.origin;
			if(matchesScriptName(path, scriptName)) return script;
		}
		#end
		return null;
	}

	static function matchesScriptName(path:String, wanted:String):Bool
	{
		if(path == null || wanted == null) return false;

		var filePath:String = path.replace('\\', '/').toLowerCase();
		var name:String = wanted.replace('\\', '/').toLowerCase();
		if(filePath == name || filePath.endsWith('/' + name)) return true;
		if(name.contains('.')) return false;

		for (ext in ['.lua', '.hx', '.prism'])
			if(filePath.endsWith('/' + name + ext)) return true;
		return false;
	}

	/** Order scripts by their `@priority` header so dependencies load before their dependants. */
	public function sortScriptsByPriority():Void
	{
		#if LUA_ALLOWED
		luaArray.sort(function(a, b) return a.priority - b.priority);
		#end
		#if HSCRIPT_ALLOWED
		hscriptArray.sort(function(a, b) return a.priority - b.priority);

		for (script in hscriptArray)
			for (req in script.requires)
				if(!hasScriptNamed(req)) trace('Missing required script: $req (required by ${script.origin})');
		#end
	}

	public function callOnLuas(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;
		#if LUA_ALLOWED
		if(args == null) args = [];
		if(exclusions == null) exclusions = [];
		if(excludeValues == null) excludeValues = [LuaUtils.Function_Continue];

		var arr:Array<FunkinLua> = [];
		for (script in luaArray)
		{
			if(script.closed)
			{
				arr.push(script);
				continue;
			}

			if(exclusions.contains(script.scriptName))
				continue;

			var myValue:Dynamic = script.call(funcToCall, args);
			if((myValue == LuaUtils.Function_StopLua || myValue == LuaUtils.Function_StopAll) && !excludeValues.contains(myValue) && !ignoreStops)
			{
				returnVal = myValue;
				break;
			}

			if(myValue != null && !excludeValues.contains(myValue))
				returnVal = myValue;

			if(script.closed) arr.push(script);
		}

		if(arr.length > 0)
			for (script in arr)
				luaArray.remove(script);
		#end
		return returnVal;
	}

	public function callOnHScript(funcToCall:String, args:Array<Dynamic> = null, ?ignoreStops:Bool = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;

		#if HSCRIPT_ALLOWED
		if(exclusions == null) exclusions = new Array();
		if(excludeValues == null) excludeValues = new Array();
		excludeValues.push(LuaUtils.Function_Continue);

		var len:Int = hscriptArray.length;
		if (len < 1)
			return returnVal;

		for(script in hscriptArray)
		{
			@:privateAccess
			if(script == null || !script.exists(funcToCall) || exclusions.contains(script.origin))
				continue;

			var callValue = script.call(funcToCall, args);
			if(callValue != null)
			{
				var myValue:Dynamic = callValue.returnValue;

				if((myValue == LuaUtils.Function_StopHScript || myValue == LuaUtils.Function_StopAll) && !excludeValues.contains(myValue) && !ignoreStops)
				{
					returnVal = myValue;
					break;
				}

				if(myValue != null && !excludeValues.contains(myValue))
					returnVal = myValue;
			}
		}
		#end

		return returnVal;
	}

	public function setOnScripts(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		if(exclusions == null) exclusions = [];
		setOnLuas(variable, arg, exclusions);
		setOnHScript(variable, arg, exclusions);
	}

	public function setOnLuas(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if LUA_ALLOWED
		if(exclusions == null) exclusions = [];
		for (script in luaArray) {
			if(exclusions.contains(script.scriptName))
				continue;

			script.set(variable, arg);
		}
		#end
	}

	public function setOnHScript(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if HSCRIPT_ALLOWED
		if(exclusions == null) exclusions = [];
		for (script in hscriptArray) {
			if(exclusions.contains(script.origin))
				continue;

			script.set(variable, arg);
		}
		#end
	}

	function strumPlayAnim(isDad:Bool, id:Int, time:Float) {
		var spr:StrumNote = null;
		if(isDad) {
			spr = opponentStrums.members[id];
		} else {
			spr = playerStrums.members[id];
		}

		if(spr != null) {
			spr.playAnim('confirm', true);
			spr.resetAnim = time;
		}
	}

	public var ratingName:String = '?';
	public var ratingPercent:Float;
	public var ratingFC:String;
	public function RecalculateRating(badHit:Bool = false, scoreBop:Bool = true) {
		setOnScripts('score', songScore);
		setOnScripts('misses', songMisses);
		setOnScripts('hits', songHits);
		setOnScripts('combo', combo);

		var ret:Dynamic = callOnScripts('onRecalculateRating', null, true);
		if(ret != LuaUtils.Function_Stop)
		{
			ratingName = '?';
			if(totalPlayed != 0) //Prevent divide by 0
			{
				// Rating Percent
				ratingPercent = MathUtils.clamp(totalNotesHit / totalPlayed, 0, 1);
				if(scoreSystem != null && !usesBuiltInScoring())
				{
					var systemAccuracy:Float = scoreSystem.getAccuracy();
					if(systemAccuracy >= 0) ratingPercent = systemAccuracy;
				}
				//trace((totalNotesHit / totalPlayed) + ', Total: ' + totalPlayed + ', notes hit: ' + totalNotesHit);

				// Rating Name
				ratingName = ratingStuff[ratingStuff.length-1][0]; //Uses last string
				if(ratingPercent < 1)
					for (i in 0...ratingStuff.length-1)
						if(ratingPercent < ratingStuff[i][1])
						{
							ratingName = ratingStuff[i][0];
							break;
						}
			}
			fullComboFunction();
		}
		setOnScripts('rating', ratingPercent);
		setOnScripts('ratingName', ratingName);
		setOnScripts('ratingFC', ratingFC);
		setOnScripts('totalPlayed', totalPlayed);
		setOnScripts('totalNotesHit', totalNotesHit);
		updateScore(badHit, scoreBop); // score will only update after rating is calculated, if it's a badHit, it shouldn't bounce
	}

	#if ACHIEVEMENTS_ALLOWED
	private function checkForAchievement(achievesToCheck:Array<String> = null)
	{
		if(chartingMode) return;

		var usedPractice:Bool = (ClientPrefs.getGameplaySetting('practice') || ClientPrefs.getGameplaySetting('botplay'));
		if(cpuControlled) return;

		for (name in achievesToCheck) {
			if(!Achievements.exists(name)) continue;

			var unlock:Bool = false;
			//Sp. Collab 1's achievement is named after its week ("collab1"), not its file ("spaghetti").
			var noMissName:String = WeekData.getWeekFileName() + '_nomiss';
			if (WeekData.getWeekFileName() == 'spaghetti') noMissName = 'collab1_nomiss';
			if (name != noMissName) // common achievements
			{
				switch(name)
				{
					case 'ur_bad':
						unlock = (ratingPercent < 0.2 && !practiceMode);

					case 'ur_good':
						unlock = (ratingPercent >= 1 && !usedPractice);

					case 'oversinging':
						unlock = (boyfriend.holdTimer >= 10 && !usedPractice);

					case 'hype':
						unlock = (!boyfriendIdled && !usedPractice);

					case 'two_keys':
						unlock = (!usedPractice && keysPressed.length <= 2);

					case 'toastie':
						unlock = (!ClientPrefs.data.cacheOnGPU && !ClientPrefs.data.shaders && ClientPrefs.data.lowQuality && !ClientPrefs.data.antialiasing);

					#if BASE_GAME_FILES
					case 'debugger':
						unlock = (songName == 'test' && !usedPractice);
					#end
				}
			}
			else // any FC achievements, name should be "weekFileName_nomiss", e.g: "week3_nomiss";
			{
				if(isStoryMode && campaignMisses + songMisses < 1 && Difficulty.getString().toUpperCase() == 'HARD'
					&& storyPlaylist.length <= 1 && !changedDifficulty && !usedPractice)
					unlock = true;
			}

			if(unlock) Achievements.unlock(name);
		}
	}
	#end

	#if (!flash && sys)
	public var runtimeShaders:Map<String, Array<String>> = new Map<String, Array<String>>();
	#end
	public function createRuntimeShader(shaderName:String):ErrorHandledRuntimeShader
	{
		#if (!flash && sys)
		if(!ClientPrefs.data.shaders) return new ErrorHandledRuntimeShader(shaderName);

		if(!runtimeShaders.exists(shaderName) && !initLuaShader(shaderName))
		{
			FlxG.log.warn('Shader $shaderName is missing!');
			return new ErrorHandledRuntimeShader(shaderName);
		}

		var arr:Array<String> = runtimeShaders.get(shaderName);
		return new ErrorHandledRuntimeShader(shaderName, arr[0], arr[1]);
		#else
		FlxG.log.warn("Platform unsupported for Runtime Shaders!");
		return null;
		#end
	}

	public function initLuaShader(name:String, ?glslVersion:Int = 120)
	{
		if(!ClientPrefs.data.shaders) return false;

		#if (!flash && sys)
		if(runtimeShaders.exists(name))
		{
			FlxG.log.warn('Shader $name was already initialized!');
			return true;
		}

		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'shaders/'))
		{
			var frag:String = folder + name + '.frag';
			var vert:String = folder + name + '.vert';
			var found:Bool = false;
			if(FileSystem.exists(frag))
			{
				frag = File.getContent(frag);
				found = true;
			}
			else frag = null;

			if(FileSystem.exists(vert))
			{
				vert = File.getContent(vert);
				found = true;
			}
			else vert = null;

			if(found)
			{
				runtimeShaders.set(name, [frag, vert]);
				//trace('Found shader $name!');
				return true;
			}
		}
			#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
			addTextToDebug('Missing shader $name .frag AND .vert files!', FlxColor.RED);
			#else
			FlxG.log.warn('Missing shader $name .frag AND .vert files!');
			#end
		#else
		FlxG.log.warn('This platform doesn\'t support Runtime Shaders!');
		#end
		return false;
	}

	//! Restart transition (ported from P-Slice PR #319)
	inline function destroyStrum(s:StrumNote)
	{
		if (s == null) return;
		FlxTween.cancelTweensOf(s);
		if (strumLineNotes != null) strumLineNotes.remove(s, true);
		s.destroy();
	}

	function clearAllStrums():Void
	{
		// playerStrums/opponentStrums reference the same StrumNotes that live in strumLineNotes
		if (playerStrums != null)
		{
			for (s in playerStrums) destroyStrum(s);
			playerStrums.clear();
		}

		if (opponentStrums != null)
		{
			for (s in opponentStrums) destroyStrum(s);
			opponentStrums.clear();
		}

		if (strumLineNotes != null) strumLineNotes.clear();
	}

	/**
	 * Soft restart used by the restart transition: fades the song out on screen
	 * (notes drop away, score counts down) before the state actually resets.
	 */
	public function DoRestart():Void
	{
		clearAllStrums();

		KillOldCountdown();

		camGame.zoom = defaultCamZoom * stageZoomFill();

		// resets the camera because this isn't an actual restart, it just restarts the music beat state
		cast(camGame, backend.PsychCamera).GoZero();

		paused = false;
		canReset = false;
		startedCountdown = false;
		canPause = false;

		freezeCamera = true;

		allowDebugKeys = false;

		camZooming = false;

		endingSong = false;

		startingSong = true;

		inCutscene = false;

		isDead = false;

		// stop the steps
		curSection = 0;
		curStep = 0;
		curBeat = 0;
		curDecStep = 0;
		curDecBeat = 0;
		lastBeatHit = -1;
		lastStepHit = -1;

		// stun everyone and make them do an idle
		for (c in [boyfriend, dad, gf]) if (c != null)
		{
			c.active = true;
			c.stunned = true;
			c.specialAnim = false;
			c.holdTimer = 0;
			if (c.animation != null && c.animation.curAnim != null)
				c.animation.curAnim.paused = false;
			c.recalculateDanceIdle();
			c.dance();
		}

		characterBopper(0);

		var healthTweenDone:Bool = false;
		var scoreTweenDone:Bool = false;
		var notesDone:Bool = false;

		var tryReset:Void->Void = function()
		{
			if (healthTweenDone && scoreTweenDone && notesDone)
				MusicBeatState.resetState();
		};

		var sc0:Int = combo;
		var ss0:Int = songScore;
		var rp0:Float = ratingPercent;

		FlxTween.num(1, 0, 0.2, {ease: FlxEase.circOut}, function(k:Float)
		{
			combo = Std.int(sc0 * k);
			songScore = Std.int(ss0 * k);
			ratingPercent = rp0 * k;
			updateScore(false, false);
			RecalculateRating(false, false);
		}).onComplete = function(_)
		{
							combo = 0;
				songScore = 0;
				ratingPercent = 0;
				if(scoreSystem != null) scoreSystem.reset();
			ratingName = '?';
			updateScore(false, false);
			RecalculateRating(false, false);

			scoreTweenDone = true;
			tryReset();
		};

		var h0:Float = health;
		FlxTween.num(h0, 1, 0.3, {ease: FlxEase.quintInOut}, function(v:Float) health = v)
			.onComplete = function(_)
			{
				healthTweenDone = true;
				tryReset();
			};

		generatedMusic = false;
		eventNotes = [];
		noteTypes = [];
		eventsPushed = [];

		timeBar.visible = false;
		timeTxt.visible = false;
		timeBar.alpha = 0;
		timeTxt.alpha = 0;
		songLength = 0;
		songPercent = 0;

		FlxG.camera.zoom = defaultCamZoom * stageZoomFill();

		camHUD.zoom = 1;

		// stop vocals
		if (FlxG.sound.music != null) FlxG.sound.music.stop();

		if (vocals != null)
		{
			vocals.stop();
			vocals.time = 0;
		}

		if (opponentVocals != null)
		{
			opponentVocals.stop();
			opponentVocals.time = 0;
		}

		isCameraOnForcedPos = false;
		moveCameraSection(0);

		songHits = 0;
		songMisses = 0;
		totalPlayed = 0;
		totalNotesHit = 0;
		keysPressed = [];
		boyfriendIdleTime = 0;
		boyfriendIdled = false;

		var dropY:Float = ClientPrefs.data.downScroll ? -200 : FlxG.height + 200;
		var tDur:Float = 0.90;
		var tCnt:Int = 0;
		var done:Int = 0;

		// kills out notes
		notes.forEachAlive(function(n:Note)
		{
			n.canBeHit = false;
			n.ignoreNote = true;
			n.velocity.set(0, 0);
			n.acceleration.set(0, 0);
			n.copyY = false;
			n.copyAngle = false;
			n.copyAlpha = false;

			tCnt++;
			FlxTween.tween(n, {y: dropY}, tDur, {
				ease: FlxEase.sineIn,
				onComplete: function(_)
				{
					n.visible = false;
					n.kill();
					n.destroy();
					done++;
					if (done == tCnt)
					{
						notesDone = true;
						tryReset();
					}
				}
			});
		});

		if (tCnt == 0)
		{
			notesDone = true;
			tryReset();
		}
	}

	public function KillOldCountdown():Void
	{
		// stops timers
		var timers = [startTimer, finishTimer, gameOverTimer];

		for (i in 0...timers.length)
		{
			if (timers[i] != null)
			{
				timers[i].cancel();
				timers[i] = null;
			}
		}

		startTimer = null;
		finishTimer = null;
		gameOverTimer = null;

		var sprites = [countdownReady, countdownSet, countdownGo];

		// kills sprites
		for (spr in sprites)
		{
			if (spr != null)
			{
				remove(spr, true);
				spr.destroy();
			}
		}

		countdownReady = null;
		countdownSet = null;
		countdownGo = null;

		startedCountdown = false;
		startOnTime = 0;
		startCallback = null;
		endCallback = null;
	}
}
