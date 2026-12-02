package objects;

import backend.animation.PsychAnimationController;

import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;

import openfl.display.BlendMode;
import openfl.utils.AssetType;
import openfl.utils.Assets;
import haxe.Json;

import backend.Song;
import states.stages.objects.TankmenBG;

import psychlua.LuaUtils;

#if LUA_ALLOWED
import psychlua.FunkinLua;
#end

#if HSCRIPT_ALLOWED
import psychlua.HScript;
#end

typedef CharacterFile = {
	var animations:Array<AnimArray>;
	var image:String;
	var scale:Float;
	var sing_duration:Float;
	var healthicon:String;

	var position:Array<Float>;
	var camera_position:Array<Float>;

	var flip_x:Bool;
	var no_antialiasing:Bool;
	var healthbar_colors:Array<Int>;
	var vocals_file:String;
	@:optional var _editor_isPlayer:Null<Bool>;

	// Optional motion/behaviour fields. They use the JSON names other Psych forks already
	// ship, so a character file written for one of those keeps working here.
	@:optional var health_drain:Bool;
	@:optional var drain_amount:Float;
	@:optional var drain_floor:Float;
	@:optional var scare_bf:Bool;
	@:optional var scare_gf:Bool;
	@:optional var floating:Bool;
	@:optional var floating_magnitude:Float;
	@:optional var floating_speed:Float;
	@:optional var orbit:Bool;
	@:optional var orbit_radius:Float;
	@:optional var orbit_speed:Float;
}

typedef AnimArray = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
}

class Character extends FlxSprite
{
	/**
	 * In case a character is missing, it will use this on its place
	**/
	public static final DEFAULT_CHARACTER:String = 'bf';

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;
	public var heyTimer:Float = 0;
	public var specialAnim:Bool = false;
	public var animationNotes:Array<Dynamic> = [];
	public var stunned:Bool = false;
	public var singDuration:Float = 4; //Multiplier of how long a character holds the sing pose
	public var idleSuffix:String = '';
	public var danceIdle:Bool = false; //Character use "danceLeft" and "danceRight" instead of "idle"
	public var skipDance:Bool = false;

	public var healthIcon:String = 'face';
	public var animationsArray:Array<AnimArray> = [];

	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var healthColorArray:Array<Int> = [255, 0, 0];

	public var missingCharacter:Bool = false;
	public var missingText:FlxText;

	// When a stage owns the singing (Spaghetti's SSERAFIM members), it can stop this
	// character from playing its own note animations.
	public var skipSing:Bool = false;
	public var hasMissAnimations:Bool = false;
	public var vocalsFile:String = '';

	// Character-level behaviour, all off unless the character JSON asks for it, so every
	// character that ships today moves and behaves exactly as before.
	public var healthDrain:Bool = false;
	public var drainAmount:Float = 0.05;
	public var drainFloor:Float = 0;
	public var scareBF:Bool = false;
	public var scareGF:Bool = false;
	public var floating:Bool = false;
	public var floatingMagnitude:Float = DEFAULT_FLOATING_MAGNITUDE;
	public var floatingSpeed:Float = 1;
	public var orbit:Bool = false;
	public var orbitRadius:Float = DEFAULT_ORBIT_RADIUS;
	public var orbitSpeed:Float = 1;

	public static inline final DEFAULT_FLOATING_MAGNITUDE:Float = 0.6;
	public static inline final DEFAULT_ORBIT_RADIUS:Float = 40;
	/** Pixels of bob per unit of `floating_magnitude`, same as Synapse's numbers. */
	static inline final FLOATING_SCALE:Float = 50;

	// The motion is applied as a delta from the last frame's offset, so PlayState can still
	// move the character around (resize, stage swap) without the two fighting.
	var motionTime:Float = 0;
	var motionOffsetX:Float = 0;
	var motionOffsetY:Float = 0;
	/** Last animation seen while looking for a sing to react to, for scare_bf/scare_gf. */
	var lastScareWatch:String = null;

	// Otis (the Stress speaker) fires a muzzle flash from V-Slice, drawn behind him.
	var muzzleFlash:FlxSprite;
	var muzzleFlashDir:Int = 1;
	// Where the flash belongs in each shoot animation, in Otis' own art pixels, measured
	// from the muzzle in V-Slice's sheet ('shoot back', 'shoot back low', 'shoot forward',
	// 'shoot forward low').
	static var MUZZLE_FLASH_OFFSETS:Array<Array<Float>> = [[496, 1], [439, 34], [-264, 80], [-238, -13]];

	// Scripts loaded for this character by PlayState.startCharacterScripts
	#if LUA_ALLOWED
	public var luaScripts:Array<FunkinLua> = [];

	public function addLuaScript(script:FunkinLua):Void
	{
		if(script != null && !luaScripts.contains(script)) luaScripts.push(script);
	}
	#end

	#if HSCRIPT_ALLOWED
	public var hScripts:Array<HScript> = [];

	public function addHScript(script:HScript):Void
	{
		if(script != null && !hScripts.contains(script)) hScripts.push(script);
	}
	#end

	//Used on Character Editor
	public var imageFile:String = '';
	public var jsonScale:Float = 1;
	public var noAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	public var editorIsPlayer:Null<Bool> = null;

	public function new(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false)
	{
		super(x, y);

		animation = new PsychAnimationController(this);

		animOffsets = new Map<String, Array<Dynamic>>();
		this.isPlayer = isPlayer;
		changeCharacter(character);
		
		switch(curCharacter)
		{
			case 'pico-speaker':
				skipDance = true;
				loadMappedAnims();
				playAnim("shoot1");
			case 'otis-speaker': // same shooter behaviour, but he still bops
				loadMappedAnims();
				playAnim("shoot1");
				setupMuzzleFlash();
			case 'pico-blazin', 'darnell-blazin':
				skipDance = true;
		}
	}

	public function changeCharacter(character:String)
	{
		animationsArray = [];
		animOffsets = [];
		curCharacter = character;
		var characterPath:String = 'characters/$character.json';

		var path:String = Paths.getPath(characterPath, TEXT);
		#if MODS_ALLOWED
		if (!FileSystem.exists(path))
		#else
		if (!Assets.exists(path))
		#end
		{
			path = Paths.getSharedPath('characters/' + DEFAULT_CHARACTER + '.json'); //If a character couldn't be found, change him to BF just to prevent a crash
			missingCharacter = true;
			missingText = new FlxText(0, 0, 300, Language.getPhrase('character_error', 'ERROR:\n{1}.json', [character]), 16);
			missingText.alignment = CENTER;
		}

		try
		{
			#if MODS_ALLOWED
			loadCharacterFile(Json.parse(File.getContent(path)));
			#else
			loadCharacterFile(Json.parse(Assets.getText(path)));
			#end
		}
		catch(e:Dynamic)
		{
			trace('Error loading character file of "$character": $e');
		}

		skipDance = false;
		hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
		recalculateDanceIdle();
		dance();
	}

	// Calls only this character's scripts, unlike the song-wide callOnScripts
	public function callOnScripts(func:String, ?args:Array<Dynamic>):Dynamic
	{
		if(args == null) args = [];

		var result:Dynamic = null;

		#if LUA_ALLOWED
		for (script in luaScripts)
		{
			var value:Dynamic = script.call(func, args);
			if(value != null && value != LuaUtils.Function_Continue) result = value;
		}
		#end

		#if HSCRIPT_ALLOWED
		for (script in hScripts)
		{
			if(!script.exists(func)) continue;

			var callValue:Dynamic = script.call(func, args);
			if(callValue != null && callValue.returnValue != null && callValue.returnValue != LuaUtils.Function_Continue)
				result = callValue.returnValue;
		}
		#end

		return result;
	}

	/**
	 * Camera offset for this character. A character script can replace it by returning
	 * `{x = ..., y = ...}` from onGetCamPos (Lua) or `{x: ..., y: ...}` / a FlxPoint (HScript).
	 */
	public function getCameraPosition():Array<Float>
	{
		var scriptPos:Dynamic = callOnScripts('onGetCamPos');
		if(scriptPos != null)
		{
			var posX:Dynamic = Reflect.field(scriptPos, 'x');
			var posY:Dynamic = Reflect.field(scriptPos, 'y');
			if(posX != null && posY != null)
				return [cast posX, cast posY];
		}
		return cameraPosition;
	}

	public function loadCharacterFile(json:Dynamic)
	{
		isAnimateAtlas = false;

		#if flxanimate
		var animToFind:String = Paths.getPath('images/' + json.image + '/Animation.json', TEXT);
		if (#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
			isAnimateAtlas = true;
		#end

		scale.set(1, 1);
		updateHitbox();

		if(!isAnimateAtlas)
		{
			frames = Paths.getMultiAtlas(json.image.split(','));
		}
		#if flxanimate
		else
		{
			atlas = new FlxAnimate();
			atlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(atlas, json.image);
			}
			catch(e:haxe.Exception)
			{
				FlxG.log.warn('Could not load atlas ${json.image}: $e');
				trace(e.stack);
			}
		}
		#end

		imageFile = json.image;
		jsonScale = json.scale;
		if(json.scale != 1) {
			scale.set(jsonScale, jsonScale);
			updateHitbox();
		}

		// positioning
		positionArray = json.position;
		cameraPosition = json.camera_position;

		// data
		healthIcon = json.healthicon;
		singDuration = json.sing_duration;
		flipX = (json.flip_x != isPlayer);
		healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length > 2) ? json.healthbar_colors : [161, 161, 161];
		vocalsFile = json.vocals_file != null ? json.vocals_file : '';
		originalFlipX = (json.flip_x == true);
		editorIsPlayer = json._editor_isPlayer;

		// Optional behaviour fields; a missing field leaves the defaults above untouched.
		healthDrain = json.health_drain == true;
		drainAmount = validFloat(json.drain_amount, 0.05);
		drainFloor = validFloat(json.drain_floor, 0);
		scareBF = json.scare_bf == true;
		scareGF = json.scare_gf == true;
		floating = json.floating == true;
		floatingMagnitude = validFloat(json.floating_magnitude, DEFAULT_FLOATING_MAGNITUDE);
		floatingSpeed = validFloat(json.floating_speed, 1);
		orbit = json.orbit == true;
		orbitRadius = validFloat(json.orbit_radius, DEFAULT_ORBIT_RADIUS);
		orbitSpeed = validFloat(json.orbit_speed, 1);
		resetMotion();

		// antialiasing
		noAntialiasing = (json.no_antialiasing == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;

		// animations
		animationsArray = json.animations;
		if(animationsArray != null && animationsArray.length > 0) {
			for (anim in animationsArray) {
				var animAnim:String = '' + anim.anim;
				var animName:String = '' + anim.name;
				var animFps:Int = anim.fps;
				var animLoop:Bool = !!anim.loop; //Bruh
				var animIndices:Array<Int> = anim.indices;

				if(!isAnimateAtlas)
				{
					if(animIndices != null && animIndices.length > 0)
						animation.addByIndices(animAnim, animName, animIndices, "", animFps, animLoop);
					else
						animation.addByPrefix(animAnim, animName, animFps, animLoop);
				}
				#if flxanimate
				else
				{
					// V-Slice characters name their animations after a frame label inside the
					// atlas' main symbol ("left", "sakura pose left", ...), not after a symbol.
					// Prefer the label, then fall back to a symbol of that name.
					var symbol = (atlas.anim.stageInstance != null) ? atlas.anim.symbolDictionary[atlas.anim.stageInstance.symbol.name] : null;
					var labelNames:Array<String> = symbol != null ? symbol.getFrameLabelNames() : [];
					// addByFrameLabel/addBySymbolIndices name their wrapper symbol after the
					// animation. If the atlas already has a symbol with that name (Kazuha's
					// "idle", Sakura's joint poses) the wrapper replaces it and points back at
					// the root, so rendering recurses forever. Use the existing symbol.
					if(atlas.anim.symbolDictionary.exists(animName))
						atlas.anim.addBySymbol(animAnim, animName, animFps, animLoop);
					else if(labelNames.indexOf(animName) != -1)
						atlas.anim.addByFrameLabel(animAnim, animName, animFps, animLoop);
					else if(animIndices != null && animIndices.length > 0)
						atlas.anim.addBySymbolIndices(animAnim, animName, animIndices, animFps, animLoop);
					else
						atlas.anim.addBySymbol(animAnim, animName, animFps, animLoop);
				}
				#end

				if(anim.offsets != null && anim.offsets.length > 1) addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
				else addOffset(anim.anim, 0, 0);
			}
		}
		#if flxanimate
		if(isAnimateAtlas) copyAtlasValues();
		#end
		//trace('Loaded file to character ' + curCharacter);
	}

	override function update(elapsed:Float)
	{
		if(isAnimateAtlas) atlas.update(elapsed);

		// Before the animation checks below: a character with no current animation still
		// floats and still drains health.
		updateCharMotion(elapsed);
		updateHealthDrain(elapsed);
		updateScare();

		if(debugMode || (!isAnimateAtlas && animation.curAnim == null) || (isAnimateAtlas && (atlas.anim.curInstance == null || atlas.anim.curSymbol == null)))
		{
			super.update(elapsed);
			return;
		}

		if(heyTimer > 0)
		{
			var rate:Float = (PlayState.instance != null ? PlayState.instance.playbackRate : 1.0);
			heyTimer -= elapsed * rate;
			if(heyTimer <= 0)
			{
				var anim:String = getAnimationName();
				if(specialAnim && (anim == 'hey' || anim == 'cheer'))
				{
					specialAnim = false;
					dance();
				}
				heyTimer = 0;
			}
		}
		else if(specialAnim && isAnimationFinished())
		{
			specialAnim = false;
			dance();
		}
		else if (getAnimationName().endsWith('miss') && isAnimationFinished())
		{
			dance();
			finishAnimation();
		}

		switch(curCharacter)
		{
			case 'pico-speaker', 'otis-speaker':
				if(animationNotes.length > 0 && Conductor.songPosition > animationNotes[0][0])
				{
					var noteData:Int = 1;
					if(animationNotes[0][1] > 2) noteData = 3;

					noteData += FlxG.random.int(0, 1);
					playAnim('shoot' + noteData, true);
					if(curCharacter == 'otis-speaker') playMuzzleFlash(noteData);
					animationNotes.shift();
				}
				if(curCharacter == 'otis-speaker') updateMuzzleFlash(elapsed);
				if(isAnimationFinished()) playAnim(getAnimationName(), false, false, animation.curAnim.frames.length - 3);
		}

		if (getAnimationName().startsWith('sing')) holdTimer += elapsed;
		else if(isPlayer) holdTimer = 0;

		if (!isPlayer && holdTimer >= Conductor.stepCrochet * (0.0011 #if FLX_PITCH / (FlxG.sound.music != null ? FlxG.sound.music.pitch : 1) #end) * singDuration)
		{
			dance();
			holdTimer = 0;
		}

		var name:String = getAnimationName();
		if(isAnimationFinished() && hasAnimation('$name-loop'))
			playAnim('$name-loop');

		super.update(elapsed);
	}

	static function validFloat(value:Dynamic, defaultValue:Float):Float
	{
		if(value == null) return defaultValue;
		var parsed:Float = Std.parseFloat('' + value);
		return Math.isNaN(parsed) ? defaultValue : parsed;
	}

	/** Idle bob and/or a circular path, driven by `floating` / `orbit` in the JSON. */
	function updateCharMotion(elapsed:Float):Void
	{
		if(debugMode || (!floating && !orbit && motionOffsetX == 0 && motionOffsetY == 0)) return;

		motionTime += elapsed;

		var newX:Float = 0;
		var newY:Float = 0;

		if(floating) newY += (1 - Math.cos(motionTime * floatingSpeed)) * floatingMagnitude * FLOATING_SCALE;

		if(orbit)
		{
			newX += Math.sin(motionTime * orbitSpeed) * orbitRadius;
			newY += (1 - Math.cos(motionTime * orbitSpeed)) * orbitRadius;
		}

		x += newX - motionOffsetX;
		y += newY - motionOffsetY;
		motionOffsetX = newX;
		motionOffsetY = newY;
	}

	/** Drops the character back on its stage position and stops the motion clock. */
	public function resetMotion():Void
	{
		x -= motionOffsetX;
		y -= motionOffsetY;
		motionOffsetX = motionOffsetY = 0;
		motionTime = 0;
	}

	/**
	 * `health_drain`: the opponent bleeds the player's health while it is on screen.
	 * Synapse applies this per opponent note; draining per second keeps the whole feature
	 * inside Character, and `drain_floor` is the health it will never push below.
	 */
	function updateHealthDrain(elapsed:Float):Void
	{
		if(!healthDrain || isPlayer || !visible || drainAmount <= 0) return;

		var playState:PlayState = PlayState.instance;
		if(playState == null || playState.inCutscene || playState.health <= drainFloor) return;
		if(!isOnScreen(playState.camGame)) return;

		playState.health = Math.max(drainFloor, playState.health - drainAmount * elapsed * playState.healthLoss);
	}

	/**
	 * `scare_bf` / `scare_gf`: whoever carries the flag scares the other side when it starts
	 * singing, which is the trigger Synapse fires from its note-hit callbacks.
	 */
	function updateScare():Void
	{
		if(!scareBF && !scareGF) return;

		var playState:PlayState = PlayState.instance;
		if(playState == null) return;

		var anim:String = getAnimationName();
		if(anim == null || anim == lastScareWatch) return;
		lastScareWatch = anim;
		if(!anim.startsWith('sing')) return;

		if(scareBF && playState.boyfriend != null && playState.boyfriend != this) scareCharacter(playState.boyfriend);
		if(scareGF && playState.gf != null && playState.gf != this) scareCharacter(playState.gf);
	}

	function scareCharacter(target:Character):Void
	{
		if(target.animOffsets.exists('scared') && target.getAnimationName() != 'scared')
			target.playAnim('scared', true);
	}

	inline public function isAnimationNull():Bool
	{
		return !isAnimateAtlas ? (animation.curAnim == null) : (atlas.anim.curInstance == null || atlas.anim.curSymbol == null);
	}

	var _lastPlayedAnimation:String;
	inline public function getAnimationName():String
	{
		return _lastPlayedAnimation;
	}

	/**
	 * Hides every instance of an atlas symbol (for example the baked-in mouth) so a
	 * separate animated sprite can replace it without the static art showing through.
	 */
	#if flxanimate
	public function hideAtlasSymbol(symbolName:String):Void
	{
		if(!isAnimateAtlas || atlas == null || atlas.anim == null || atlas.anim.symbolDictionary == null)
			return;

		for(symbol in atlas.anim.symbolDictionary)
		{
			if(symbol == null || symbol.timeline == null) continue;

			for(layer in symbol.timeline.getList())
			{
				if(layer == null) continue;

				@:privateAccess
				for(keyframe in layer._keyframes)
				{
					if(keyframe == null) continue;

					for(element in keyframe.getList())
					{
						if(element != null && element.symbol != null && element.symbol.name == symbolName)
							element.visible = false;
					}
				}
			}
		}
	}
	#end

	public function isAnimationFinished():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.finished : atlas.anim.finished;
	}

	public function finishAnimation():Void
	{
		if(isAnimationNull()) return;

		if(!isAnimateAtlas) animation.curAnim.finish();
		else atlas.anim.curFrame = atlas.anim.length - 1;
	}

	public function hasAnimation(anim:String):Bool
	{
		return animOffsets.exists(anim);
	}

	public var animPaused(get, set):Bool;
	private function get_animPaused():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.paused : atlas.anim.isPlaying;
	}
	private function set_animPaused(value:Bool):Bool
	{
		if(isAnimationNull()) return value;
		if(!isAnimateAtlas) animation.curAnim.paused = value;
		else
		{
			if(value) atlas.pauseAnimation();
			else atlas.resumeAnimation();
		}

		return value;
	}

	public var danced:Bool = false;

	/**
	 * FOR GF DANCING SHIT
	 */
	public function dance()
	{
		if (!debugMode && !skipDance && !specialAnim)
		{
			callOnScripts('onDance');

			if(danceIdle)
			{
				danced = !danced;

				if (danced)
					playAnim('danceRight' + idleSuffix);
				else
					playAnim('danceLeft' + idleSuffix);
			}
			else if(hasAnimation('idle' + idleSuffix))
				playAnim('idle' + idleSuffix);
		}
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		callOnScripts('onPlayAnim', [AnimName, Force]);

		specialAnim = false;
		if(!isAnimateAtlas)
		{
			//Alt/censored notes ask for `singX-alt`, but several characters only ship the
			//plain animation; fall back to it so the singer keeps moving instead of freezing.
			if(!animation.exists(AnimName))
			{
				var base:String = AnimName;
				if(StringTools.endsWith(base, '-alt')) base = base.substr(0, base.length - 4);
				else if(StringTools.endsWith(base, '-censor')) base = base.substr(0, base.length - 7);
				if(animation.exists(base)) AnimName = base;
			}
			animation.play(AnimName, Force, Reversed, Frame);
		}
		else
		{
			atlas.anim.play(AnimName, Force, Reversed, Frame);
			atlas.update(0);
		}
		_lastPlayedAnimation = AnimName;

		if (hasAnimation(AnimName))
		{
			var daOffset = animOffsets.get(AnimName);
			offset.set(daOffset[0], daOffset[1]);
		}
		//else offset.set(0, 0);

		if (curCharacter.startsWith('gf-') || curCharacter == 'gf')
		{
			if (AnimName == 'singLEFT')
				danced = true;

			else if (AnimName == 'singRIGHT')
				danced = false;

			if (AnimName == 'singUP' || AnimName == 'singDOWN')
				danced = !danced;
		}
	}

	/** V-Slice keeps Otis' muzzle flash in its own sprite, behind the character. */
	function setupMuzzleFlash():Void
	{
		muzzleFlash = new FlxSprite();
		muzzleFlash.frames = Paths.getSparrowAtlas('characters/otis/muzzle-flashes/otis_flashes');
		muzzleFlash.animation.addByPrefix('shoot1', 'shoot back0', 24, false);
		muzzleFlash.animation.addByPrefix('shoot2', 'shoot back low0', 24, false);
		muzzleFlash.animation.addByPrefix('shoot3', 'shoot forward0', 24, false);
		muzzleFlash.animation.addByPrefix('shoot4', 'shoot forward low0', 24, false);
		muzzleFlash.antialiasing = ClientPrefs.data.antialiasing;
		muzzleFlash.blend = BlendMode.ADD;
		muzzleFlash.visible = false;
	}

	public function playMuzzleFlash(dir:Int):Void
	{
		if(muzzleFlash == null) return;

		muzzleFlashDir = (dir < 1 || dir > 4) ? 1 : dir;
		muzzleFlash.blend = BlendMode.ADD;
		muzzleFlash.visible = true;
		muzzleFlash.animation.play('shoot' + muzzleFlashDir, true);
	}

	function updateMuzzleFlash(elapsed:Float):Void
	{
		if(muzzleFlash == null || !muzzleFlash.visible) return;

		// The sprite is drawn by its character, not by a state, so it advances here.
		muzzleFlash.update(elapsed);

		var curAnim = muzzleFlash.animation.curAnim;
		if(curAnim == null) return;

		// Only the first frames of the flash are additive, as in V-Slice.
		if(curAnim.curFrame > 1) muzzleFlash.blend = BlendMode.NORMAL;
		if(curAnim.finished) muzzleFlash.visible = false;
	}

	function drawMuzzleFlash():Void
	{
		if(muzzleFlash == null || !muzzleFlash.visible || !visible) return;

		var flashOffset:Array<Float> = MUZZLE_FLASH_OFFSETS[muzzleFlashDir - 1];
		muzzleFlash.setPosition(x - offset.x + flashOffset[0] * scale.x, y - offset.y + flashOffset[1] * scale.y);
		muzzleFlash.scrollFactor.copyFrom(scrollFactor);
		muzzleFlash.alpha = alpha;
		muzzleFlash.draw();
	}

	function loadMappedAnims():Void
	{
		try
		{
			var songData:SwagSong = Song.getChart('picospeaker', Paths.formatToSongPath(Song.loadedSongName));
			if(songData != null)
				for (section in songData.notes)
					for (songNotes in section.sectionNotes)
						animationNotes.push(songNotes);

			TankmenBG.animationNotes = animationNotes;
			animationNotes.sort(sortAnims);
		}
		catch(e:Dynamic) {}
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);
	}

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;
	public function recalculateDanceIdle() {
		var lastDanceIdle:Bool = danceIdle;
		danceIdle = (hasAnimation('danceLeft' + idleSuffix) && hasAnimation('danceRight' + idleSuffix));

		if(settingCharacterUp)
		{
			danceEveryNumBeats = (danceIdle ? 1 : 2);
		}
		else if(lastDanceIdle != danceIdle)
		{
			var calc:Float = danceEveryNumBeats;
			if(danceIdle)
				calc /= 2;
			else
				calc *= 2;

			danceEveryNumBeats = Math.round(Math.max(calc, 1));
		}
		settingCharacterUp = false;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}

	public function quickAnimAdd(name:String, anim:String)
	{
		animation.addByPrefix(name, anim, 24, false);
	}

	// Atlas support
	// special thanks ne_eo for the references, you're the goat!!
	@:allow(states.editors.CharacterEditorState)
	public var isAnimateAtlas(default, null):Bool = false;
	#if flxanimate
	public var atlas:FlxAnimate;

	// Set when an atlas throws while drawing, so a broken mod atlas hides its character
	// instead of taking the whole song down.
	var atlasBroken:Bool = false;
	public override function draw()
	{
		var lastAlpha:Float = alpha;
		var lastColor:FlxColor = color;
		if(missingCharacter)
		{
			alpha *= 0.6;
			color = FlxColor.BLACK;
		}

		if(isAnimateAtlas)
		{
			if(atlasBroken) return;
			if(atlas.anim.curInstance != null)
			{
				copyAtlasValues();
				try
				{
					atlas.draw();
				}
				catch(e:haxe.Exception)
				{
					atlasBroken = true;
					alpha = lastAlpha;
					color = lastColor;
					FlxG.log.error('Hiding "$curCharacter", its Animate atlas could not be drawn: $e');
					return;
				}
				alpha = lastAlpha;
				color = lastColor;
				if(missingCharacter && visible)
				{
					missingText.x = getMidpoint().x - 150;
					missingText.y = getMidpoint().y - 10;
					missingText.draw();
				}
			}
			return;
		}
		drawMuzzleFlash();
		super.draw();
		if(missingCharacter && visible)
		{
			alpha = lastAlpha;
			color = lastColor;
			missingText.x = getMidpoint().x - 150;
			missingText.y = getMidpoint().y - 10;
			missingText.draw();
		}
	}

	public function copyAtlasValues()
	{
		@:privateAccess
		{
			atlas.cameras = cameras;
			atlas.scrollFactor = scrollFactor;
			atlas.scale = scale;
			atlas.offset = offset;
			atlas.origin = origin;
			atlas.x = x;
			atlas.y = y;
			atlas.angle = angle;
			atlas.alpha = alpha;
			atlas.visible = visible;
			atlas.flipX = flipX;
			atlas.flipY = flipY;
			atlas.shader = shader;
			atlas.antialiasing = antialiasing;
			atlas.colorTransform = colorTransform;
			atlas.color = color;
		}
	}

	public override function destroy()
	{
		atlas = FlxDestroyUtil.destroy(atlas);
		super.destroy();
	}
	#end
}
