package options;

import openfl.utils.Assets;

class LanguageSubState extends MusicBeatSubstate
{
	#if TRANSLATIONS_ALLOWED
	var grpLanguages:FlxTypedGroup<Alphabet> = new FlxTypedGroup<Alphabet>();
	var languages:Array<String> = [];
	var displayLanguages:Map<String, String> = [];
	var curSelected:Int = 0;
	public function new()
	{
		super();

		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFFea71fd;
		bg.antialiasing = ClientPrefs.data.antialiasing;
		backend.MusicBeatState.coverScreen(bg);
		add(bg);
		add(grpLanguages);

		languages.push(ClientPrefs.defaultData.language); //English (US)
		displayLanguages.set(ClientPrefs.defaultData.language, Language.defaultLangName);
		var directories:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'data/');
		for (directory in directories)
		{
			for (file in FileSystem.readDirectory(directory))
			{
				if(file.toLowerCase().endsWith('.lang'))
				{
					var langFile:String = file.substring(0, file.length - '.lang'.length).trim();
					var path:String = '$directory/$file';
					#if MODS_ALLOWED 
					var txt:String = File.getContent(path);
					#else
					var txt:String = Assets.getText(path);
					#end

					// A pack an update removed can leave its .lang behind with no art. Listing it
					// only makes the menu longer, and picking it crashes the game.
					if(!Language.assetsExist(txt)) continue;

					if(!languages.contains(langFile))
						languages.push(langFile);

					if(!displayLanguages.exists(langFile))
					{
						var id:Int = txt.indexOf('\n');
						if(id > 0) //language display name shouldnt be an empty string or null
						{
							var name:String = txt.substr(0, id).trim();
							if(!name.contains(':')) displayLanguages.set(langFile, name);
						}
						else if(txt.trim().length > 0 && !txt.contains(':')) displayLanguages.set(langFile, txt.trim());
					}
				}
			}
		}

		languages.sort(function(a:String, b:String)
		{
			a = (displayLanguages.exists(a) ? displayLanguages.get(a) : a).toLowerCase();
			b = (displayLanguages.exists(b) ? displayLanguages.get(b) : b).toLowerCase();
			if (a < b) return -1;
			else if (a > b) return 1;
			return 0;
		});

		//trace(ClientPrefs.data.language);
		curSelected = languages.indexOf(ClientPrefs.data.language);
		if(curSelected < 0)
		{
			//trace('Language not found: ' + ClientPrefs.data.language);
			ClientPrefs.data.language = ClientPrefs.defaultData.language;
			curSelected = Std.int(Math.max(0, languages.indexOf(ClientPrefs.data.language)));
		}

		for (num => lang in languages)
		{
			var text:Alphabet = new Alphabet(0, 300, displayNameFor(lang), true);
			text.isMenuItem = true;
			text.targetY = num;
			text.changeX = false;
			text.distancePerItem.y = 100;
			if(languages.length < 7)
			{
				text.changeY = false;
				text.screenCenter(Y);
				text.y += (100 * (num - (languages.length / 2))) + 45;
			}
			text.screenCenter(X);
			grpLanguages.add(text);
		}
		changeSelected();
	}

	/**
	 * The bitmap alphabet only carries the Latin set, so fold accents and drop anything else
	 * it cannot draw. A name that is still undrawable falls back to the language code,
	 * which is always ASCII, instead of switching the whole entry to a plain font.
	 */
	function displayNameFor(lang:String):String
	{
		var name:String = displayLanguages.exists(lang) ? displayLanguages.get(lang) : lang;
		if(name == null || name.length < 1) name = lang;
		if(Alphabet.usesFont()) return name; // the selected language's own font can draw it

		var folded:String = foldLatin(name);
		if(folded.length > 0 && Alphabet.canDrawAll(folded)) return folded;
		return lang;
	}

	static function foldLatin(text:String):String
	{
		var out:StringBuf = new StringBuf();
		for (i in 0...text.length)
		{
			var character:String = text.charAt(i);
			var lower:String = character.toLowerCase();
			if(FOLD.exists(lower))
			{
				out.add(FOLD.get(lower));
				continue;
			}
			if(AlphaCharacter.allLetters == null || AlphaCharacter.allLetters.exists(lower)) out.add(character);
			else out.add(' '); // parentheses, non-Latin scripts, anything the alphabet lacks
		}
		return StringTools.trim(~/\s+/g.replace(out.toString(), ' '));
	}

	static var FOLD:Map<String, String> = [
		'á'=>'a', 'à'=>'a', 'â'=>'a', 'ä'=>'a', 'ã'=>'a', 'å'=>'a', 'ā'=>'a', 'ă'=>'a', 'ą'=>'a',
		'ç'=>'c', 'ć'=>'c', 'č'=>'c', 'ď'=>'d', 'đ'=>'d',
		'é'=>'e', 'è'=>'e', 'ê'=>'e', 'ë'=>'e', 'ě'=>'e', 'ę'=>'e', 'ė'=>'e', 'ğ'=>'g',
		'í'=>'i', 'ì'=>'i', 'î'=>'i', 'ï'=>'i', 'ī'=>'i', 'į'=>'i', 'ı'=>'i',
		'ł'=>'l', 'ñ'=>'n', 'ń'=>'n', 'ň'=>'n',
		'ó'=>'o', 'ò'=>'o', 'ô'=>'o', 'ö'=>'o', 'õ'=>'o', 'ø'=>'o', 'ō'=>'o', 'ő'=>'o',
		'ř'=>'r', 'ś'=>'s', 'š'=>'s', 'ş'=>'s', 'ș'=>'s', 'ß'=>'ss',
		'ť'=>'t', 'ț'=>'t', 'ú'=>'u', 'ù'=>'u', 'û'=>'u', 'ü'=>'u', 'ū'=>'u', 'ů'=>'u', 'ű'=>'u', 'ų'=>'u',
		'ý'=>'y', 'ÿ'=>'y', 'ž'=>'z', 'ź'=>'z', 'ż'=>'z'
	];

	var changedLanguage:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);

		var mult:Int = (FlxG.keys.pressed.SHIFT) ? 4 : 1;
		if(controls.UI_UP_P)
			changeSelected(-1 * mult);
		if(controls.UI_DOWN_P)
			changeSelected(1 * mult);
		if(FlxG.mouse.wheel != 0)
			changeSelected(FlxG.mouse.wheel * mult);

		if(controls.BACK)
		{
			if(changedLanguage)
			{
				FlxTransitionableState.skipNextTransIn = true;
				FlxTransitionableState.skipNextTransOut = true;
				MusicBeatState.resetState();
			}
			else close();
			FlxG.sound.play(Paths.sound('cancelMenu'));
		}

		if(controls.ACCEPT)
		{
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
			ClientPrefs.data.language = languages[curSelected];
			//trace(ClientPrefs.data.language);
			ClientPrefs.saveSettings();
			Language.reloadPhrases();
			changedLanguage = true;
		}
	}

	function changeSelected(change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, languages.length-1);
		for (num => lang in grpLanguages)
		{
			lang.targetY = num - curSelected;
			lang.alpha = 0.6;
			if(num == curSelected) lang.alpha = 1;
		}
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
	}
	#end
}