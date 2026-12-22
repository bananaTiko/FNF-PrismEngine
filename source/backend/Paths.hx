package backend;

import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.FlxGraphic;
import flixel.math.FlxRect;
import flixel.system.FlxAssets;

import openfl.display.BitmapData;
import openfl.display3D.textures.RectangleTexture;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
import openfl.system.System;
import openfl.geom.Rectangle;

import lime.utils.Assets;
import flash.media.Sound;

import haxe.Json;


#if MODS_ALLOWED
import backend.Mods;
#end

@:access(openfl.display.BitmapData)
class Paths
{
	/**
	 * Audio extensions the engine looks for, in priority order. OGG stays first so a mod
	 * that ships several copies of a song keeps playing the file it always did.
	 * FLAC needs hxflac on desktop, because Lime's own decoder only knows OGG and WAV.
	 */
	#if web
	public static var SOUND_EXTS:Array<String> = ['mp3', 'ogg', 'wav'];
	#elseif desktop
	public static var SOUND_EXTS:Array<String> = ['ogg', 'wav', 'flac'];
	#else
	// Android/iOS: hxflac is desktop-only, so a .flac file would be found but never decoded.
	public static var SOUND_EXTS:Array<String> = ['ogg', 'wav'];
	#end
	/** Primary extension, for code (and mods) that builds a file name by hand. */
	inline public static var SOUND_EXT = #if web "mp3" #else "ogg" #end;
	/** Primary video extension. Kept for code that builds a file name by hand. */
	inline public static var VIDEO_EXT = "mp4";
	/**
	 * Video extensions the engine looks for, in priority order. hxvlc decodes all
	 * three through libVLC, so a mod that only ships .webm used to be invisible:
	 * every lookup only ever asked for .mp4.
	 */
	public static var VIDEO_EXTS:Array<String> = ['mp4', 'webm', 'mkv'];

	public static function excludeAsset(key:String) {
		if (!dumpExclusions.contains(key))
			dumpExclusions.push(key);
	}

	public static var dumpExclusions:Array<String> = ['assets/shared/music/freakyMenu.$SOUND_EXT'];
	// haya I love you for the base cache dump I took to the max
	public static function clearUnusedMemory()
	{
		// clear non local assets in the tracked assets list
		for (key in currentTrackedAssets.keys())
		{
			// if it is not currently contained within the used local assets
			if (!localTrackedAssets.contains(key) && !dumpExclusions.contains(key))
			{
				destroyGraphic(currentTrackedAssets.get(key)); // get rid of the graphic
				currentTrackedAssets.remove(key); // and remove the key from local cache map
			}
		}

		// run the garbage collector for good measure lmfao
		System.gc();
	}

	// define the locally tracked assets
	public static var localTrackedAssets:Array<String> = [];

	@:access(flixel.system.frontEnds.BitmapFrontEnd._cache)
	public static function clearStoredMemory()
	{
		// clear anything not in the tracked assets list
		for (key in FlxG.bitmap._cache.keys())
		{
			if (!currentTrackedAssets.exists(key))
				destroyGraphic(FlxG.bitmap.get(key));
		}

		// clear all sounds that are cached
		for (key => asset in currentTrackedSounds)
		{
			if (!localTrackedAssets.contains(key) && !dumpExclusions.contains(key) && asset != null)
			{
				Assets.cache.clear(key);
				currentTrackedSounds.remove(key);
			}
		}
		// flags everything to be cleared out next unused memory clear
		localTrackedAssets = [];
		#if !html5 openfl.Assets.cache.clear("songs"); #end
	}

	public static function freeGraphicsFromMemory()
	{
		var protectedGfx:Array<FlxGraphic> = [];
		function checkForGraphics(spr:Dynamic)
		{
			try
			{
				var grp:Array<Dynamic> = Reflect.getProperty(spr, 'members');
				if(grp != null)
				{
					//trace('is actually a group');
					for (member in grp)
					{
						checkForGraphics(member);
					}
					return;
				}
			}

			//trace('check...');
			try
			{
				var gfx:FlxGraphic = Reflect.getProperty(spr, 'graphic');
				if(gfx != null)
				{
					protectedGfx.push(gfx);
					//trace('gfx added to the list successfully!');
				}
			}
			//catch(haxe.Exception) {}
		}

		for (member in FlxG.state.members)
			checkForGraphics(member);

		if(FlxG.state.subState != null)
			for (member in FlxG.state.subState.members)
				checkForGraphics(member);

		for (key in currentTrackedAssets.keys())
		{
			// if it is not currently contained within the used local assets
			if (!dumpExclusions.contains(key))
			{
				var graphic:FlxGraphic = currentTrackedAssets.get(key);
				if(!protectedGfx.contains(graphic))
				{
					destroyGraphic(graphic); // get rid of the graphic
					currentTrackedAssets.remove(key); // and remove the key from local cache map
					//trace('deleted $key');
				}
			}
		}
	}

	/**
	 * Drops the oldest cached images once the cache passes `assetCacheLimit`.
	 * Graphics the current state is using (`localTrackedAssets`) and dump exclusions are kept,
	 * so this only reclaims images left over from earlier songs, mods or screens.
	 * Returns how many graphics were freed.
	 */
	public static function trimAssetCache():Int
	{
		var keep:Int = assetCacheLimit;
		if(keep <= 0) return 0;

		var total:Int = 0;
		for (_ in currentTrackedAssets.keys()) total++;

		var dropped:Int = 0;
		var i:Int = 0;
		while(i < assetInsertOrder.length && total - dropped > keep)
		{
			var key:String = assetInsertOrder[i];
			if(currentTrackedAssets.exists(key) && !localTrackedAssets.contains(key) && !dumpExclusions.contains(key))
			{
				destroyGraphic(currentTrackedAssets.get(key));
				currentTrackedAssets.remove(key);
				assetInsertOrder.splice(i, 1);
				dropped++;
			}
			else i++;
		}
		return dropped;
	}

	inline static function destroyGraphic(graphic:FlxGraphic)
	{
		// free some gpu memory
		if (graphic != null && graphic.bitmap != null && graphic.bitmap.__texture != null)
			graphic.bitmap.__texture.dispose();
		FlxG.bitmap.remove(graphic);
	}

	static public var currentLevel:String;
	static public function setCurrentLevel(name:String)
		currentLevel = name.toLowerCase();

	public static function getPath(file:String, ?type:AssetType = TEXT, ?parentfolder:String, ?modsAllowed:Bool = true):String
	{
		#if MODS_ALLOWED
		if(modsAllowed)
		{
			var customFile:String = file;
			if (parentfolder != null) customFile = '$parentfolder/$file';

			var modded:String = modFolders(customFile);
			if(FileSystem.exists(modded)) return modded;
		}
		#end

		if (parentfolder != null)
			return getFolderPath(file, parentfolder);

		if (currentLevel != null && currentLevel != 'shared')
		{
			var levelPath = getFolderPath(file, currentLevel);
			if (OpenFlAssets.exists(levelPath, type))
				return levelPath;
		}
		return getSharedPath(file);
	}

	inline static public function getFolderPath(file:String, folder = "shared")
		return 'assets/$folder/$file';

	inline public static function getSharedPath(file:String = '')
		return 'assets/shared/$file';

	inline static public function txt(key:String, ?folder:String)
		return getPath('data/$key.txt', TEXT, folder, true);

	inline static public function xml(key:String, ?folder:String)
		return getPath('data/$key.xml', TEXT, folder, true);

	inline static public function json(key:String, ?folder:String)
		return getPath('data/$key.json', TEXT, folder, true);

	inline static public function srt(key:String, ?folder:String)
		return getPath(Language.getFileTranslation('data/$key') + '.srt', TEXT, folder, true);

	inline static public function shaderFragment(key:String, ?folder:String)
		return getPath('shaders/$key.frag', TEXT, folder, true);

	inline static public function shaderVertex(key:String, ?folder:String)
		return getPath('shaders/$key.vert', TEXT, folder, true);

	inline static public function lua(key:String, ?folder:String)
		return getPath('$key.lua', TEXT, folder, true);

	static public function video(key:String)
	{
		// A caller may hand us a full name ('cutscene.webm'); the probes below add
		// the extension themselves, so drop the one that is already there.
		key = stripVideoExt(key);

		#if MODS_ALLOWED
		var modFile:String = modsVideo(key);
		if(FileSystem.exists(modFile)) return modFile;
		#end
		// Try every container we can decode, not just .mp4. V-Slice ships some of
		// its cutscenes as .mkv and other engines as .webm.
		#if sys
		for (ext in VIDEO_EXTS)
		{
			var file:String = 'assets/videos/$key.$ext';
			if(FileSystem.exists(file)) return file;
		}
		#end
		return 'assets/videos/$key.$VIDEO_EXT';
	}

	/** Drops a known video extension from a name, so it can be probed again. */
	static public function stripVideoExt(name:String):String
	{
		if (name == null) return name;
		var lower:String = name.toLowerCase();
		for (ext in VIDEO_EXTS)
		{
			var suffix:String = '.$ext';
			if (lower.endsWith(suffix))
				return name.substr(0, name.length - suffix.length);
		}
		return name;
	}

	inline static public function sound(key:String, ?modsAllowed:Bool = true):Sound
		return returnSound('sounds/$key', null, modsAllowed);

	inline static public function music(key:String, ?modsAllowed:Bool = true):Sound
		return returnSound('music/$key', null, modsAllowed);

	inline static public function inst(song:String, ?modsAllowed:Bool = true):Sound
		return returnSound(instKey(song), 'songs', modsAllowed);

	inline static public function voices(song:String, postfix:String = null, ?modsAllowed:Bool = true):Sound
		return returnSound(voicesKey(song, postfix), 'songs', modsAllowed, false);

	static inline function instKey(song:String):String
		return '${formatToSongPath(song)}/Inst';

	static inline function voicesKey(song:String, postfix:String):String
		return postfix == null ? '${formatToSongPath(song)}/Voices' : '${formatToSongPath(song)}/Voices-$postfix';

	/** File `inst()` would load, without decoding it (StreamedSound plays it while it decodes). */
	inline static public function instPath(song:String, ?modsAllowed:Bool = true):String
		return findSoundPath(instKey(song), 'songs', modsAllowed);

	/** File `voices()` would load, without decoding it. */
	inline static public function voicesPath(song:String, postfix:String = null, ?modsAllowed:Bool = true):String
		return findSoundPath(voicesKey(song, postfix), 'songs', modsAllowed);

	inline static public function soundRandom(key:String, min:Int, max:Int, ?modsAllowed:Bool = true)
		return sound(key + FlxG.random.int(min, max), modsAllowed);

	public static var currentTrackedAssets:Map<String, FlxGraphic> = [];
	/** Opt-in: images kept cached before the oldest unused ones are dropped. 0 (default) never evicts. */
	public static var assetCacheLimit:Int = 0;
	static var assetInsertOrder:Array<String> = [];
	static public function image(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxGraphic
	{
		key = Language.getFileTranslation('images/$key') + '.png';
		var bitmap:BitmapData = null;
		if (currentTrackedAssets.exists(key))
		{
			//Push only new keys: this runs on every cache hit, and the cleanup passes
			//scan this array, so duplicates made them slower over a long session.
			if(!localTrackedAssets.contains(key)) localTrackedAssets.push(key);
			return currentTrackedAssets.get(key);
		}
		return cacheBitmap(key, parentFolder, bitmap, allowGPU);
	}

	public static function cacheBitmap(key:String, ?parentFolder:String = null, ?bitmap:BitmapData, ?allowGPU:Bool = true):FlxGraphic
	{
		if (bitmap == null)
		{
			var file:String = getPath(key, IMAGE, parentFolder, true);
			#if MODS_ALLOWED
			if (FileSystem.exists(file))
				bitmap = BitmapData.fromFile(file);
			else #end if (OpenFlAssets.exists(file, IMAGE))
				bitmap = OpenFlAssets.getBitmapData(file);

			if (bitmap == null)
			{
				trace('Bitmap not found: $file | key: $key');
				return null;
			}
		}

		if (allowGPU && ClientPrefs.data.cacheOnGPU && bitmap.image != null)
		{
			bitmap.lock();
			if (bitmap.__texture == null)
			{
				bitmap.image.premultiplied = true;
				bitmap.getTexture(FlxG.stage.context3D);
			}
			bitmap.getSurface();
			bitmap.disposeImage();
			bitmap.image.data = null;
			bitmap.image = null;
			bitmap.readable = true;
		}

		var graph:FlxGraphic = FlxGraphic.fromBitmapData(bitmap, false, key);
		graph.persist = true;
		graph.destroyOnNoUse = false;

		currentTrackedAssets.set(key, graph);
		localTrackedAssets.push(key);
		if(assetCacheLimit > 0)
		{
			if(!assetInsertOrder.contains(key)) assetInsertOrder.push(key);
			trimAssetCache();
		}
		return graph;
	}

	inline static public function getTextFromFile(key:String, ?ignoreMods:Bool = false):String
	{
		var path:String = getPath(key, TEXT, !ignoreMods);
		#if sys
		if (FileSystem.exists(path)) return File.getContent(path);
		#end
		// Loose files are not always beside the executable (embedded builds, a different
		// working directory). Fall back to the packaged assets so JSON such as an atlas'
		// Animation.json still loads instead of returning null.
		return (OpenFlAssets.exists(path, TEXT)) ? OpenFlAssets.getText(path) : null;
	}

	inline static public function font(key:String)
	{
		var folderKey:String = Language.getFileTranslation('fonts/$key');
		#if MODS_ALLOWED
		var file:String = modFolders(folderKey);
		if(FileSystem.exists(file)) return file;
		#end
		return 'assets/$folderKey';
	}

	public static function fileExists(key:String, type:AssetType, ?ignoreMods:Bool = false, ?parentFolder:String = null)
	{
		#if MODS_ALLOWED
		if(!ignoreMods)
		{
			var modKey:String = key;
			if(parentFolder == 'songs') modKey = 'songs/$key';

			for(mod in Mods.getGlobalMods())
				if (FileSystem.exists(mods('$mod/$modKey')))
					return true;

			if (FileSystem.exists(mods(Mods.currentModDirectory + '/' + modKey)) || FileSystem.exists(mods(modKey)))
				return true;
		}
		#end
		return (OpenFlAssets.exists(getPath(key, type, parentFolder, false)));
	}

	static public function getAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var useMod = false;
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);

		var myXml:Dynamic = getPath('images/$key.xml', TEXT, parentFolder, true);
		if(OpenFlAssets.exists(myXml) #if MODS_ALLOWED || (FileSystem.exists(myXml) && (useMod = true)) #end )
		{
			#if MODS_ALLOWED
			return FlxAtlasFrames.fromSparrow(imageLoaded, (useMod ? File.getContent(myXml) : myXml));
			#else
			return FlxAtlasFrames.fromSparrow(imageLoaded, myXml);
			#end
		}
		else
		{
			var myJson:Dynamic = getPath('images/$key.json', TEXT, parentFolder, true);
			if(OpenFlAssets.exists(myJson) #if MODS_ALLOWED || (FileSystem.exists(myJson) && (useMod = true)) #end )
			{
				#if MODS_ALLOWED
				return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (useMod ? File.getContent(myJson) : myJson));
				#else
				return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, myJson);
				#end
			}
		}
		return getPackerAtlas(key, parentFolder);
	}
	
	static public function getMultiAtlas(keys:Array<String>, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		
		var parentFrames:FlxAtlasFrames = Paths.getAtlas(keys[0].trim());
		if(keys.length > 1)
		{
			var original:FlxAtlasFrames = parentFrames;
			parentFrames = new FlxAtlasFrames(parentFrames.parent);
			parentFrames.addAtlas(original, true);
			for (i in 1...keys.length)
			{
				var extraFrames:FlxAtlasFrames = Paths.getAtlas(keys[i].trim(), parentFolder, allowGPU);
				if(extraFrames != null)
					parentFrames.addAtlas(extraFrames, true);
			}
		}
		return parentFrames;
	}

	inline static public function getSparrowAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		if(key.contains('psychic')) trace(key, parentFolder, allowGPU);
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		#if MODS_ALLOWED
		var xmlExists:Bool = false;

		var xml:String = modsXml(key);
		if(FileSystem.exists(xml)) xmlExists = true;

		return FlxAtlasFrames.fromSparrow(imageLoaded, (xmlExists ? File.getContent(xml) : getPath(Language.getFileTranslation('images/$key') + '.xml', TEXT, parentFolder)));
		#else
		return FlxAtlasFrames.fromSparrow(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.xml', TEXT, parentFolder));
		#end
	}

	inline static public function getPackerAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		#if MODS_ALLOWED
		var txtExists:Bool = false;
		
		var txt:String = modsTxt(key);
		if(FileSystem.exists(txt)) txtExists = true;

		return FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, (txtExists ? File.getContent(txt) : getPath(Language.getFileTranslation('images/$key') + '.txt', TEXT, parentFolder)));
		#else
		return FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.txt', TEXT, parentFolder));
		#end
	}

	inline static public function getAsepriteAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		#if MODS_ALLOWED
		var jsonExists:Bool = false;

		var json:String = modsImagesJson(key);
		if(FileSystem.exists(json)) jsonExists = true;

		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (jsonExists ? File.getContent(json) : getPath(Language.getFileTranslation('images/$key') + '.json', TEXT, parentFolder)));
		#else
		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.json', TEXT, parentFolder));
		#end
	}

	inline static public function formatToSongPath(path:String) {
		final invalidChars = ~/[~&;:<>#\s]/g;
		final hideChars = ~/[.,'"%?!]/g;

		return hideChars.replace(invalidChars.replace(path, '-'), '').trim().toLowerCase();
	}

	/**
	 * First extension in `SOUND_EXTS` that actually exists for `key`, or null.
	 * Anything that needs to know whether a sound is there should ask this instead
	 * of guessing that it ends in the primary extension.
	 */
	public static function findSoundPath(key:String, ?path:String, ?modsAllowed:Bool = true):String
	{
		var translated:String = Language.getFileTranslation(key);
		for (ext in SOUND_EXTS)
		{
			var file:String = getPath('$translated.$ext', SOUND, path, modsAllowed);
			#if sys
			if(FileSystem.exists(file)) return file;
			#else
			if(OpenFlAssets.exists(file, SOUND)) return file;
			#end
		}
		return null;
	}

	inline public static function soundExists(key:String, ?path:String, ?modsAllowed:Bool = true):Bool
		return findSoundPath(key, path, modsAllowed) != null;

	/**
	 * Whether the engine can decode this file as FLAC. hxflac only builds on desktop, and
	 * FLAC is only offered in `SOUND_EXTS` there, so nothing else can reach a FLAC file.
	 */
	public static function isFlac(file:String):Bool
	{
		#if desktop
		return file != null && file.toLowerCase().endsWith('.flac');
		#else
		return false;
		#end
	}

	/**
	 * Loads a sound file, fully decoded. FLAC goes through hxflac because Lime's decoder has
	 * none; everything else goes through Lime. Song-length audio uses StreamedSound instead.
	 */
	public static function loadSoundFile(file:String):Sound
	{
		#if desktop
		if(isFlac(file)) return hxflac.FLACHelper.toOpenFL(File.getBytes(file));
		#end
		return Sound.fromFile(file);
	}

	public static var currentTrackedSounds:Map<String, Sound> = [];
	public static function returnSound(key:String, ?path:String, ?modsAllowed:Bool = true, ?beepOnNull:Bool = true)
	{
		var file:String = findSoundPath(key, path, modsAllowed);
		var sound:Sound = null;

		if(file != null)
		{
			if(currentTrackedSounds.exists(file))
				sound = currentTrackedSounds.get(file);
			else
			{
				#if sys
				sound = loadSoundFile(file);
				#else
				if(OpenFlAssets.exists(file, SOUND)) sound = OpenFlAssets.getSound(file);
				#end

				if(sound != null) currentTrackedSounds.set(file, sound);
			}
			if(!localTrackedAssets.contains(file)) localTrackedAssets.push(file);
		}

		if(sound != null) return sound;
		if(!beepOnNull) return null;

		trace('SOUND NOT FOUND: $key, PATH: $path');
		FlxG.log.error('SOUND NOT FOUND: $key, PATH: $path');
		return FlxAssets.getSound('flixel/sounds/beep');
	}

	#if MODS_ALLOWED
	inline static public function mods(key:String = '')
		return 'mods/' + key;

	inline static public function modsJson(key:String)
		return modFolders('data/' + key + '.json');

	/** First mod file for `key` in any video container, or the .mp4 fallback path. */
	static public function modsVideo(key:String)
	{
		key = stripVideoExt(key);
		for (ext in VIDEO_EXTS)
		{
			var file:String = modFolders('videos/' + key + '.' + ext);
			if(FileSystem.exists(file)) return file;
		}
		return modFolders('videos/' + key + '.' + VIDEO_EXT);
	}

	inline static public function modsSounds(path:String, key:String)
		return modFolders(path + '/' + key + '.' + SOUND_EXT);

	inline static public function modsImages(key:String)
		return modFolders('images/' + key + '.png');

	inline static public function modsXml(key:String)
		return modFolders('images/' + key + '.xml');

	inline static public function modsTxt(key:String)
		return modFolders('images/' + key + '.txt');

	inline static public function modsImagesJson(key:String)
		return modFolders('images/' + key + '.json');

	static public function modFolders(key:String)
	{
		if(Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
		{
			var fileToCheck:String = mods(Mods.currentModDirectory + '/' + key);
			if(FileSystem.exists(fileToCheck))
				return fileToCheck;
		}

		for(mod in Mods.getGlobalMods())
		{
			var fileToCheck:String = mods(mod + '/' + key);
			if(FileSystem.exists(fileToCheck))
				return fileToCheck;
		}
		return 'mods/' + key;
	}
	#end

	#if flxanimate
	public static function loadAnimateAtlas(spr:FlxAnimate, folderOrImg:Dynamic, spriteJson:Dynamic = null, animationJson:Dynamic = null)
	{
		var changedAnimJson = false;
		var changedAtlasJson = false;
		var changedImage = false;
		
		if(spriteJson != null)
		{
			changedAtlasJson = true;
			spriteJson = File.getContent(spriteJson);
		}

		if(animationJson != null) 
		{
			changedAnimJson = true;
			animationJson = File.getContent(animationJson);
		}

		// is folder or image path
		if(Std.isOfType(folderOrImg, String))
		{
			var originalPath:String = folderOrImg;
			for (i in 0...10)
			{
				var st:String = '$i';
				if(i == 0) st = '';

				if(!changedAtlasJson)
				{
					spriteJson = getTextFromFile('images/$originalPath/spritemap$st.json');
					if(spriteJson != null)
					{
						//trace('found Sprite Json');
						changedImage = true;
						changedAtlasJson = true;
						folderOrImg = image('$originalPath/spritemap$st');
						break;
					}
				}
				else if(fileExists('images/$originalPath/spritemap$st.png', IMAGE))
				{
					//trace('found Sprite PNG');
					changedImage = true;
					folderOrImg = image('$originalPath/spritemap$st');
					break;
				}
			}

			if(!changedImage)
			{
				//trace('Changing folderOrImg to FlxGraphic');
				changedImage = true;
				folderOrImg = image(originalPath);
			}

			if(!changedAnimJson)
			{
				//trace('found Animation Json');
				changedAnimJson = true;
				animationJson = getTextFromFile('images/$originalPath/Animation.json');
			}
		}

		//trace(folderOrImg);
		//trace(spriteJson);
		//trace(animationJson);
		spr.loadAtlasEx(folderOrImg, spriteJson, animationJson);

		// Animate's clipped layers and filters are drawn through a render-to-texture path that
		// null-refs on draw (Spaghetti's GF has nine clipped layers and took the song down on
		// its first frame), so every atlas is drawn without them.
		if(spr.anim != null && spr.anim.metadata != null)
			spr.anim.metadata.skipFilters = true;
	}
	#end
}
