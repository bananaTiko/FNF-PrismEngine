package cutscenes;

import haxe.Json;
import openfl.utils.Assets;
import backend.Language;

import objects.TypedAlphabet;
import cutscenes.DialogueCharacter;

typedef DialogueFile = {
	var dialogue:Array<DialogueLine>;
	/** `pixel` draws Week 6's pixel text box instead of the regular speech bubble. */
	@:optional var style:Null<String>;
}

typedef DialogueLine = {
	var portrait:Null<String>;
	var expression:Null<String>;
	var text:Null<String>;
	var boxState:Null<String>;
	var speed:Null<Float>;
	@:optional var sound:Null<String>;
}

// TO DO: Clean code? Maybe? idk
class DialogueBoxPsych extends FlxSpriteGroup
{
	public static var DEFAULT_TEXT_X = 175;
	public static var DEFAULT_TEXT_Y = 460;
	public static var LONG_TEXT_ADD = 24;
	var scrollSpeed = 4000;

	var dialogue:TypedAlphabet;
	var dialogueList:DialogueFile = null;

	public var finishThing:Void->Void;
	public var nextDialogueThing:Void->Void = null;
	public var skipDialogueThing:Void->Void = null;
	var bgFade:FlxSprite = null;
	var box:FlxSprite;
	var textToType:String = '';

	var arrayCharacters:Array<DialogueCharacter> = [];

	var currentText:Int = 0;
	var offsetPos:Float = -600;
	var skipText:FlxText;

	var textBoxTypes:Array<String> = ['normal', 'angry'];
	var isPixelStyle:Bool = false;
	
	var curCharacter:String = "";
	//var charPositionList:Array<String> = ['left', 'center', 'right'];

	public function new(dialogueList:DialogueFile, ?song:String = null)
	{
		super();

		//precache sounds
		Paths.sound('dialogue');
		Paths.sound('dialogueClose');

		if(song != null && song != '') {
			FlxG.sound.playMusic(Paths.music(song), 0);
			FlxG.sound.music.fadeIn(2, 0, 1);
		}
		
		bgFade = new FlxSprite(-500, -500).makeGraphic(FlxG.width * 2, FlxG.height * 2, FlxColor.WHITE);
		bgFade.scrollFactor.set();
		bgFade.visible = true;
		bgFade.alpha = 0;
		add(bgFade);

		this.dialogueList = dialogueList;
		isPixelStyle = (dialogueList.style != null && dialogueList.style.toLowerCase().trim() == 'pixel');
		spawnCharacters();

		box = new FlxSprite(70, 370);
		box.antialiasing = ClientPrefs.data.antialiasing;
		box.scrollFactor.set();
		if(isPixelStyle)
		{
			//Week 6's pixel text box. It is the box on its own: the portraits come from the
			//dialogue characters (senpai-pixel, pico-pixel and so on), so the box must not
			//carry the face baked into `dialogueBox-senpaiMad`.
			box.setPosition(-20, 45);
			box.frames = Paths.getSparrowAtlas('weeb/pixelUI/dialogueBox-pixel');
			box.animation.addByPrefix('normalOpen', 'Text Box Appear', 24, false);
			box.animation.addByIndices('normal', 'Text Box Appear instance 1', [4], '', 24);
			box.animation.addByPrefix('angryOpen', 'Text Box Appear', 24, false);
			box.animation.addByIndices('angry', 'Text Box Appear instance 1', [4], '', 24);
			box.antialiasing = false;
		}
		else
		{
			box.frames = Paths.getSparrowAtlas('speech_bubble');
			box.animation.addByPrefix('normal', 'speech bubble normal', 24);
			box.animation.addByPrefix('normalOpen', 'Speech Bubble Normal Open', 24, false);
			box.animation.addByPrefix('angry', 'AHH speech bubble', 24);
			box.animation.addByPrefix('angryOpen', 'speech bubble loud open', 24, false);
			box.animation.addByPrefix('center-normal', 'speech bubble middle', 24);
			box.animation.addByPrefix('center-normalOpen', 'Speech Bubble Middle Open', 24, false);
			box.animation.addByPrefix('center-angry', 'AHH Speech Bubble middle', 24);
			box.animation.addByPrefix('center-angryOpen', 'speech bubble Middle loud open', 24, false);
		}
		box.animation.play('normal', true);
		box.visible = false;
		box.setGraphicSize(Std.int(box.width * (isPixelStyle ? PlayState.daPixelZoom * 0.9 : 0.9)));
		box.updateHitbox();
		if(isPixelStyle) box.screenCenter(X);
		add(box);

		daText = new TypedAlphabet(DEFAULT_TEXT_X, DEFAULT_TEXT_Y, '');
		daText.setScale(0.7);
		add(daText);

		skipText = new FlxText(FlxG.width - 320, FlxG.height - 30, 300, Language.getPhrase('dialogue_skip', 'Press BACK to Skip'), 16);
		skipText.setFormat(null, 16, FlxColor.WHITE, RIGHT, OUTLINE_FAST, FlxColor.BLACK);
		skipText.borderSize = 2;
		add(skipText);

		startNextDialog();
	}

	var dialogueStarted:Bool = false;
	var dialogueEnded:Bool = false;

	public static var LEFT_CHAR_X:Float = -60;
	public static var RIGHT_CHAR_X:Float = -100;
	public static var DEFAULT_CHAR_Y:Float = 60;

	function spawnCharacters() {
		var charsMap:Map<String, Bool> = new Map<String, Bool>();
		for (i in 0...dialogueList.dialogue.length) {
			if(dialogueList.dialogue[i] != null) {
				var charToAdd:String = dialogueList.dialogue[i].portrait;
				if(!charsMap.exists(charToAdd) || !charsMap.get(charToAdd)) {
					charsMap.set(charToAdd, true);
				}
			}
		}

		for (individualChar in charsMap.keys()) {
			var x:Float = LEFT_CHAR_X;
			var y:Float = DEFAULT_CHAR_Y;
			var char:DialogueCharacter = new DialogueCharacter(x + offsetPos, y, individualChar);
			//A mod JSON can leave out `scale` or `position`; both used to throw on null.
			//Read through Reflect: the typedef types `scale` as Float, so a null check on it
			//does not compile on static targets, but a JSON can still leave it out.
			var rawScale:Dynamic = Reflect.field(char.jsonFile, 'scale');
			var charScale:Float = (rawScale != null && rawScale > 0) ? cast(rawScale, Float) : 1;
			char.setGraphicSize(Std.int(char.width * DialogueCharacter.DEFAULT_SCALE * charScale));
			char.updateHitbox();
			char.scrollFactor.set();
			char.alpha = 0.00001;
			add(char);

			var saveY:Bool = false;
			switch(char.jsonFile.dialogue_pos) {
				case 'center':
					char.x = FlxG.width / 2;
					char.x -= char.width / 2;
					y = char.y;
					char.y = FlxG.height + 50;
					saveY = true;
				case 'right':
					x = FlxG.width - char.width + RIGHT_CHAR_X;
					char.x = x - offsetPos;
			}
			var charPos:Array<Float> = char.jsonFile.position;
			if(charPos == null) charPos = [0, 0];
			x += charPos[0];
			y += charPos[1];
			char.x += charPos[0];
			char.y += charPos[1];
			char.startingPos = (saveY ? y : x);
			arrayCharacters.push(char);
		}
	}

	var daText:TypedAlphabet = null;
	var ignoreThisFrame:Bool = true; //First frame is reserved for loading dialogue images

	public var closeSound:String = 'dialogueClose';
	public var closeVolume:Float = 1;
	override function update(elapsed:Float)
	{
		if(ignoreThisFrame) {
			ignoreThisFrame = false;
			super.update(elapsed);
			return;
		}

		if(!dialogueEnded) {
			bgFade.alpha += 0.5 * elapsed;
			if(bgFade.alpha > 0.5) bgFade.alpha = 0.5;

			var back:Bool = Controls.instance.BACK;
			if(Controls.instance.ACCEPT || back) {
				if(!daText.finishedText && !back)
				{
					daText.finishText();
					if(skipDialogueThing != null) {
						skipDialogueThing();
					}
				}
				else if(back || currentText >= dialogueList.dialogue.length)
				{
					dialogueEnded = true;
					for (i in 0...textBoxTypes.length) {
						var checkArray:Array<String> = ['', 'center-'];
						var animName:String = box.animation.curAnim.name;
						for (j in 0...checkArray.length) {
							if(animName == checkArray[j] + textBoxTypes[i] || animName == checkArray[j] + textBoxTypes[i] + 'Open') {
								box.animation.play(checkArray[j] + textBoxTypes[i] + 'Open', true);
							}
						}
					}

					box.animation.curAnim.curFrame = box.animation.curAnim.frames.length - 1;
					box.animation.curAnim.reverse();
					if(daText != null)
					{
						daText.kill();
						remove(daText);
						daText.destroy();
					}
					skipText.visible = false;
					updateBoxOffsets(box);
					//A missing track threw here, and the callback stopped whatever track was
					//current a second later instead of the one this fade belongs to.
					var track:FlxSound = FlxG.sound.music;
					if(track != null) track.fadeOut(1, 0, (_) -> track.stop());
				} else {
					startNextDialog();
				}
				FlxG.sound.play(Paths.sound(closeSound), closeVolume);
			} else if(daText.finishedText) {
				var char:DialogueCharacter = arrayCharacters[lastCharacter];
				if(char != null && char.animation.curAnim != null && char.animationIsLoop() && char.animation.finished) {
					char.playAnim(char.animation.curAnim.name, true);
				}
			} else {
				var char:DialogueCharacter = arrayCharacters[lastCharacter];
				if(char != null && char.animation.curAnim != null && char.animation.finished) {
					char.animation.curAnim.restart();
				}
			}

			if(box.animation.curAnim.finished) {
				for (i in 0...textBoxTypes.length) {
					var checkArray:Array<String> = ['', 'center-'];
					var animName:String = box.animation.curAnim.name;
					for (j in 0...checkArray.length) {
						if(animName == checkArray[j] + textBoxTypes[i] || animName == checkArray[j] + textBoxTypes[i] + 'Open') {
							box.animation.play(checkArray[j] + textBoxTypes[i], true);
						}
					}
				}
				updateBoxOffsets(box);
			}

			if(lastCharacter != -1 && arrayCharacters.length > 0) {
				for (i in 0...arrayCharacters.length) {
					var char = arrayCharacters[i];
					if(char != null) {
						if(i != lastCharacter) {
							switch(char.jsonFile.dialogue_pos) {
								case 'left':
									char.x -= scrollSpeed * elapsed;
									if(char.x < char.startingPos + offsetPos) char.x = char.startingPos + offsetPos;
								case 'center':
									char.y += scrollSpeed * elapsed;
									if(char.y > char.startingPos + FlxG.height) char.y = char.startingPos + FlxG.height;
								case 'right':
									char.x += scrollSpeed * elapsed;
									if(char.x > char.startingPos - offsetPos) char.x = char.startingPos - offsetPos;
							}
							char.alpha -= 3 * elapsed;
							if(char.alpha < 0.00001) char.alpha = 0.00001;
						} else {
							switch(char.jsonFile.dialogue_pos) {
								case 'left':
									char.x += scrollSpeed * elapsed;
									if(char.x > char.startingPos) char.x = char.startingPos;
								case 'center':
									char.y -= scrollSpeed * elapsed;
									if(char.y < char.startingPos) char.y = char.startingPos;
								case 'right':
									char.x -= scrollSpeed * elapsed;
									if(char.x < char.startingPos) char.x = char.startingPos;
							}
							char.alpha += 3 * elapsed;
							if(char.alpha > 1) char.alpha = 1;
						}
					}
				}
			}
		} else { //Dialogue ending
			if(box != null && box.animation.curAnim.curFrame <= 0) {
				box.kill();
				remove(box);
				box.destroy();
				box = null;
			}

			if(bgFade != null) {
				bgFade.alpha -= 0.5 * elapsed;
				if(bgFade.alpha <= 0) {
					bgFade.kill();
					remove(bgFade);
					bgFade.destroy();
					bgFade = null;
				}
			}

			for (i in 0...arrayCharacters.length) {
				var leChar:DialogueCharacter = arrayCharacters[i];
				if(leChar != null) {
					switch(arrayCharacters[i].jsonFile.dialogue_pos) {
						case 'left':
							leChar.x -= scrollSpeed * elapsed;
						case 'center':
							leChar.y += scrollSpeed * elapsed;
						case 'right':
							leChar.x += scrollSpeed * elapsed;
					}
					leChar.alpha -= elapsed * 10;
				}
			}

			if(box == null && bgFade == null) {
				for (i in 0...arrayCharacters.length) {
					var leChar:DialogueCharacter = arrayCharacters[0];
					if(leChar != null) {
						arrayCharacters.remove(leChar);
						leChar.kill();
						remove(leChar);
						leChar.destroy();
					}
				}
				finishThing();
				kill();
			}
		}
		super.update(elapsed);
	}

	var lastCharacter:Int = -1;
	var lastBoxType:String = '';
	function startNextDialog():Void
	{
		var curDialogue:DialogueLine = null;
		//Walk past null or missing lines. The old do/while read the same index forever,
		//so one null entry froze the game.
		while(currentText < dialogueList.dialogue.length)
		{
			curDialogue = dialogueList.dialogue[currentText];
			if(curDialogue != null) break;
			currentText++;
		}
		if(curDialogue == null)
		{
			//Nothing left to show. Leave the index at the end, so the next press goes
			//through the normal close path instead of freezing here.
			currentText = dialogueList.dialogue.length;
			return;
		}

		if(curDialogue.text == null || curDialogue.text.length < 1) curDialogue.text = ' ';
		if(curDialogue.boxState == null) curDialogue.boxState = 'normal';
		if(curDialogue.speed == null || Math.isNaN(curDialogue.speed)) curDialogue.speed = 0.05;

		var animName:String = curDialogue.boxState;
		var boxType:String = textBoxTypes[0];
		for (i in 0...textBoxTypes.length) {
			if(textBoxTypes[i] == animName) {
				boxType = animName;
			}
		}

		var character:Int = 0;
		box.visible = true;
		for (i in 0...arrayCharacters.length) {
			if(arrayCharacters[i].curCharacter == curDialogue.portrait) {
				character = i;
				break;
			}
		}
		var centerPrefix:String = '';
		var lePosition:String = arrayCharacters[character].jsonFile.dialogue_pos;
		if(lePosition == 'center' && !isPixelStyle) centerPrefix = 'center-';

		if(character != lastCharacter) {
			box.animation.play(centerPrefix + boxType + 'Open', true);
			updateBoxOffsets(box);
			box.flipX = (lePosition == 'left');
		} else if(boxType != lastBoxType) {
			box.animation.play(centerPrefix + boxType, true);
			updateBoxOffsets(box);
		}
		lastCharacter = character;
		lastBoxType = boxType;

		daText.text = curDialogue.text;
		//Week 6's box expects its dark red lettering, not the white speech-bubble text.
		if(isPixelStyle) paintLetters(0xFF3F2021);
		daText.delay = curDialogue.speed;
		daText.sound = curDialogue.sound;
		if(daText.sound == null || daText.sound.trim() == '') daText.sound = 'dialogue';
		
		daText.y = DEFAULT_TEXT_Y;
		if(daText.rows > 2) daText.y -= LONG_TEXT_ADD;

		var char:DialogueCharacter = arrayCharacters[character];
		if(char != null) {
			char.playAnim(curDialogue.expression, daText.finishedText);
			if(char.animation.curAnim != null) {
				var rate:Float = 24 - (((curDialogue.speed - 0.05) / 5) * 480);
				if(rate < 12) rate = 12;
				else if(rate > 48) rate = 48;
				char.animation.curAnim.frameRate = rate;
			}
		}
		currentText++;

		if(nextDialogueThing != null) {
			nextDialogueThing();
		}
	}

	/**
	 * Colours the dialogue text. The alphabet keeps its sprites in `letters`, and draws a single
	 * `fontText` instead for languages the bitmap atlas cannot spell, so both are painted here.
	 * This used to walk the group's `members` with a cast, which threw when a member was null.
	 */
	function paintLetters(color:FlxColor):Void
	{
		if(daText == null) return;

		if(daText.fontText != null) daText.fontText.color = color;
		for(letter in daText.letters)
			if(letter != null) letter.color = color;
	}

	public static function parseDialogue(path:String):DialogueFile {
		var raw:String = null;
		#if MODS_ALLOWED
		if (FileSystem.exists(path)) raw = File.getContent(path);
		#end
		//A build can keep the data in the asset package instead of on disk, in which case
		//the path in `data/` only answers through Assets.
		if (raw == null) {
			try raw = Assets.getText(path) catch(e:Dynamic) raw = null;
		}
		return parseDialogueText(raw, path);
	}

	/** Parses dialogue JSON that was already read, for callers that can load it either way. */
	public static function parseDialogueText(rawData:String, ?path:String):DialogueFile {
		var parsed:DialogueFile = null;
		if (rawData != null && rawData.length > 0) {
			try parsed = Json.parse(rawData) catch(e:Dynamic) parsed = null;
		}
		if (parsed == null) parsed = dummy();
		translateDialogue(parsed, path);
		return parsed;
	}

	/**
	 * Every dialogue line is looked up in the active language first, so translators can
	 * add `dialogue/<file>/<line>` phrases to their .lang file.
	 * Lines that aren't translated fall back to the English text from the .json file.
	 */
	public static function translateDialogue(dialogueFile:DialogueFile, path:String):Void {
		if(dialogueFile == null || dialogueFile.dialogue == null || path == null) return;

		var fileName:String = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(path));
		for (i in 0...dialogueFile.dialogue.length) {
			var line:DialogueLine = dialogueFile.dialogue[i];
			if(line == null || line.text == null || line.text.length < 1) continue;

			line.text = Language.getPhrase('dialogue_' + fileName + '_' + i, line.text);
		}
	}

	inline public static function dummy():DialogueFile
	{
		return { dialogue: [
			{
				expression: "talk",
				text: "DIALOGUE NOT FOUND",
				boxState: "normal",
				speed: 0.05,
				portrait: "bf"
			}
		]};
	}

	public static function updateBoxOffsets(box:FlxSprite) { //Had to make it static because of the editors
		box.centerOffsets();
		box.updateHitbox();

		// `offset` is in screen pixels, and updateHitbox() sets it so a scaled sprite still
		// sits at box.x/y. The values below are for the 0.9 speech bubble; replacing the
		// offset on the 6x pixel box pushed it off-screen (up and to the left). Keep the
		// offset updateHitbox() gave a scaled box and only move it a little.
		if(box.scale.x > 1 || box.scale.y > 1) {
			if(!box.flipX) box.offset.y += 10;
			return;
		}

		if(box.animation.curAnim.name.startsWith('angry')) {
			box.offset.set(50, 65);
		} else if(box.animation.curAnim.name.startsWith('center-angry')) {
			box.offset.set(50, 30);
		} else {
			box.offset.set(10, 0);
		}
		
		if(!box.flipX) box.offset.y += 10;
	}
}
