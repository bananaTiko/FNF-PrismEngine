package states;

import backend.WeekData;
import backend.StreamedSound;
import backend.Highscore;
import backend.PlayStats;
import backend.Song;

import objects.HealthIcon;
import objects.MusicPlayer;

import options.GameplayChangersSubstate;
import substates.ResetScoreSubState;

import flixel.math.FlxMath;
import flixel.util.FlxDestroyUtil;

import openfl.utils.Assets;

import haxe.Json;

class FreeplayState extends MusicBeatState
{
	var songs:Array<SongMetadata> = [];

	var selector:FlxText;
	private static var curSelected:Int = 0;
	var lerpSelected:Float = 0;
	var curDifficulty:Int = -1;
	private static var lastDifficultyName:String = Difficulty.getDefault();

	var scoreBG:FlxSprite;
	var scoreText:FlxText;
	var diffText:FlxText;
	var lerpScore:Int = 0;
	var lerpRating:Float = 0;
	var intendedScore:Int = 0;
	var intendedRating:Float = 0;

	private var grpSongs:FlxTypedGroup<Alphabet>;
	private var curPlaying:Bool = false;

	private var iconArray:Array<HealthIcon> = [];

	var bg:FlxSprite;
	var intendedColor:Int;

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	var bottomString:String;
	var bottomText:FlxText;
	var bottomBG:FlxSprite;

	var player:MusicPlayer;

	//Mic'd Up-style spinning disc, with a Plus-style song card in front of it
	var disc:FlxSprite;
	var cardSlideTargets:Array<FlxSprite> = [];
	var cardSlideBaseX:Array<Float> = [];
	var lastCardSongKey:String = '';
	var cardBG:FlxSprite;
	var cardTitle:FlxText;
	var cardInfo:FlxText;
	var cardFav:FlxText;

	//Full song list, plus the filtered/sorted view that's actually drawn
	var allSongs:Array<SongMetadata> = [];
	var searchBox:PsychUIInputText;
	var searchBG:FlxSprite;
	var searchBorder:FlxSprite;
	var searchIcon:FlxText;
	var searchPlaceholder:FlxText;
	var searchWasTyping:Bool = false;
	var searchFocusedShown:Bool = false;
	//Row offsets cached when the list is built, so the per-frame walk never reads
	//distancePerItem per row.
	var rowXStep:Array<Float> = [];
	var rowYStep:Array<Float> = [];
	//What the score line currently shows, so it is only rebuilt when it moves.
	var drawnScore:Int = -1;
	var drawnRating:Float = -1;
	var sortText:FlxText;
	var favText:FlxText;
	var noResultsText:FlxText;
	static var sortModes:Array<String> = ['Name', 'Week', 'Favourites', 'Recent'];
	//How the visible list is split into headed groups. 'Default' keeps the mix sections,
	//the other two re-group the whole list. FPO calls this `groupSongsBy`; its fourth
	//entry, Character Mix, needs characters_weeks data this tree does not have.
	static var groupingModes:Array<String> = ['Default', 'Alphabetically', 'Modpack'];

	//Freeplay is split into mixes; each one shows its own sections. Both come from
	//data/freeplay-sections.json, which mods can extend (see docs/freeplay-sections.md).
	static var mixNames:Array<String> = [];
	static var mixCategories:Array<Array<String>> = [];
	static var curMix:Int = 0;
	var mixTabs:Array<FlxText> = [];

	//The list is split into these sections with a heading above each one, so it stops being
	//one long scroll.
	static var freeplayCategories:Array<String> = [];
	static var songOrder:Array<String> = [];
	static var songCategories:Map<String, String> = [];
	static var sectionsLoaded:Bool = false;

	//The erect mixes aren't their own rows: a song's erect chart is picked with the
	//difficulty (Hard -> Erect -> Nightmare), the same way V-Slice does it. The list
	//only contains those entries once an erect difficulty is selected.
	static var erectSongs:Map<String, String> = [];

	/**
	 * Builds the stock mixes/sections, then merges every `data/freeplay-sections.json` the
	 * game can see (base game, the mods folder, each enabled mod). The files only describe
	 * what they add - a section, songs in an existing section, or a whole new mix - so a mod
	 * never has to copy the stock list. See `docs/freeplay-sections.md` for the format.
	 */
	static function buildSongTable():Void
	{
		if (sectionsLoaded) return;
		sectionsLoaded = true;

		mixNames = ['BF MIXES', 'PICO MIXES'];
		mixCategories = [['BF Mixes'], ['Pico Mixes']];
		freeplayCategories = ['BF Mixes', 'Pico Mixes'];

		addSongTable('BF Mixes', [
			'tutorial', 'bopeebo', 'fresh', 'dad battle', 'spookeez', 'south', 'monster',
			'pico', 'philly nice', 'blammed', 'satin panties', 'high', 'milf',
			'cocoa', 'eggnog', 'winter horrorland', 'senpai', 'roses', 'thorns',
			'ugh', 'guns', 'stress', 'spaghetti', 'darnell (bf mix)', 'lit up (bf mix)'
		]);

		addSongTable('Pico Mixes', [
			'bopeebo (pico mix)', 'fresh (pico mix)', 'dad battle (pico mix)', 'spookeez (pico mix)',
			'south (pico mix)', 'pico (pico mix)', 'philly nice (pico mix)', 'blammed (pico mix)',
			'cocoa (pico mix)', 'eggnog (pico mix)', 'senpai (pico mix)', 'roses (pico mix)',
			'ugh (pico mix)', 'guns (pico mix)', 'stress (pico mix)',
			'darnell', 'lit up', '2hot', 'blazin'
		]);

		//Same search order the weeks use: base game, then the mods folder, then each enabled mod.
		var directories:Array<String> = [Paths.getSharedPath()];
		#if MODS_ALLOWED
		directories.push(Paths.mods());
		for (mod in Mods.parseList().enabled)
			directories.push(Paths.mods(mod + '/'));
		#end

		for (directory in directories)
		{
			var path:String = directory + 'data/freeplay-sections.json';
			var raw:String = readSectionsFile(path);
			if (raw == null || raw.length < 1) continue;

			try
				applySectionData(tjson.TJSON.parse(raw))
			catch (e:Dynamic)
				FlxG.log.warn('Could not parse freeplay sections in $path: $e');
		}
	}

	static function addSongTable(category:String, names:Array<String>):Void
	{
		for (name in names)
			addSongEntry(category, name);
	}

	static function readSectionsFile(path:String):String
	{
		try
		{
			#if sys
			if (!FileSystem.exists(path)) return null;
			return File.getContent(path);
			#else
			return Assets.getText(path);
			#end
		}
		catch (e:Dynamic)
		{
			FlxG.log.warn('Could not read freeplay sections from $path: $e');
			return null;
		}
	}

	static function applySectionData(data:Dynamic):Void
	{
		if (data == null) return;

		var sections:Array<Dynamic> = data.sections;
		if (sections != null)
		{
			for (section in sections)
			{
				var name:String = section.name;
				if (name == null || name.length < 1) continue;

				if (!freeplayCategories.contains(name)) freeplayCategories.push(name);

				//A section can name its own mix, so a mod doesn't have to edit the mix block.
				var mixName:String = section.mix;
				if (mixName != null && mixName.length > 0) addSectionToMix(mixName, name);

				var songList:Array<Dynamic> = section.songs;
				if (songList == null) continue;
				for (song in songList)
					addSongEntry(name, Std.string(song).toLowerCase());
			}
		}

		var mixes:Array<Dynamic> = data.mixes;
		if (mixes == null) return;
		for (mix in mixes)
		{
			var mixName:String = mix.name;
			if (mixName == null || mixName.length < 1) continue;

			var sectionList:Array<Dynamic> = mix.sections;
			if (sectionList == null) continue;
			for (section in sectionList)
				addSectionToMix(mixName, Std.string(section));
		}
	}

	static function addSectionToMix(mixName:String, section:String):Void
	{
		var index:Int = mixNames.indexOf(mixName);
		if (index < 0)
		{
			mixNames.push(mixName);
			mixCategories.push([]);
			index = mixNames.length - 1;
		}

		if (!mixCategories[index].contains(section)) mixCategories[index].push(section);
		if (!freeplayCategories.contains(section)) freeplayCategories.push(section);
	}

	/** Adds a song to a section's order, keeping the first section that claims it. */
	static function addSongEntry(category:String, name:String):Void
	{
		if (name == null || name.length < 1 || songOrder.contains(name)) return;

		songOrder.push(name);
		songCategories.set(name, category);

		if (isErectVariant(name)) registerErectVariant(name);
	}

	static inline function isErectVariant(name:String):Bool
	{
		return name != null && name.toLowerCase().endsWith(' erect');
	}

	static function registerErectVariant(name:String):Void
	{
		var base:String = name.substr(0, name.length - ' erect'.length);
		erectSongs.set(base.toLowerCase(), name);
	}

	//The erect chart a song can switch to, if it has one.
	static function getErectName(songName:String):String
	{
		return (songName == null) ? null : erectSongs.get(songName.toLowerCase());
	}

	static function isErectDifficulty(diff:Int):Bool
	{
		var diffName:String = Difficulty.getString(diff, false);
		return diffName == 'Erect' || diffName == 'Nightmare';
	}

	//The chart a song actually plays at the given difficulty.
	static function chartSongName(song:SongMetadata, diff:Int):String
	{
		var erectName:String = getErectName(song.songName);
		if (erectName != null && isErectDifficulty(diff)) return erectName;
		return song.songName;
	}

	function currentChartSongName():String
	{
		if (songs.length < 1 || curSelected < 0 || curSelected >= songs.length) return '';
		return chartSongName(songs[curSelected], curDifficulty);
	}
	static inline var CATEGORY_GAP:Float = 95;
	var grpCategories:FlxTypedGroup<Alphabet> = null;
	var categoryNames:Array<String> = [];
	var categoryFirst:Array<Int> = [];
	var songGroups:Array<Int> = [];

	override function create()
	{
		//Paths.clearStoredMemory();
		//Paths.clearUnusedMemory();
		
		persistentUpdate = true;
		PlayState.isStoryMode = false;
		buildSongTable();
		WeekData.reloadWeekFiles(false);

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		if(WeekData.weeksList.length < 1)
		{
			FlxTransitionableState.skipNextTransIn = true;
			persistentUpdate = false;
			MusicBeatState.switchState(new states.ErrorState(Language.getPhrase('freeplay_no_weeks',
				'NO WEEKS ADDED FOR FREEPLAY\n\nPress ACCEPT to go to the Week Editor Menu.\nPress BACK to return to Main Menu.'),
				function() MusicBeatState.switchState(new states.editors.WeekEditorState()),
				function() MusicBeatState.switchState(new states.MainMenuState())));
			return;
		}

		for (i in 0...WeekData.weeksList.length)
		{
			if(weekIsLocked(WeekData.weeksList[i])) continue;

			var leWeek:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
			var leSongs:Array<String> = [];
			var leChars:Array<String> = [];

			for (j in 0...leWeek.songs.length)
			{
				leSongs.push(leWeek.songs[j][0]);
				leChars.push(leWeek.songs[j][1]);
			}

			WeekData.setDirectoryFromWeek(leWeek);
			for (song in leWeek.songs)
			{
				var colors:Array<Int> = song[2];
				if(colors == null || colors.length < 3)
				{
					colors = [146, 113, 253];
				}
				addSong(song[0], i, song[1], FlxColor.fromRGB(colors[0], colors[1], colors[2]));
			}
		}
		Mods.loadTopMod();

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		//Wide windows are wider than the menu art, so cover the screen with it
		//instead of centering it unscaled and leaving bars.
		add(bg);
		MusicBeatState.coverScreen(bg);

		createSongCard();

		applyFilterAndSort();
		buildSongObjects();
		WeekData.setDirectoryFromWeek();

		scoreText = new FlxText(FlxG.width * 0.7, 5, 0, "", 32);
		scoreText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);

		scoreBG = new FlxSprite(scoreText.x - 6, 0).makeGraphic(1, 66, 0xFF000000);
		scoreBG.alpha = 0.6;
		add(scoreBG);

		diffText = new FlxText(scoreText.x, scoreText.y + 36, 0, "", 24);
		diffText.font = scoreText.font;
		add(diffText);

		add(scoreText);


		missingTextBG = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		missingTextBG.alpha = 0.6;
		missingTextBG.visible = false;
		add(missingTextBG);
		
		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingText.scrollFactor.set();
		missingText.visible = false;
		add(missingText);

		if (songs.length > 0)
		{
			curSelected = FlxMath.wrap(curSelected, 0, songs.length - 1);
			bg.color = songs[curSelected].color;
			intendedColor = bg.color;
		}
		else curSelected = 0;
		lerpSelected = curSelected;

		curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(lastDifficultyName)));

		bottomBG = new FlxSprite(0, FlxG.height - 26).makeGraphic(FlxG.width, 26, 0xFF000000);
		bottomBG.alpha = 0.6;
		add(bottomBG);

		var leText:String = Language.getPhrase("freeplay_tip", "Press SPACE to listen to the Song / Press CTRL to open the Gameplay Changers Menu / Press RESET twice to Reset your Score and Accuracy.");
		bottomString = leText;
		var size:Int = 16;
		bottomText = new FlxText(bottomBG.x, bottomBG.y + 4, FlxG.width, leText, size);
		bottomText.setFormat(Paths.font("vcr.ttf"), size, FlxColor.WHITE, CENTER);
		bottomText.scrollFactor.set();
		add(bottomText);
		
		player = new MusicPlayer(this);
		add(player);

		//Search bar: Silence-Engine's freeplay runs it across the top as a framed panel with a
		//'>' prompt, so the song list keeps the whole width. The editing itself stays with
		//PsychUIInputText, which already handles accents, paste and the blinking caret.
		var barW:Int = Std.int(Math.min(FlxG.width * 0.42, 460));
		var barH:Int = 38;
		var barX:Float = (FlxG.width - barW) / 2;
		var barY:Float = 48;

		searchBorder = new FlxSprite(barX - 2, barY - 2).makeGraphic(barW + 4, barH + 4, FlxColor.WHITE);
		searchBorder.alpha = 0.35;
		searchBorder.scrollFactor.set();
		add(searchBorder);

		searchBG = new FlxSprite(barX, barY).makeGraphic(barW, barH, FlxColor.BLACK);
		searchBG.alpha = 0.7;
		searchBG.scrollFactor.set();
		add(searchBG);

		searchIcon = new FlxText(barX + 12, barY + 8, 24, '>', 22);
		searchIcon.setFormat(Paths.font('vcr.ttf'), 22, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		searchIcon.scrollFactor.set();
		add(searchIcon);

		searchBox = new PsychUIInputText(barX + 40, barY + 9, barW - 52, '', 18);
		//The panel behind the field is ours now, so blank the input's own sprites: the old
		//black field on a black panel hid whatever was typed.
		searchBox.bg.alpha = 0;
		searchBox.behindText.alpha = 0;
		searchBox.textObj.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, LEFT);
		searchBox.caret.color = FlxColor.WHITE;
		searchBox.maxLength = 40;
		searchBox.onChange = function(old:String, newText:String) onSearchChange(newText);
		searchBox.scrollFactor.set();
		add(searchBox);

		searchPlaceholder = new FlxText(barX + 40, barY + 11, barW - 52, Language.getPhrase('freeplay_search_hint', 'Search songs...'), 18);
		searchPlaceholder.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, LEFT);
		searchPlaceholder.alpha = 0.45;
		searchPlaceholder.scrollFactor.set();
		add(searchPlaceholder);

		updateSearchBar();

		sortText = new FlxText(12, 98, 0, '', 16);
		sortText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		sortText.scrollFactor.set();
		add(sortText);

		favText = new FlxText(12, 116, 0, '', 16);
		favText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		favText.scrollFactor.set();
		add(favText);

		//The two mixes sit at the top of the screen; the song list below follows the pick
		for (i in 0...mixNames.length)
		{
			var tab:FlxText = new FlxText(0, 12, 0, mixNames[i], 28);
			tab.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			tab.borderSize = 2;
			tab.scrollFactor.set();
			add(tab);
			mixTabs.push(tab);
		}
		updateMixTabs();

		noResultsText = new FlxText(0, 300, FlxG.width, Language.getPhrase('freeplay_no_results', 'No songs found.'), 32);
		noResultsText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		noResultsText.scrollFactor.set();
		noResultsText.visible = false;
		add(noResultsText);

		changeSelection();
		if (isErectDifficulty(curDifficulty)) rebuildForDifficulty(false);
		updateHint();
		updateTexts();
		super.create();
	}

	override function closeSubState()
	{
		changeSelection(0, false);
		persistentUpdate = true;
		super.closeSubState();
	}

	public function addSong(songName:String, weekNum:Int, songCharacter:String, color:Int)
	{
		//Erect charts are difficulties of their base song, never separate rows.
		if (isErectVariant(songName))
		{
			registerErectVariant(songName);
			return;
		}

		var song:SongMetadata = new SongMetadata(songName, weekNum, songCharacter, color);
		song.category = getSongCategory(songName, weekNum, songCharacter);
		song.categoryRank = categoryRank(song.category);
		song.orderIndex = songOrderIndex(songName);
		allSongs.push(song);
	}

	//Which group a song belongs to. The big table above wins; anything missing from it falls
	//back to its opponent and whether it's an erect mix.
	static function getSongCategory(songName:String, weekNum:Int, songCharacter:String):String
	{
		var lowerName:String = (songName == null) ? '' : songName.toLowerCase();
		if (songCategories.exists(lowerName)) return songCategories.get(lowerName);

		var week:String = (weekNum >= 0 && weekNum < WeekData.weeksList.length) ? WeekData.weeksList[weekNum].toLowerCase() : '';
		var lowerChar:String = (songCharacter == null) ? '' : songCharacter.toLowerCase();

		var erect:Bool = week.indexOf('erect') > -1 || lowerName.indexOf('erect') > -1;
		var pico:Bool = lowerChar.indexOf('pico') > -1 || week.indexOf('pico') > -1;

		if (pico) return erect ? 'Pico Erect' : 'Pico Mixes';
		return erect ? 'BF Erect' : 'BF Mixes';
	}

	static function categoryRank(category:String):Int
	{
		var index:Int = freeplayCategories.indexOf(category);
		return index < 0 ? freeplayCategories.length : index;
	}

	static function songOrderIndex(songName:String):Int
	{
		var index:Int = (songName == null) ? -1 : songOrder.indexOf(songName.toLowerCase());
		return index < 0 ? songOrder.length : index;
	}

	function weekIsLocked(name:String):Bool
	{
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!StoryMenuState.weekCompleted.exists(leWeek.weekBefore) || !StoryMenuState.weekCompleted.get(leWeek.weekBefore)));
	}

	var instPlaying:Int = -1;
	public static var vocals:FlxSound = null;
	public static var opponentVocals:FlxSound = null;
	var holdTime:Float = 0;

	var stopMusicPlay:Bool = false;
	override function update(elapsed:Float)
	{
		if(WeekData.weeksList.length < 1)
			return;

		var typing:Bool = (searchBox != null && PsychUIInputText.focusOn == searchBox);
		//PsychUIInputText drops focus on Esc itself, so by the time this runs the box can
		//already be unfocused. Remember that it was, so the same press clears the query
		//instead of falling through to BACK and leaving freeplay.
		var leftSearch:Bool = (searchWasTyping && !typing);
		searchWasTyping = typing;

		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * elapsed;

		lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 24)));
		lerpRating = FlxMath.lerp(intendedRating, lerpRating, Math.exp(-elapsed * 12));

		if (Math.abs(lerpScore - intendedScore) <= 10)
			lerpScore = intendedScore;
		if (Math.abs(lerpRating - intendedRating) <= 0.01)
			lerpRating = intendedRating;

		var shiftMult:Int = 1;
		if(FlxG.keys.pressed.SHIFT) shiftMult = 3;

		//Click anywhere on the bar, or press /, to type in it. Silence-Engine's list takes any
		//letter at any time; ours cannot, because F, R, Q, E and TAB are already the
		//favourites, random, mix and sort keys.
		if (!typing && !leftSearch && !player.playingMusic)
		{
			if (FlxG.keys.justPressed.SLASH || (FlxG.mouse.justPressed && searchBG != null && FlxG.mouse.overlaps(searchBG)))
				PsychUIInputText.focusOn = searchBox;
		}
		if (leftSearch && FlxG.keys.justPressed.ESCAPE && searchBox.text != null && searchBox.text.length > 0)
		{
			//Esc clears the query, as it does in Silence-Engine, instead of leaving the list
			//filtered with nothing on screen explaining why.
			searchBox.text = '';
		}
		updateSearchBar();

		if (!player.playingMusic)
		{
			updateScoreLine();

			if(songs.length > 1 && !typing)
			{
				if(FlxG.keys.justPressed.HOME)
				{
					curSelected = 0;
					changeSelection();
					holdTime = 0;	
				}
				else if(FlxG.keys.justPressed.END)
				{
					curSelected = songs.length - 1;
					changeSelection();
					holdTime = 0;	
				}
				if (controls.UI_UP_P)
				{
					changeSelection(-shiftMult);
					holdTime = 0;
				}
				if (controls.UI_DOWN_P)
				{
					changeSelection(shiftMult);
					holdTime = 0;
				}

				if(controls.UI_DOWN || controls.UI_UP)
				{
					var checkLastHold:Int = Math.floor((holdTime - 0.5) * 10);
					holdTime += elapsed;
					var checkNewHold:Int = Math.floor((holdTime - 0.5) * 10);

					if(holdTime > 0.5 && checkNewHold - checkLastHold > 0)
						changeSelection((checkNewHold - checkLastHold) * (controls.UI_UP ? -shiftMult : shiftMult));
				}

				if(FlxG.mouse.wheel != 0 && !typing)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.2);
					changeSelection(-shiftMult * FlxG.mouse.wheel, false);
				}
			}

			if (!typing && controls.UI_LEFT_P)
			{
				changeDiff(-1);
				_updateSongLastDifficulty();
			}
			else if (!typing && controls.UI_RIGHT_P)
			{
				changeDiff(1);
				_updateSongLastDifficulty();
			}
		}

		if (controls.BACK && !typing && !leftSearch)
		{
			if (player.playingMusic)
			{
				FlxG.sound.music.stop();
				destroyFreeplayVocals();
				if (FlxG.sound.music != null) FlxG.sound.music.volume = 0;
				instPlaying = -1;

				player.playingMusic = false;
				player.switchPlayMusic();

				FlxG.sound.playMusic(MusicBeatState.menuMusicTrack(), 0);
				if (FlxG.sound.music != null) FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
			}
			else 
			{
				persistentUpdate = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new MainMenuState());
			}
		}

		if(FlxG.keys.justPressed.CONTROL && !player.playingMusic && !typing)
		{
			persistentUpdate = false;
			openSubState(new GameplayChangersSubstate());
		}
		else if(FlxG.keys.justPressed.SPACE && !typing && songs.length > 0)
		{
			if(instPlaying != curSelected && !player.playingMusic)
			{
				destroyFreeplayVocals();
				if (FlxG.sound.music != null) FlxG.sound.music.volume = 0;

				Mods.currentModDirectory = songs[curSelected].folder;
				var previewSong:String = currentChartSongName().toLowerCase();
				var poop:String = Highscore.formatSong(previewSong, curDifficulty);
				try Song.loadFromJson(poop, previewSong)
				catch(e:haxe.Exception)
				{
					//A week can list a song whose chart is missing; do not throw on SPACE.
					trace('ERROR! ${e.message}');
					FlxG.sound.play(Paths.sound('cancelMenu'));
					return;
				}
				if (PlayState.SONG.needsVoices)
				{
					vocals = new FlxSound();
					try
					{
						var playerVocals:String = getVocalFromCharacter(PlayState.SONG.player1);
						var playerPostfix:String = (playerVocals != null && playerVocals.length > 0) ? playerVocals : 'Player';
						var streamedVocals:FlxSound = StreamedSound.vocalTrack(PlayState.SONG.song, playerPostfix, true);
						
						if(streamedVocals != null)
						{
							vocals = streamedVocals;
							FlxG.sound.list.add(vocals);
							vocals.persist = vocals.looped = true;
							vocals.volume = 0.8;
							vocals.play();
							vocals.pause();
						}
						else vocals = FlxDestroyUtil.destroy(vocals);
					}
					catch(e:Dynamic)
					{
						vocals = FlxDestroyUtil.destroy(vocals);
					}
					
					opponentVocals = new FlxSound();
					try
					{
						//trace('please work...');
						var oppVocals:String = getVocalFromCharacter(PlayState.SONG.player2);
						var oppPostfix:String = (oppVocals != null && oppVocals.length > 0) ? oppVocals : 'Opponent';
						var streamedOpp:FlxSound = StreamedSound.vocalTrack(PlayState.SONG.song, oppPostfix);
						
						if(streamedOpp != null)
						{
							opponentVocals = streamedOpp;
							FlxG.sound.list.add(opponentVocals);
							opponentVocals.persist = opponentVocals.looped = true;
							opponentVocals.volume = 0.8;
							opponentVocals.play();
							opponentVocals.pause();
							//trace('yaaay!!');
						}
						else opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
					}
					catch(e:Dynamic)
					{
						//trace('FUUUCK');
						opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
					}
				}

				var streamedInst:StreamedSound = StreamedSound.create(Paths.instPath(PlayState.SONG.song));
				if(streamedInst != null)
				{
					streamedInst.playAsMusic(0.8, true);
					streamedInst.pause();
				}
				else
				{
					FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0.8);
					if (FlxG.sound.music != null) FlxG.sound.music.pause();
				}
				instPlaying = curSelected;

				player.playingMusic = true;
				player.curTime = 0;
				player.switchPlayMusic();
				player.pauseOrResume(true);
			}
			else if (instPlaying == curSelected && player.playingMusic)
			{
				player.pauseOrResume(!player.playing);
			}
		}
		else if (controls.ACCEPT && !player.playingMusic && !typing && songs.length > 0)
		{
			persistentUpdate = false;
			var songLowercase:String = Paths.formatToSongPath(currentChartSongName());
			var poop:String = Highscore.formatSong(songLowercase, curDifficulty);

			try
			{
				Song.loadFromJson(poop, songLowercase);
				PlayState.isStoryMode = false;
				PlayState.storyDifficulty = curDifficulty;

				trace('CURRENT WEEK: ' + WeekData.getWeekFileName());
			}
			catch(e:haxe.Exception)
			{
				trace('ERROR! ${e.message}');

				var errorStr:String = e.message;
				if(errorStr.contains('There is no TEXT asset with an ID of')) errorStr = Language.getPhrase('chart_error_missing', 'Missing file: {1}', [errorStr.substring(errorStr.indexOf(songLowercase), errorStr.length-1)]); //Missing chart
				else errorStr += '\n\n' + e.stack;

				missingText.text = Language.getPhrase('chart_error', 'ERROR WHILE LOADING CHART:\n{1}', [errorStr]);
				missingText.screenCenter(Y);
				missingText.visible = true;
				missingTextBG.visible = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));

				updateTexts(elapsed);
				super.update(elapsed);
				return;
			}

			@:privateAccess
			if(PlayState._lastLoadedModDirectory != Mods.currentModDirectory)
			{
				trace('CHANGED MOD DIRECTORY, RELOADING STUFF');
				Paths.freeGraphicsFromMemory();
			}
			LoadingState.prepareToSong();
			LoadingState.loadAndSwitchState(new PlayState());
			#if !SHOW_LOADING_SCREEN if (FlxG.sound.music != null) FlxG.sound.music.stop(); #end
			stopMusicPlay = true;

			destroyFreeplayVocals();
			#if (MODS_ALLOWED && DISCORD_ALLOWED)
			DiscordClient.loadModRPC();
			#end
		}
		else if(controls.RESET && !player.playingMusic && !typing && songs.length > 0)
		{
			//R is the random song key, so a score reset has to be asked for twice instead
			//of stealing the first press.
			var now:Float = FlxG.game.ticks / 1000;
			if(lastResetPress >= 0 && now - lastResetPress <= RESET_DOUBLE_PRESS)
			{
				lastResetPress = -1;
				resetPromptThisFrame = true;
				persistentUpdate = false;
				openSubState(new ResetScoreSubState(currentChartSongName(), curDifficulty, songs[curSelected].songCharacter));
				FlxG.sound.play(Paths.sound('scrollMenu'));
			}
			else lastResetPress = now;
		}

		if (!typing && !player.playingMusic)
		{
			if (FlxG.keys.justPressed.TAB)
				cycleSort();
			if (FlxG.keys.justPressed.G)
				cycleGrouping();
			if (FlxG.keys.justPressed.F && songs.length > 0)
				toggleFavourite();
			if (FlxG.keys.justPressed.R && songs.length > 1 && !resetPromptThisFrame)
				randomSong();
			resetPromptThisFrame = false;
			if (FlxG.keys.justPressed.Q)
				switchMix(-1);
			if (FlxG.keys.justPressed.E)
				switchMix(1);
			if (FlxG.mouse.justPressed)
			{
				//The hint row doubles as the grouping button, so a mouse-only player can
				//change it without a new menu.
				if (sortText != null && FlxG.mouse.overlaps(sortText))
					cycleGrouping();
				else
				{
					for (i in 0...mixTabs.length)
					{
						if (!FlxG.mouse.overlaps(mixTabs[i])) continue;
						setMix(i);
						break;
					}
				}
			}
		}

		updateTexts(elapsed);
		super.update(elapsed);
	}
	
	function getVocalFromCharacter(char:String)
	{
		try
		{
			var path:String = Paths.getPath('characters/$char.json', TEXT);
			#if MODS_ALLOWED
			var character:Dynamic = Json.parse(File.getContent(path));
			#else
			var character:Dynamic = Json.parse(Assets.getText(path));
			#end
			return character.vocals_file;
		}
		catch (e:Dynamic) {}
		return null;
	}

	public static function destroyFreeplayVocals() {
		if(vocals != null) vocals.stop();
		vocals = FlxDestroyUtil.destroy(vocals);

		if(opponentVocals != null) opponentVocals.stop();
		opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
	}

	static function addErectDifficulties(songName:String):Void
	{
		if (getErectName(songName) == null) return;
		for (diff in ['Erect', 'Nightmare'])
			if (!Difficulty.list.contains(diff)) Difficulty.list.push(diff);
	}

	function changeDiff(change:Int = 0)
	{
		if (player.playingMusic || songs.length < 1)
			return;

		var wasErect:Bool = isErectDifficulty(curDifficulty);
		curDifficulty = FlxMath.wrap(curDifficulty + change, 0, Difficulty.list.length-1);
		var isErect:Bool = isErectDifficulty(curDifficulty);
		#if !switch
		intendedScore = Highscore.getScore(currentChartSongName(), curDifficulty);
		intendedRating = Highscore.getRating(currentChartSongName(), curDifficulty);
		#end

		lastDifficultyName = Difficulty.getString(curDifficulty, false);
		var displayDiff:String = Difficulty.getString(curDifficulty);
		if (Difficulty.list.length > 1)
			diffText.text = '< ' + displayDiff.toUpperCase() + ' >';
		else
			diffText.text = displayDiff.toUpperCase();

		positionHighscore();
		missingText.visible = false;
		missingTextBG.visible = false;
		if (change != 0) rebuildForDifficulty(wasErect != isErect);
		updateSongCard();
	}

	/** Rebuilds the rows when the difficulty changes, keeping the same base song selected if it still exists. */
	function rebuildForDifficulty(animate:Bool = false):Void
	{
		var keepKey:String = null;
		if (curSelected >= 0 && curSelected < songs.length)
			keepKey = getFavouriteKey(songs[curSelected]);

		applyFilterAndSort();
		buildSongObjects(animate);

		curSelected = 0;
		if (keepKey != null)
		{
			for (i in 0...songs.length)
			{
				if (getFavouriteKey(songs[i]) == keepKey)
				{
					curSelected = i;
					break;
				}
			}
		}
		if (songs.length > 0) curSelected = FlxMath.wrap(curSelected, 0, songs.length - 1);

		lerpSelected = curSelected;
		_updateSongLastDifficulty();
		updateHint();
		updateTexts(0.0);
	}

	function changeSelection(change:Int = 0, playSound:Bool = true)
	{
		if (player.playingMusic || songs.length < 1)
			return;

		curSelected = FlxMath.wrap(curSelected + change, 0, songs.length-1);
		_updateSongLastDifficulty();
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		var newColor:Int = songs[curSelected].color;
		if(newColor != intendedColor)
		{
			intendedColor = newColor;
			FlxTween.cancelTweensOf(bg);
			FlxTween.color(bg, 1, bg.color, intendedColor);
		}

		for (num => item in grpSongs.members)
		{
			var icon:HealthIcon = iconArray[num];
			item.alpha = 0.6;
			icon.alpha = 0.6;
			if (item.targetY == curSelected)
			{
				item.alpha = 1;
				icon.alpha = 1;
			}
		}
		
		Mods.currentModDirectory = songs[curSelected].folder;
		PlayState.storyWeek = songs[curSelected].week;
		Difficulty.loadFromWeek();
		addErectDifficulties(songs[curSelected].songName);
		
		var savedDiff:String = songs[curSelected].lastDifficulty;
		var lastDiff:Int = Difficulty.list.indexOf(lastDifficultyName);
		if(savedDiff != null && Difficulty.list.contains(savedDiff))
			curDifficulty = Math.round(Math.max(0, Difficulty.list.indexOf(savedDiff)));
		else if(lastDiff > -1)
			curDifficulty = lastDiff;
		else if(Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		changeDiff();
		_updateSongLastDifficulty();
		updateSongCard();
		updateHint();
	}

	inline private function _updateSongLastDifficulty()
	{
		if (curSelected >= 0 && curSelected < songs.length)
			songs[curSelected].lastDifficulty = Difficulty.getString(curDifficulty, false);
	}

	private function positionHighscore()
	{
		scoreText.x = FlxG.width - scoreText.width - 6;
		scoreBG.scale.x = FlxG.width - scoreText.x + 6;
		scoreBG.x = FlxG.width - (scoreBG.scale.x / 2);
		diffText.x = Std.int(scoreBG.x + (scoreBG.width / 2));
		diffText.x -= diffText.width / 2;
	}

	var _drawDistance:Int = 4;
	var _lastVisibles:Array<Int> = [];
	var _lastVisibleCount:Int = 0;
	public function updateTexts(elapsed:Float = 0.0)
	{
		var members:Array<Alphabet> = grpSongs.members;
		var icons:Array<HealthIcon> = iconArray;

		lerpSelected = FlxMath.lerp(curSelected, lerpSelected, Math.exp(-elapsed * 9.6));
		var ls:Float = lerpSelected;

		//Hide the rows the last frame showed, then walk only the ones around the selection.
		//The hide list and the per-row offsets are reused instead of rebuilt every frame.
		for (i in 0..._lastVisibleCount)
		{
			var was:Int = _lastVisibles[i];
			var wasRow:Alphabet = members[was];
			if (wasRow != null) wasRow.visible = wasRow.active = false;
			var wasIcon:HealthIcon = icons[was];
			if (wasIcon != null) wasIcon.visible = wasIcon.active = false;
		}
		_lastVisibleCount = 0;

		var min:Int = Math.round(MathUtils.clamp(ls - _drawDistance, 0, songs.length));
		var max:Int = Math.round(MathUtils.clamp(ls + _drawDistance, 0, songs.length));
		for (i in min...max)
		{
			var item:Alphabet = members[i];
			var stepX:Float = (i < rowXStep.length) ? rowXStep[i] : item.distancePerItem.x;
			var stepY:Float = (i < rowYStep.length) ? rowYStep[i] : 1.3 * item.distancePerItem.y;
			var offset:Float = item.targetY - ls;

			item.visible = item.active = true;
			item.x = (offset * stepX) + item.startPosition.x;
			item.y = (offset * stepY) + item.startPosition.y;

			var icon:HealthIcon = icons[i];
			icon.visible = icon.active = true;

			//Reuse the array instead of allocating a new one every frame.
			if (_lastVisibleCount >= _lastVisibles.length) _lastVisibles.push(i);
			else _lastVisibles[_lastVisibleCount] = i;
			_lastVisibleCount++;
		}

		updateCategoryRows();
	}

	function buildCategoryRows(animate:Bool = false):Void
	{
		if (grpCategories != null)
		{
			for (member in grpCategories.members)
			{
				if (member == null) continue;
				FlxTween.cancelTweensOf(member.startPosition);
				member.destroy();
			}
			grpCategories.clear();
		}
		else
		{
			grpCategories = new FlxTypedGroup<Alphabet>();
			add(grpCategories);
		}

		categoryNames = [];
		categoryFirst = [];
		songGroups = [];

		var groupIndex:Int = -1;
		var lastCategory:String = null;
		for (i in 0...songs.length)
		{
			//The grouping decides what the heading says: the mix section, a letter or
			//the pack's name.
			var category:String = headerForSong(songs[i]);
			if (category != lastCategory)
			{
				groupIndex++;
				lastCategory = category;
				categoryNames.push(category);
				categoryFirst.push(i);
			}
			songGroups.push(groupIndex);
		}

		for (i in 0...categoryNames.length)
		{
			var header:Alphabet = new Alphabet(90, 320, categoryNames[i].toUpperCase(), true);
			header.setScale(0.62);
			header.alpha = 0.75;
			header.startPosition.y = (320 + CATEGORY_GAP * i) - CATEGORY_GAP;
			if (animate)
			{
				var homeX:Float = header.startPosition.x;
				header.startPosition.x = homeX + (i % 2 == 0 ? -FlxG.width : FlxG.width);
				FlxTween.tween(header.startPosition, {x: homeX}, 0.5, {
					ease: FlxEase.expoOut,
					startDelay: 0.05 + (i * 0.03)
				});
			}
			grpCategories.add(header);
		}
	}

	function updateCategoryRows():Void
	{
		if (grpCategories == null) return;

		var members:Array<Alphabet> = grpCategories.members;
		var ls:Float = lerpSelected;
		for (i in 0...members.length)
		{
			var header:Alphabet = members[i];
			if (header == null || i >= categoryFirst.length) continue;

			var offset:Float = categoryFirst[i] - ls;
			header.visible = header.active = true;
			header.x = (offset * header.distancePerItem.x) + header.startPosition.x;
			header.y = (offset * 1.3 * header.distancePerItem.y) + header.startPosition.y;
		}
	}

	function getFavouriteKey(song:SongMetadata):String
		return song.key;

	function isFavourite(song:SongMetadata):Bool
		return ClientPrefs.data.favorites.contains(getFavouriteKey(song));

	function applyFilterAndSort():Void
	{
		var query:String = (searchBox != null && searchBox.text != null) ? searchBox.text.trim().toLowerCase() : '';
		var allowed:Array<String> = mixCategories[curMix];
		var filtered:Array<SongMetadata> = [];
		for (song in allSongs)
		{
			if (!allowed.contains(song.category)) continue;

			//V-Slice only lists the songs that have the selected difficulty. The erect
			//entries therefore stay hidden until Erect/Nightmare is picked.
			if (isErectDifficulty(curDifficulty))
			{
				if (getErectName(song.songName) == null) continue;
			}
			else if (isErectVariant(song.songName)) continue;

			var searchName:String = song.lowerName;
			if (isErectDifficulty(curDifficulty))
			{
				var erectName:String = getErectName(song.songName);
				if (erectName != null) searchName += ' ' + erectName.toLowerCase();
			}
			if (query.length > 0 && !searchName.contains(query)) continue;
			filtered.push(song);
		}

		switch(ClientPrefs.data.freeplaySort)
		{
			case 'Name':
				filtered.sort(function(a:SongMetadata, b:SongMetadata):Int
				{
					var name1:String = a.lowerName;
					var name2:String = b.lowerName;
					if (name1 == name2) return 0;
					return name1 < name2 ? -1 : 1;
				});
			case 'Recent':
				//One hash of the recency list and one cached key per row; the old version rebuilt
				//both strings and searched the array inside the comparator.
				var recentKeys:Array<String> = PlayStats.getRecentKeys();
				var recentIndex:Map<String, Int> = new Map();
				for (i in 0...recentKeys.length)
					if (!recentIndex.exists(recentKeys[i])) recentIndex.set(recentKeys[i], i);

				var played:Array<SongMetadata> = [];
				var unplayed:Array<SongMetadata> = [];
				for (song in filtered)
				{
					recentKeyFor(song);
					if (recentIndex.exists(song.recentKey)) played.push(song);
					else unplayed.push(song);
				}
				played.sort(function(a:SongMetadata, b:SongMetadata):Int
					return recentKeyIndex(recentIndex, a) - recentKeyIndex(recentIndex, b));
				filtered = played.concat(unplayed);
			case 'Favourites':
				var favs:Array<SongMetadata> = [];
				var rest:Array<SongMetadata> = [];
				for (song in filtered)
				{
					if (isFavourite(song)) favs.push(song);
					else rest.push(song);
				}
				filtered = favs.concat(rest);
			default:
				//Group by category first, then keep the original week/song order inside it
				var order:Array<Int> = [for (i in 0...filtered.length) i];
				//Both table positions were looked up by name inside the comparator; they live on
				//the row now, so a compare here is a field read.
				order.sort(function(a:Int, b:Int):Int
				{
					var songA:SongMetadata = filtered[a];
					var songB:SongMetadata = filtered[b];
					if (songA.categoryRank != songB.categoryRank) return songA.categoryRank - songB.categoryRank;
					if (songA.orderIndex != songB.orderIndex) return songA.orderIndex - songB.orderIndex;
					if (songA.week != songB.week) return songA.week - songB.week;
					return a - b;
				});
				var ordered:Array<SongMetadata> = [];
				for (i in order) ordered.push(filtered[i]);
				filtered = ordered;
		}

		//Grouping is a second pass, so the sort above still decides the order inside a
		//group: "Name" plus "Modpack" reads as an alphabetical list per pack.
		filtered = applyGrouping(filtered);
		songs = filtered;
	}

	/** The grouping the player picked, with any stale saved value treated as Default. */
	static function currentGrouping():String
	{
		var grouping:String = ClientPrefs.data.groupSongsBy;
		return (grouping != null && groupingModes.contains(grouping)) ? grouping : 'Default';
	}

	/** Header drawn above a row for the active grouping; the mix section by default. */
	static function headerForSong(song:SongMetadata):String
	{
		switch(currentGrouping())
		{
			case 'Alphabetically':
				var first:String = song.lowerName.substr(0, 1);
				return (first.length > 0 && first >= 'a' && first <= 'z') ? first.toUpperCase() : '#';
			case 'Modpack':
				return song.pack;
			default:
				return song.category;
		}
	}

	/** Orders the filtered rows for the active grouping. */
	function applyGrouping(list:Array<SongMetadata>):Array<SongMetadata>
	{
		switch(currentGrouping())
		{
			case 'Alphabetically':
				list.sort(function(a:SongMetadata, b:SongMetadata):Int
				{
					if (a.lowerName == b.lowerName) return 0;
					return a.lowerName < b.lowerName ? -1 : 1;
				});

			case 'Modpack':
				//Base game first, then each mod by name. Array.sort is not stable, so the
				//previous order is kept as the tie-breaker inside one pack.
				var previous:Map<SongMetadata, Int> = new Map();
				for (i in 0...list.length) previous.set(list[i], i);
				list.sort(function(a:SongMetadata, b:SongMetadata):Int
				{
					var packA:String = a.pack.toLowerCase();
					var packB:String = b.pack.toLowerCase();
					if (packA != packB)
					{
						if (packA == 'base game') return -1;
						if (packB == 'base game') return 1;
						return packA < packB ? -1 : 1;
					}
					return previous.get(a) - previous.get(b);
				});
		}
		return list;
	}

	function buildSongObjects(animate:Bool = false):Void
	{
		if (grpSongs != null)
		{
			var oldMembers:Array<Alphabet> = grpSongs.members.copy();
			grpSongs.clear();
			for (member in oldMembers)
			{
				if (member == null) continue;
				FlxTween.cancelTweensOf(member.startPosition);
				member.destroy();
			}
		}
		else
		{
			grpSongs = new FlxTypedGroup<Alphabet>();
			add(grpSongs);
		}

		for (icon in iconArray)
		{
			if (icon == null) continue;
			remove(icon, true);
			icon.destroy();
		}
		iconArray = [];
		_lastVisibleCount = 0;
		rowXStep.resize(0);
		rowYStep.resize(0);

		buildCategoryRows(animate);
		for (i in 0...songs.length)
		{
			var songText:Alphabet = new Alphabet(90, 320, chartSongName(songs[i], curDifficulty), true);
			songText.targetY = i;
			//Every group after the first starts lower, to leave room for its heading
			if (songGroups[i] > 0) songText.startPosition.y = 320 + CATEGORY_GAP * songGroups[i];
			grpSongs.add(songText);

			songText.scaleX = Math.min(1, 980 / songText.width);
			songText.snapToPosition();
			rowXStep.push(songText.distancePerItem.x);
			rowYStep.push(1.3 * songText.distancePerItem.y);

			if (animate)
			{
				//The title screen's credit text comes in from alternating sides; the list
				//does the same, with a small stagger down the rows.
				var homeX:Float = songText.startPosition.x;
				songText.startPosition.x = homeX + (i % 2 == 0 ? -FlxG.width : FlxG.width);
				FlxTween.tween(songText.startPosition, {x: homeX}, 0.4 + (i * 0.02), {
					ease: FlxEase.expoOut,
					startDelay: i * 0.015
				});
			}

			Mods.currentModDirectory = songs[i].folder;
			var icon:HealthIcon = new HealthIcon(songs[i].songCharacter);
			icon.sprTracker = songText;

			// too laggy with a lot of songs, so i had to recode the logic for it
			songText.visible = songText.active = songText.isMenuItem = false;
			icon.visible = icon.active = false;

			iconArray.push(icon);
			add(icon);
		}
		WeekData.setDirectoryFromWeek();
	}

	function refreshList():Void
	{
		var curKey:String = null;
		if (curSelected >= 0 && curSelected < songs.length)
			curKey = getFavouriteKey(songs[curSelected]);

		applyFilterAndSort();
		buildSongObjects();

		curSelected = 0;
		if (curKey != null)
		{
			for (i in 0...songs.length)
			{
				if (getFavouriteKey(songs[i]) == curKey)
				{
					curSelected = i;
					break;
				}
			}
		}
		if (songs.length > 0) curSelected = FlxMath.wrap(curSelected, 0, songs.length - 1);

		lerpSelected = curSelected;
		changeSelection(0, false);
		updateHint();
		updateTexts(0.0);
	}

	/** Rebuilds the "personal best" line only when the lerped numbers moved; this used to split
	 *  and pad a string every single frame. */
	function updateScoreLine():Void
	{
		if (lerpScore == drawnScore && Math.abs(lerpRating - drawnRating) < 0.001) return;
		drawnScore = lerpScore;
		drawnRating = lerpRating;

		var ratingSplit:Array<String> = Std.string(CoolUtil.floorDecimal(lerpRating * 100, 2)).split('.');
		if(ratingSplit.length < 2) //No decimals, add an empty space
			ratingSplit.push('');
		while(ratingSplit[1].length < 2) //Less than 2 decimals in it, add decimals then
			ratingSplit[1] += '0';

		scoreText.text = Language.getPhrase('personal_best', 'PERSONAL BEST: {1} ({2}%)', [lerpScore, ratingSplit.join('.')]);
		positionHighscore();
	}

	/** The key `PlayStats` stores the play order under, cached per row and difficulty. */
	function recentKeyFor(song:SongMetadata):String
	{
		if (song.recentKey == null || song.recentDifficulty != curDifficulty)
		{
			song.recentKey = Paths.formatToSongPath(song.songName) + '|' + curDifficulty;
			song.recentDifficulty = curDifficulty;
		}
		return song.recentKey;
	}

	inline function recentKeyIndex(index:Map<String, Int>, song:SongMetadata):Int
	{
		if (index.exists(song.recentKey)) return index.get(song.recentKey);
		return 0x7FFFFFFF; //not played: after every played row
	}

	/** Frames the search panel: brighter while it has the keyboard, hint only when empty. */
	function updateSearchBar():Void
	{
		if (searchBox == null) return;

		var focused:Bool = (PsychUIInputText.focusOn == searchBox);
		var hasText:Bool = (searchBox.text != null && searchBox.text.length > 0);
		//The hint steps aside for the caret, so an empty focused box shows the caret alone.
		var showHint:Bool = (!focused && !hasText);
		if (searchPlaceholder != null && searchPlaceholder.visible != showHint)
			searchPlaceholder.visible = showHint;
		if (focused == searchFocusedShown) return;
		searchFocusedShown = focused;
		if (searchBorder != null) searchBorder.alpha = focused ? 0.9 : 0.35;
		if (searchIcon != null) searchIcon.alpha = focused ? 1 : 0.7;
	}

	function onSearchChange(newText:String):Void
	{
		stopSongPreview();
		refreshList();
	}

	/** Second `RESET` press within this many seconds opens the reset score prompt. */
	static inline var RESET_DOUBLE_PRESS:Float = 0.4;
	var lastResetPress:Float = -1;
	var resetPromptThisFrame:Bool = false;

	function randomSong():Void
	{
		var pick:Int = curSelected;
		while(pick == curSelected) pick = FlxG.random.int(0, songs.length - 1);

		curSelected = pick;
		changeSelection(0, false);
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function cycleGrouping():Void
	{
		var index:Int = groupingModes.indexOf(currentGrouping()) + 1;
		if (index < 1 || index >= groupingModes.length) index = 0;
		ClientPrefs.data.groupSongsBy = groupingModes[index];
		ClientPrefs.saveSettings();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		refreshList();
	}

	function cycleSort():Void
	{
		var index:Int = sortModes.indexOf(ClientPrefs.data.freeplaySort) + 1;
		if (index < 1 || index >= sortModes.length) index = 0;
		ClientPrefs.data.freeplaySort = sortModes[index];
		ClientPrefs.saveSettings();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		refreshList();
	}

	function switchMix(dir:Int):Void
		setMix(FlxMath.wrap(curMix + dir, 0, mixNames.length - 1));

	function setMix(index:Int):Void
	{
		if (index == curMix || index < 0 || index >= mixNames.length) return;

		curMix = index;
		stopSongPreview();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		updateMixTabs();
		refreshList();
	}

	function updateMixTabs():Void
	{
		var gap:Float = 40;
		var total:Float = gap * (mixTabs.length - 1);
		for (tab in mixTabs) total += tab.width;

		var x:Float = (FlxG.width - total) / 2;
		for (i in 0...mixTabs.length)
		{
			var tab:FlxText = mixTabs[i];
			tab.x = x;
			tab.alpha = (i == curMix) ? 1 : 0.45;
			x += tab.width + gap;
		}
	}

	function toggleFavourite():Void
	{
		if (songs.length < 1) return;

		var key:String = getFavouriteKey(songs[curSelected]);
		if (ClientPrefs.data.favorites.contains(key))
			ClientPrefs.data.favorites.remove(key);
		else
			ClientPrefs.data.favorites.push(key);

		ClientPrefs.saveSettings();
		//The menus pick the favourite on their next state entry, so a new star takes effect there.
		MusicBeatState.invalidateMenuTheme();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		updateSongCard();
		updateHint();

		if (ClientPrefs.data.freeplaySort == 'Favourites')
			refreshList();
	}

	function createSongCard():Void
	{
		var cardW:Int = 300;
		var cardH:Int = 180;
		var cardX:Float = FlxG.width - cardW - 40;
		var cardY:Float = 280;
		var centerX:Float = cardX + cardW / 2;
		var centerY:Float = cardY + cardH / 2;

		//Disc art from FNF: Mic'd Up (Verwex), 'Freeplay_Discs' sparrow sheet
		disc = new FlxSprite();
		disc.frames = Paths.getSparrowAtlas('Freeplay_Discs');
		disc.animation.addByPrefix('disc', 'dad', 24);
		disc.animation.play('disc');
		if(songs.length > 0) disc.color = songs[curSelected].color;
		disc.setGraphicSize(330, 330);
		disc.updateHitbox();
		disc.antialiasing = ClientPrefs.data.antialiasing;
		disc.setPosition(centerX - disc.width / 2, centerY - disc.height / 2);
		add(disc);

		cardBG = new FlxSprite(cardX, cardY).makeGraphic(cardW, cardH, 0xFF000000);
		cardBG.alpha = 0.6;
		add(cardBG);

		cardTitle = new FlxText(cardX + 14, cardY + 10, cardW - 28, '', 24);
		cardTitle.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		cardTitle.borderSize = 2;
		cardTitle.wordWrap = true;
		add(cardTitle);

		cardInfo = new FlxText(cardX + 14, cardY + 64, cardW - 28, '', 16);
		cardInfo.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		cardInfo.borderSize = 1;
		add(cardInfo);

		cardFav = new FlxText(cardX + 14, cardY + cardH - 30, cardW - 28, '', 16);
		cardFav.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, LEFT);
		add(cardFav);

		for (spr in [cardBG, cardTitle, cardInfo, cardFav])
		{
			cardSlideTargets.push(spr);
			cardSlideBaseX.push(spr.x);
		}
	}

	function animateCardChange():Void
	{
		if(disc != null)
		{
			FlxTween.cancelTweensOf(disc);
			disc.angle = 0;
			FlxTween.tween(disc, {angle: -360}, 0.45, {ease: FlxEase.quartOut, onComplete: function(_) {
				if(disc != null) disc.angle = 0;
			}});
		}

		for (i in 0...cardSlideTargets.length)
		{
			var spr:FlxSprite = cardSlideTargets[i];
			if(spr == null) continue;

			FlxTween.cancelTweensOf(spr);
			spr.x = cardSlideBaseX[i] + 20;
			FlxTween.tween(spr, {x: cardSlideBaseX[i]}, 0.28, {ease: FlxEase.quartOut});
		}
	}

	function updateSongCard():Void
	{
		if(cardBG == null) return;

		var hasSong:Bool = songs.length > 0 && curSelected >= 0 && curSelected < songs.length;
		disc.visible = cardBG.visible = cardTitle.visible = cardInfo.visible = cardFav.visible = hasSong;
		if(!hasSong) return;

		var song:SongMetadata = songs[curSelected];
		cardTitle.text = chartSongName(song, curDifficulty);

		var weekName:String = (song.week >= 0 && song.week < WeekData.weeksList.length) ? WeekData.weeksList[song.week] : '?';
		var scoreKey:String = Highscore.formatSong(chartSongName(song, curDifficulty), curDifficulty);
		var bestScore:Int = Highscore.songScores.exists(scoreKey) ? Highscore.songScores.get(scoreKey) : 0;
		var bestRating:Float = Highscore.songRating.exists(scoreKey) ? Highscore.songRating.get(scoreKey) : 0;
		var bestText:String = bestScore > 0
			? Language.getPhrase('freeplay_card_best', 'Best: {1} ({2}%)', [bestScore, CoolUtil.floorDecimal(bestRating * 100, 1)])
			: Language.getPhrase('freeplay_card_best_none', 'Best: not played yet');

		cardInfo.text = Language.getPhrase('freeplay_card_week', 'Week: {1}', [weekName])
			+ '\n' + Language.getPhrase('freeplay_card_character', 'Character: {1}', [song.songCharacter])
			+ '\n' + Language.getPhrase('freeplay_card_difficulty', 'Difficulty: {1}', [Difficulty.getString(curDifficulty)])
			+ '\n' + bestText;

		cardFav.text = isFavourite(song)
			? Language.getPhrase('freeplay_fav_yes', 'Favourite: YES (F to remove)')
			: Language.getPhrase('freeplay_fav_no', 'Favourite: NO (F to add)');

		disc.color = song.color;

		var cardKey:String = song.folder + ':' + song.songName;
		if(lastCardSongKey != cardKey)
		{
			if(lastCardSongKey.length > 0) animateCardChange();
			lastCardSongKey = cardKey;
		}
	}

	function updateHint():Void
	{
		if (sortText != null)
			sortText.text = Language.getPhrase('freeplay_sort', 'Sort: {1} (TAB)', [ClientPrefs.data.freeplaySort])
				+ ' | ' + Language.getPhrase('freeplay_group', 'Group: {1} (G)', [currentGrouping()])
				+ ' | ' + Language.getPhrase('freeplay_random_hint', 'Random (R)')
				+ ' | ' + Language.getPhrase('freeplay_mix_hint', 'Mix (Q/E)');

		if (favText != null)
		{
			if (songs.length < 1)
				favText.text = '';
			else
				favText.text = (isFavourite(songs[curSelected])
					? Language.getPhrase('freeplay_fav_yes', 'Favourite: YES (F to remove)')
					: Language.getPhrase('freeplay_fav_no', 'Favourite: NO (F to add)'));
		}

		if (noResultsText != null)
			noResultsText.visible = songs.length < 1;
	}

	function stopSongPreview():Void
	{
		if (!player.playingMusic) return;

		FlxG.sound.music.stop();
		destroyFreeplayVocals();
		FlxG.sound.music.volume = 0;
		instPlaying = -1;

		player.playingMusic = false;
		player.switchPlayMusic();

		FlxG.sound.playMusic(MusicBeatState.menuMusicTrack(), 0);
		FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
	}

	override function destroy():Void
	{
		if (searchBox != null && PsychUIInputText.focusOn == searchBox)
			PsychUIInputText.focusOn = null;

		super.destroy();

		FlxG.autoPause = ClientPrefs.data.autoPause;
		if (FlxG.sound.music != null && !FlxG.sound.music.playing && !stopMusicPlay)
			FlxG.sound.playMusic(MusicBeatState.menuMusicTrack());
	}	
}

class SongMetadata
{
	public var songName:String = "";
	public var week:Int = 0;
	public var category:String = "BF Mixes";
	public var songCharacter:String = "";
	public var color:Int = -7179779;
	public var folder:String = "";
	//Where the song came from, as the Modpack grouping shows it.
	public var pack:String = "Base Game";
	public var lastDifficulty:String = null;

	//Cached once per row: the favourite key, the lowercase name and the two table
	//positions, so the list never rebuilds them per frame or per comparison.
	public var key:String = "";
	public var lowerName:String = "";
	public var categoryRank:Int = 0;
	public var orderIndex:Int = 0;
	public var recentKey:String = null;
	public var recentDifficulty:Int = -1;

	public function new(song:String, week:Int, songCharacter:String, color:Int)
	{
		this.songName = song;
		this.week = week;
		this.songCharacter = songCharacter;
		this.color = color;
		this.folder = Mods.currentModDirectory;
		if(this.folder == null) this.folder = '';
		this.pack = this.folder.length > 0 ? this.folder : 'Base Game';
		this.key = this.folder + ':' + this.songName;
		this.lowerName = this.songName.toLowerCase();
	}
}