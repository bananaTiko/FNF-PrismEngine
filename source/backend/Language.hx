package backend;

class Language
{
	public static var defaultLangName:String = 'English (US)'; //en-US

	//Set by a language file when the bitmap alphabet can't draw its script (Cyrillic, Japanese, Korean...)
	//Alphabet switches to rendering with this TTF instead of the alphabet atlas
	public static var alphabetFont:String = null;
	#if TRANSLATIONS_ALLOWED
	private static var phrases:Map<String, String> = [];
	#end

	public static function reloadPhrases()
	{
		#if TRANSLATIONS_ALLOWED
		var langFile:String = ClientPrefs.data.language;
		var loadedText:Array<String> = Mods.mergeAllTextsNamed('data/$langFile.lang');
		//trace(loadedText);

		// The save can name a pack that an update removed, with its art already gone.
		// Loading it would leave the game with missing images, so go back to English.
		if(!assetsExist(loadedText.join('\n')))
		{
			ClientPrefs.data.language = ClientPrefs.defaultData.language;
			loadedText = Mods.mergeAllTextsNamed('data/' + ClientPrefs.data.language + '.lang');
		}

		phrases.clear();
		var hasPhrases:Bool = false;
		for (num => phrase in loadedText)
		{
			phrase = phrase.trim();
			if(num < 1 && !phrase.contains(':'))
			{
				//First line ignores formatting and shit if the line doesn't have ":" because its language_name
				phrases.set('language_name', phrase.trim());
				continue;
			}

			if(phrase.length < 4 || phrase.startsWith('//')) continue; 

			var n:Int = phrase.indexOf(':');
			if(n < 0) continue;

			var key:String = phrase.substr(0, n).trim().toLowerCase();

			var value:String = phrase.substr(n);
			n = value.indexOf('"');
			if(n < 0) continue;

			//trace("Mapped to " + key);
			phrases.set(key, value.substring(n+1, value.lastIndexOf('"')).replace('\\n', '\n'));
			hasPhrases = true;
		}

		if(!hasPhrases) ClientPrefs.data.language = ClientPrefs.defaultData.language;

		alphabetFont = phrases.get('alphabet_font');
		
		var alphaPath:String = getFileTranslation('images/alphabet');
		if(alphaPath.startsWith('images/')) alphaPath = alphaPath.substr('images/'.length);
		var pngPos:Int = alphaPath.indexOf('.png');
		if(pngPos > -1) alphaPath = alphaPath.substring(0, pngPos);
		AlphaCharacter.loadAlphabetData(alphaPath);
		#else
		AlphaCharacter.loadAlphabetData();
		#end
	}

	/**
	 * True when every image a language file points at is in this build. The asset copy
	 * never deletes, so an update can leave an old `.lang` behind with no art next to it,
	 * and picking that pack crashes the game. Targets without a file system trust the pack.
	 */
	public static function assetsExist(text:String):Bool
	{
		#if sys
		if(text == null) return false;

		for (line in text.split('\n'))
		{
			line = line.trim();
			if(line.length < 4 || line.startsWith('//')) continue;

			var n:Int = line.indexOf(':');
			if(n < 0) continue;

			var value:String = line.substr(n);
			var open:Int = value.indexOf('"');
			if(open < 0) continue;

			var path:String = value.substring(open + 1, value.lastIndexOf('"')).trim();
			if(!path.startsWith('images/')) continue;
			if(path.endsWith('.png') || path.endsWith('.xml') || path.endsWith('.json')) continue;

			var image:String = '$path.png';
			var file:String = Paths.getPath(image, openfl.utils.AssetType.IMAGE);
			if(!sys.FileSystem.exists(file) && !Paths.fileExists(image, openfl.utils.AssetType.IMAGE)) return false;
		}
		#end
		return true;
	}

	inline public static function getPhrase(key:String, ?defaultPhrase:String, values:Array<Dynamic> = null):String
	{
		#if TRANSLATIONS_ALLOWED
		//trace(formatKey(key));
		var str:String = phrases.get(formatKey(key));
		if(str == null) str = defaultPhrase;
		#else
		var str:String = defaultPhrase;
		#end

		if(str == null)
			str = key;
		
		if(values != null)
			for (num => value in values)
				str = str.replace('{${num+1}}', value);

		return str;
	}

	// More optimized for file loading
	inline public static function getFileTranslation(key:String)
	{
		#if TRANSLATIONS_ALLOWED
		var str:String = phrases.get(key.trim().toLowerCase());
		if(str != null) key = str;
		#end
		return key;
	}
	
	#if TRANSLATIONS_ALLOWED
	inline static private function formatKey(key:String)
	{
		final hideChars = ~/[~&\\\/;:<>#.,'"%?!]/g;
		return hideChars.replace(key.replace(' ', '_'), '').toLowerCase().trim();
	}
	#end

	#if LUA_ALLOWED
	public static function addLuaCallbacks(lua:State) {
		Lua_helper.add_callback(lua, "getTranslationPhrase", function(key:String, ?defaultPhrase:String, ?values:Array<Dynamic> = null) {
			return getPhrase(key, defaultPhrase, values);
		});

		Lua_helper.add_callback(lua, "getFileTranslation", function(key:String) {
			return getFileTranslation(key);
		});
	}
	#end
}