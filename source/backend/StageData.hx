package backend;

import openfl.utils.Assets;
import haxe.Json;
import backend.Song;
import psychlua.ModchartSprite;

import objects.GifSprite;
import objects.GifBackdrop;
import objects.visualizers.BarVisualizer;
import objects.visualizers.PolygonSpectogram;
import objects.visualizers.SpectogramSprite;

typedef StageFile = {
	var directory:String;
	var defaultZoom:Float;
	@:optional var isPixelStage:Null<Bool>;
	var stageUI:String;

	var boyfriend:Array<Dynamic>;
	var girlfriend:Array<Dynamic>;
	var opponent:Array<Dynamic>;
	var hide_girlfriend:Bool;

	var camera_boyfriend:Array<Float>;
	var camera_opponent:Array<Float>;
	var camera_girlfriend:Array<Float>;
	var camera_speed:Null<Float>;

	@:optional var preload:Dynamic;
	@:optional var objects:Array<Dynamic>;
	@:optional var _editorMeta:Dynamic;
}

enum abstract LoadFilters(Int) from Int from UInt to Int to UInt
{
	var LOW_QUALITY:Int = (1 << 0);
	var HIGH_QUALITY:Int = (1 << 1);

	var STORY_MODE:Int = (1 << 2);
	var FREEPLAY:Int = (1 << 3);
}

class StageData {
	public static function dummy():StageFile
	{
		return {
			directory: "",
			defaultZoom: 0.9,
			stageUI: "normal",

			boyfriend: [770, 100],
			girlfriend: [400, 130],
			opponent: [100, 100],
			hide_girlfriend: false,

			camera_boyfriend: [0, 0],
			camera_opponent: [0, 0],
			camera_girlfriend: [0, 0],
			camera_speed: 1,

			_editorMeta: {
				gf: "gf",
				dad: "dad",
				boyfriend: "bf"
			}
		};
	}

	public static var forceNextDirectory:String = null;
	public static function loadDirectory(SONG:SwagSong) {
		var stage:String = '';
		if(SONG.stage != null)
			stage = SONG.stage;
		else if(Song.loadedSongName != null)
			stage = vanillaSongStage(Paths.formatToSongPath(Song.loadedSongName));
		else
			stage = 'stage';

		var stageFile:StageFile = getStageFile(stage);
		forceNextDirectory = (stageFile != null) ? stageFile.directory : ''; //preventing crashes
	}

	public static function getStageFile(stage:String):StageFile {
		try
		{
			var path:String = Paths.getPath('stages/' + stage + '.json', TEXT, null, true);
			#if MODS_ALLOWED
			if(FileSystem.exists(path))
				return cast tjson.TJSON.parse(File.getContent(path));
			#else
			if(Assets.exists(path))
				return cast tjson.TJSON.parse(Assets.getText(path));
			#end
		}
		catch(e:Dynamic)
		{
			//A broken stage file falls back to the dummy stage instead of stopping the song.
			trace('Could not read the stage file for "$stage": $e');
		}
		return dummy();
	}

	public static function vanillaSongStage(songName):String
	{
		switch (songName)
		{
			case 'spookeez' | 'south' | 'monster':
				return 'spooky';
			case 'pico' | 'blammed' | 'philly' | 'philly-nice':
				return 'philly';
			case 'milf' | 'satin-panties' | 'high':
				return 'limo';
			case 'cocoa' | 'eggnog':
				return 'mall';
			case 'winter-horrorland':
				return 'mallEvil';
			case 'senpai' | 'roses':
				return 'school';
			case 'thorns':
				return 'schoolEvil';
			case 'ugh' | 'guns' | 'stress':
				return 'tank';
		}
		return 'stage';
	}

	public static var reservedNames:Array<String> = ['gf', 'gfGroup', 'dad', 'dadGroup', 'boyfriend', 'boyfriendGroup']; //blocks these names from being used on stage editor's name input text
	public static function addObjectsToState(objectList:Array<Dynamic>, gf:FlxSprite, dad:FlxSprite, boyfriend:FlxSprite, ?group:Dynamic = null, ?ignoreFilters:Bool = false)
	{
		var addedObjects:Map<String, FlxSprite> = [];
		for (num => data in objectList)
		{
			if (addedObjects.exists(data)) continue;

			switch(data.type)
			{
				case 'gf', 'gfGroup':
					if(gf != null)
					{
						gf.ID = num; 
						if (group != null) group.add(gf);
						addedObjects.set('gf', gf);
					}
				case 'dad', 'dadGroup':
					if(dad != null)
					{
						dad.ID = num;
						if (group != null) group.add(dad);
						addedObjects.set('dad', dad);
					}
				case 'boyfriend', 'boyfriendGroup':
					if(boyfriend != null)
					{
						boyfriend.ID = num;
						if (group != null) group.add(boyfriend);
						addedObjects.set('boyfriend', boyfriend);
					}

				case 'square', 'sprite', 'animatedSprite':
					//A stage JSON without a filter list means "always visible", the same -1 the
					//loading screen treats as no filter. Reading it as 0 dropped the object.
					if(!ignoreFilters && data.filters != null && !validateVisibility(data.filters)) continue;

					var spr:ModchartSprite = new ModchartSprite(data.x, data.y);
					spr.ID = num;
					if(data.type != 'square')
					{
						if(data.type == 'sprite')
							spr.loadGraphic(Paths.image(data.image));
						else
							spr.frames = Paths.getAtlas(data.image);
						
						if(data.type == 'animatedSprite' && data.animations != null)
						{
							var anims:Array<objects.Character.AnimArray> = cast data.animations;
							for (key => anim in anims)
							{
								if(anim.indices == null || anim.indices.length < 1)
									spr.animation.addByPrefix(anim.anim, anim.name, anim.fps, anim.loop);
								else
									spr.animation.addByIndices(anim.anim, anim.name, anim.indices, '', anim.fps, anim.loop);
	
								if(anim.offsets != null)
									spr.addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
	
								if(spr.animation.curAnim == null || data.firstAnimation == anim.anim)
									spr.playAnim(anim.anim, true);
							}
						}
						for (varName in ['antialiasing', 'flipX', 'flipY'])
						{
							var dat:Dynamic = Reflect.getProperty(data, varName);
							if(dat != null) Reflect.setProperty(spr, varName, dat);
						}
						if(!ClientPrefs.data.antialiasing) spr.antialiasing = false;
					}
					else
					{
						spr.makeGraphic(1, 1, FlxColor.WHITE);
						spr.antialiasing = false;
					}

					if(data.scale != null && data.scale.length >= 2 && (data.scale[0] != 1.0 || data.scale[1] != 1.0))
					{
						spr.scale.set(data.scale[0], data.scale[1]);
						spr.updateHitbox();
					}
					if(data.scroll != null && data.scroll.length >= 2)
						spr.scrollFactor.set(data.scroll[0], data.scroll[1]);
					if(data.color != null) spr.color = CoolUtil.colorFromString(Std.string(data.color));
					
					for (varName in ['alpha', 'angle'])
					{
						var dat:Dynamic = Reflect.getProperty(data, varName);
						if(dat != null) Reflect.setProperty(spr, varName, dat);
					}

					if (group != null) group.add(spr);
					addedObjects.set(data.name, spr);

				case 'gifSprite', 'gifBackdrop':
					if(!ignoreFilters && data.filters != null && !validateVisibility(data.filters)) continue;

					if(data.image == null || Std.string(data.image).length < 1)
					{
						FlxG.log.error('[Stage .JSON file] "' + data.name + '" is a ' + data.type + ' without an image path');
						continue;
					}

					var gif:FlxSprite;
					if(data.type == 'gifSprite')
						gif = new GifSprite(data.x, data.y, data.image);
					else
					{
						// A backdrop scrolls by velocity, not by tweening, so scrollX/scrollY are how fast
						// it drifts. Its scrollFactor still comes from `scroll`, like every other object.
						var backdrop:GifBackdrop = new GifBackdrop(data.image);
						if(data.scrollX != null) backdrop.velocity.x = data.scrollX;
						if(data.scrollY != null) backdrop.velocity.y = data.scrollY;
						gif = backdrop;
					}

					gif.ID = num;
					if(data.scale != null && data.scale.length >= 2 && (data.scale[0] != 1.0 || data.scale[1] != 1.0))
					{
						gif.scale.set(data.scale[0], data.scale[1]);
						gif.updateHitbox();
					}
					if(data.scroll != null && data.scroll.length >= 2) gif.scrollFactor.set(data.scroll[0], data.scroll[1]);
					if(data.color != null) gif.color = CoolUtil.colorFromString(Std.string(data.color));

					for (varName in ['alpha', 'angle', 'flipX', 'flipY'])
					{
						var dat:Dynamic = Reflect.getProperty(data, varName);
						if(dat != null) Reflect.setProperty(gif, varName, dat);
					}
					if(!ClientPrefs.data.antialiasing) gif.antialiasing = false;

					if (group != null) group.add(gif);
					addedObjects.set(data.name, gif);

				case 'visualizer':
					if(!ignoreFilters && data.filters != null && !validateVisibility(data.filters)) continue;

					var style:String = data.style != null ? Std.string(data.style).toLowerCase() : 'bars';
					var bands:Int = data.bands != null ? Std.int(data.bands) : (style == 'wave' ? 64 : (style == 'polygon' ? 48 : 16));
					if(bands < 1) bands = 1;
					var vizWidth:Float = data.width != null ? data.width : 400;
					var vizHeight:Float = data.height != null ? data.height : 160;
					var vizColor:FlxColor = data.color != null ? CoolUtil.colorFromString(Std.string(data.color)) : FlxColor.WHITE;

					if(group == null)
					{
						// Visualizers are sprite groups, not sprites, so they cannot go into the returned
						// map. The stage editor needs an entry for every object or it would drop this one
						// from the JSON when it saves, so it gets an invisible box at the right size; the
						// editor writes the original object back untouched.
						var box:ModchartSprite = new ModchartSprite(data.x, data.y);
						box.makeGraphic(1, 1, vizColor);
						box.scale.set(Math.max(1, vizWidth), Math.max(1, vizHeight));
						box.updateHitbox();
						box.alpha = 0.35;
						box.ID = num;
						addedObjects.set(data.name, box);
						continue;
					}

					var viz:FlxSpriteGroup;
					switch(style)
					{
						case 'wave' | 'line' | 'waveform':
							viz = new SpectogramSprite(data.x, data.y, bands, vizWidth, vizHeight,
								data.thickness != null ? data.thickness : 2, vizColor);
						case 'polygon' | 'mirror':
							viz = new PolygonSpectogram(data.x, data.y, bands, vizWidth, vizHeight, vizColor);
						default:
							// Spread the requested width over the bands so the whole thing stays inside it.
							var gap:Float = data.gap != null ? data.gap : 6;
							var barWidth:Float = (vizWidth - gap * (bands - 1)) / bands;
							viz = new BarVisualizer(data.x, data.y, bands, Math.max(1, barWidth), vizHeight, vizColor, gap);
					}

					if(data.scroll != null && data.scroll.length >= 2) viz.scrollFactor.set(data.scroll[0], data.scroll[1]);
					if(data.alpha != null) viz.alpha = data.alpha;
					group.add(viz);

				default:
					var err = '[Stage .JSON file] Unknown sprite type detected: ${data.type}';
					trace(err);
					FlxG.log.error(err);
			}
		}
		return addedObjects;
	}

	public static function validateVisibility(filters:LoadFilters)
	{
		if((filters & STORY_MODE) == STORY_MODE)
			if(!PlayState.isStoryMode) return false;
		else if((filters & FREEPLAY) == FREEPLAY)
			if(PlayState.isStoryMode) return false;

		return ((ClientPrefs.data.lowQuality && (filters & LOW_QUALITY) == LOW_QUALITY) ||
			(!ClientPrefs.data.lowQuality && (filters & HIGH_QUALITY) == HIGH_QUALITY));
	}
}
