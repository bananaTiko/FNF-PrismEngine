package objects;

import haxe.Json;
import openfl.utils.Assets;
import flixel.text.FlxText.FlxTextAlign;

enum Alignment
{
	LEFT;
	CENTERED;
	RIGHT;
}

class Alphabet extends FlxSpriteGroup
{
	public var text(default, set):String;

	public var bold:Bool = false;
	public var letters:Array<AlphaCharacter> = [];

	public var isMenuItem:Bool = false;
	public var targetY:Int = 0;
	public var changeX:Bool = true;
	public var changeY:Bool = true;

	public var alignment(default, set):Alignment = LEFT;
	public var scaleX(default, set):Float = 1;
	public var scaleY(default, set):Float = 1;
	public var rows:Int = 0;

	public var distancePerItem:FlxPoint = new FlxPoint(20, 120);
	public var startPosition:FlxPoint = new FlxPoint(0, 0); //for the calculations

	//Languages whose script the bitmap alphabet can't draw (Cyrillic, Japanese, Korean...) set
	//Language.alphabetFont, and then the text is drawn with that font instead of the atlas
	public var fontText:FlxText = null;
	public static function usesFont():Bool
	{
		return Language.alphabetFont != null && Language.alphabetFont.length > 0;
	}

	public function new(x:Float, y:Float, text:String = "", ?bold:Bool = true)
	{
		super(x, y);

		this.startPosition.x = x;
		this.startPosition.y = y;
		this.bold = bold;
		this.text = text;
	}

	public function setAlignmentFromString(align:String)
	{
		switch(align.toLowerCase().trim())
		{
			case 'right':
				alignment = RIGHT;
			case 'center' | 'centered':
				alignment = CENTERED;
			default:
				alignment = LEFT;
		}
	}

	private function set_alignment(align:Alignment)
	{
		alignment = align;
		updateAlignment();
		return align;
	}

	private function updateAlignment()
	{
		updateAlignmentLetters();
	}

	private function updateAlignmentLetters()
	{
		if(fontText != null)
		{
			switch(alignment)
			{
				case CENTERED:
					fontText.alignment = FlxTextAlign.CENTER;
				case RIGHT:
					fontText.alignment = FlxTextAlign.RIGHT;
				default:
					fontText.alignment = FlxTextAlign.LEFT;
			}
		}

		for (letter in letters)
		{
			var newOffset:Float = 0;
			switch(alignment)
			{
				case CENTERED:
					newOffset = letter.rowWidth / 2;
				case RIGHT:
					newOffset = letter.rowWidth;
				default:
					newOffset = 0;
			}
	
			letter.offset.x -= letter.alignOffset;
			letter.alignOffset = newOffset * scale.x;
			letter.offset.x += letter.alignOffset;
		}
	}

	private function set_text(newText:String)
	{
		newText = newText.replace('\\n', '\n');
		clearLetters();

		//Rich text tags (see parseTags) are stripped before anything measures the string
		var styled:Array<StyledChar> = parseTags(newText);
		var plain:String = plainText(styled);

		if(usesFont() || !canDrawAll(plain))
			buildFontText(plain);
		else
			createLetters(plain, styled);
		updateAlignment();
		this.text = plain;
		return plain;
	}

	/**
	 * Reads the tag syntax Better Alphabet uses, so menu text can be styled inline:
	 * `<b>` bold, `<c=RRGGBB>` color, `<a=0.5>` alpha, `<s=1.5>` scale, `<W>` wavy, `<S>` shake.
	 * Every one of them is closed by its own `</b>`, `</c>`, `</a>`, `</s>`, `</W>` or `</S>`.
	 * Anything else between angle brackets is left in the text untouched.
	 */
	public static function parseTags(raw:String):Array<StyledChar>
	{
		var out:Array<StyledChar> = [];
		if(raw == null) return out;

		var style:LetterStyle = new LetterStyle();
		var stack:Array<LetterStyle> = [];
		var i:Int = 0;
		while (i < raw.length)
		{
			var character:String = raw.charAt(i);
			if(character == '<')
			{
				var close:Int = raw.indexOf('>', i + 1);
				if(close > i)
				{
					var tag:String = raw.substring(i + 1, close).trim();
					var opened:Bool = applyTag(tag, style, stack);
					if(opened)
					{
						i = close + 1;
						continue;
					}
				}
			}
			out.push({char: character, style: style});
			i++;
		}
		return out;
	}

	static function applyTag(tag:String, style:LetterStyle, stack:Array<LetterStyle>):Bool
	{
		if(tag.length < 1) return false;

		if(tag.charAt(0) == '/')
		{
			var closing:String = tag.substr(1).toLowerCase();
			switch(closing)
			{
				case 'b', 'c', 'a', 's', 'w':
					var previous:LetterStyle = (stack.length > 0) ? stack.pop() : new LetterStyle();
					style.bold = previous.bold;
					style.color = previous.color;
					style.alpha = previous.alpha;
					style.scale = previous.scale;
					style.wave = previous.wave;
					style.shake = previous.shake;
					return true;
				default:
					return false;
			}
		}

		var lower:String = tag.toLowerCase();
		var push:Bool = false;
		if(lower == 'b')
		{
			style.bold = true;
			push = true;
		}
		else if(lower == 'w')
		{
			style.wave = true;
			push = true;
		}
		else if(tag == 'S') //uppercase, lowercase <s> is scale
		{
			style.shake = true;
			push = true;
		}
		else if(lower.startsWith('c='))
		{
			var hex:String = lower.substr(2).replace('#', '');
			var parsed:Bool = false;
			try
			{
				style.color = Std.parseInt('0x' + hex);
				parsed = true;
			}
			catch(e:Dynamic) {}
			if(!parsed) return false;
			push = true;
		}
		else if(lower.startsWith('a='))
		{
			var value:Float = Std.parseFloat(lower.substr(2));
			if(Math.isNaN(value)) return false;
			style.alpha = Math.max(0, Math.min(1, value));
			push = true;
		}
		else if(lower.startsWith('s='))
		{
			var value:Float = Std.parseFloat(lower.substr(2));
			if(Math.isNaN(value) || value <= 0) return false;
			style.scale = value;
			push = true;
		}
		else return false;

		if(push) stack.push(copyStyle(style));
		return true;
	}

	static function copyStyle(style:LetterStyle):LetterStyle
	{
		var copy:LetterStyle = new LetterStyle();
		copy.bold = style.bold;
		copy.color = style.color;
		copy.alpha = style.alpha;
		copy.scale = style.scale;
		copy.wave = style.wave;
		copy.shake = style.shake;
		return copy;
	}

	static function plainText(styled:Array<StyledChar>):String
	{
		var out:String = '';
		for (entry in styled) out += entry.char;
		return out;
	}

	/**
	 * True when the loaded atlas has a letter for every character in `text`. Text the
	 * atlas can't draw at all is rendered with the language's font instead of a row of
	 * "?" placeholders.
	 */
	public static function canDrawAll(text:String):Bool
	{
		if(AlphaCharacter.allLetters == null) return true;

		for (i in 0...text.length)
		{
			var character:String = text.charAt(i);
			if(character == ' ' || character == '\n' || character == '\t') continue;
			if(!AlphaCharacter.allLetters.exists(character.toLowerCase())) return false;
		}
		return true;
	}

	function buildFontText(newText:String)
	{
		if(fontText == null)
		{
			var fontKey:String = (Language.alphabetFont != null && Language.alphabetFont.length > 0) ? Language.alphabetFont : 'vcr.ttf';
			fontText = new FlxText(0, 0, 0, '', 40);
			fontText.setFormat(Paths.font(fontKey), 40, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			fontText.borderSize = 2;
			add(fontText);
		}
		fontText.text = newText;
		fontText.scale.set(scaleX, scaleY);
		fontText.visible = newText.length > 0;
	}

	public function clearLetters()
	{
		var i:Int = letters.length;
		while (i > 0)
		{
			--i;
			var letter:AlphaCharacter = letters[i];
			if(letter != null)
			{
				letter.kill();
				letters.remove(letter);
				remove(letter);
			}
		}
		letters = [];
		_effects = [];
		rows = 0;
		if(fontText != null) fontText.text = '';
	}

	public function setScale(newX:Float, newY:Null<Float> = null)
	{
		var lastX:Float = scale.x;
		var lastY:Float = scale.y;
		if(lastX == 0) lastX = 1;
		if(lastY == 0) lastY = 1;
		if(newY == null) newY = newX;
		@:bypassAccessor
			scaleX = newX;
		@:bypassAccessor
			scaleY = newY;

		scale.x = newX;
		scale.y = newY;
		softReloadLetters(newX / lastX, newY / lastY);
	}

	private function set_scaleX(value:Float)
	{
		if (value == scaleX) return value;

		//Scaling up from 0 has no ratio: the letters are rebuilt at their base position
		var ratio:Float = (scale.x != 0) ? value / scale.x : 1;
		scale.x = value;
		scaleX = value;
		softReloadLetters(ratio, 1);
		return value;
	}

	private function set_scaleY(value:Float)
	{
		if (value == scaleY) return value;

		var ratio:Float = (scale.y != 0) ? value / scale.y : 1;
		scale.y = value;
		scaleY = value;
		softReloadLetters(1, ratio);
		return value;
	}

	public function softReloadLetters(ratioX:Float = 1, ratioY:Null<Float> = null)
	{
		if(ratioY == null) ratioY = ratioX;

		if(fontText != null) fontText.scale.set(scaleX, scaleY);

		for (letter in letters)
		{
			if(letter != null)
			{
				letter.setupAlphaCharacter(
					(letter.x - x) * ratioX + x,
					(letter.y - y) * ratioY + y
				);
			}
		}
	}

	//Letters inside a <W> or <S> tag drift from where the layout put them
	var _effects:Array<LetterEffect> = [];
	var _effectTime:Float = 0;
	function updateLetterEffects(elapsed:Float)
	{
		if(_effects.length < 1) return;

		_effectTime += elapsed;
		for (i => effect in _effects)
		{
			if(effect.wave) effect.letter.y = effect.baseY + Math.sin(_effectTime * 6 + i * 0.45) * 7;
			if(effect.shake) effect.letter.x = effect.baseX + FlxG.random.float(-1.5, 1.5);
		}
	}

	override function update(elapsed:Float)
	{
		if (isMenuItem)
		{
			var lerpVal:Float = Math.exp(-elapsed * 9.6);
			if(changeX)
				x = FlxMath.lerp((targetY * distancePerItem.x) + startPosition.x, x, lerpVal);
			if(changeY)
				y = FlxMath.lerp((targetY * 1.3 * distancePerItem.y) + startPosition.y, y, lerpVal);
		}
		updateLetterEffects(elapsed);
		super.update(elapsed);
	}

	public function snapToPosition()
	{
		if (isMenuItem)
		{
			if(changeX)
				x = (targetY * distancePerItem.x) + startPosition.x;
			if(changeY)
				y = (targetY * 1.3 * distancePerItem.y) + startPosition.y;
		}
	}

	private static var Y_PER_ROW:Float = 85;

	private function createLetters(newText:String, ?styled:Array<StyledChar> = null)
	{
		var consecutiveSpaces:Int = 0;

		var xPos:Float = 0;
		var rowData:Array<Float> = [];
		rows = 0;
		for (i in 0...newText.length)
		{
			var style:LetterStyle = (styled != null && i < styled.length) ? styled[i].style : null;
			var character:String = (style != null) ? styled[i].char : newText.charAt(i);
			if(character != '\n')
			{
				var spaceChar:Bool = (character == " " || (bold && character == "_"));
				if (spaceChar) consecutiveSpaces++;

				var isAlphabet:Bool = AlphaCharacter.isTypeAlphabet(character.toLowerCase());
				if (AlphaCharacter.allLetters.exists(character.toLowerCase()) && (!bold || !spaceChar))
				{
					if (consecutiveSpaces > 0)
					{
						xPos += 28 * consecutiveSpaces * scaleX;
						rowData[rows] = xPos;
						if(!bold && xPos >= FlxG.width * 0.65)
						{
							xPos = 0;
							rows++;
						}
					}
					consecutiveSpaces = 0;

					var letter:AlphaCharacter = cast recycle(AlphaCharacter, true);
					letter.scale.x = scaleX;
					letter.scale.y = scaleY;
					letter.rowWidth = 0;

					var letterBold:Bool = bold || (style != null && style.bold);
					letter.setupAlphaCharacter(xPos, rows * Y_PER_ROW * scale.y, character, letterBold);
					@:privateAccess letter.parent = this;

					if(style != null)
					{
						if(style.color != null) letter.color = style.color;
						letter.alpha = style.alpha;
						if(style.scale != 1)
						{
							letter.scale.set(scaleX * style.scale, scaleY * style.scale);
							letter.updateHitbox();
						}
						if(style.wave || style.shake)
							_effects.push({letter: letter, wave: style.wave, shake: style.shake, baseX: letter.x, baseY: letter.y});
					}

					letter.row = rows;
					var off:Float = 0;
					if(!bold) off = 2;
					xPos += letter.width + (letter.letterOffset[0] + off) * scale.x;
					rowData[rows] = xPos;

					add(letter);
					letters.push(letter);
				}
			}
			else
			{
				xPos = 0;
				rows++;
			}
		}

		//A row with no letters has no measured width, and a zero scale cannot divide
		var scaleForRow:Float = (scale.x != 0) ? scale.x : 1;
		for (letter in letters)
		{
			var rowW:Float = (letter.row >= 0 && letter.row < rowData.length) ? rowData[letter.row] : 0;
			letter.rowWidth = rowW / scaleForRow;
		}

		if(letters.length > 0) rows++;
	}
}


///////////////////////////////////////////
// ALPHABET LETTERS, SYMBOLS AND NUMBERS //
///////////////////////////////////////////

/*enum LetterType
{
	ALPHABET;
	NUMBER_OR_SYMBOL;
}*/

typedef Letter = {
	?anim:Null<String>,
	?offsets:Array<Float>,
	?offsetsBold:Array<Float>
}

/** The styling collected from a letter's rich text tags. */
class LetterStyle
{
	public var bold:Bool = false;
	public var color:Null<FlxColor> = null;
	public var alpha:Float = 1;
	public var scale:Float = 1;
	public var wave:Bool = false;
	public var shake:Bool = false;

	public function new() {}
}

typedef StyledChar = {
	var char:String;
	var style:LetterStyle;
}

typedef LetterEffect = {
	var letter:AlphaCharacter;
	var wave:Bool;
	var shake:Bool;
	var baseX:Float;
	var baseY:Float;
}

class AlphaCharacter extends FlxSprite
{
	//public static var alphabet:String = "abcdefghijklmnopqrstuvwxyz";
	//public static var numbers:String = "1234567890";
	//public static var symbols:String = "|~#$%()*+-:;<=>@[]^_.,'!?";

	public var image(default, set):String;

	public static var allLetters:Map<String, Null<Letter>>;

	public static function loadAlphabetData(request:String = 'alphabet')
	{
		var path:String = Paths.getPath('images/$request.json');
		#if MODS_ALLOWED
		if(!FileSystem.exists(path))
		#else
		if(!Assets.exists(path, TEXT))
		#end
			path = Paths.getPath('images/alphabet.json');

		allLetters = new Map<String, Null<Letter>>();
		try
		{
			#if MODS_ALLOWED
			var data:Dynamic = Json.parse(File.getContent(path));
			#else
			var data:Dynamic = Json.parse(Assets.getText(path));
			#end

			if(data.allowed != null && data.allowed.length > 0)
			{
				for (i in 0...data.allowed.length)
				{
					var char:String = data.allowed.charAt(i);
					if(char == ' ') continue;
					
					allLetters.set(char.toLowerCase(), null); //Allows character to be used in Alphabet
				}
			}

			if(data.characters != null)
			{
				for (char in Reflect.fields(data.characters))
				{
					var letterData = Reflect.field(data.characters, char);
					var character:String = char.toLowerCase().substr(0, 1);
					if((letterData.animation != null || letterData.normal != null || letterData.bold != null) && allLetters.exists(character))
						allLetters.set(character, {anim: letterData.animation, offsets: letterData.normal, offsetsBold: letterData.bold});
				}
			}
			trace('Reloaded letters successfully ($path)!');
		}
		catch(e:Dynamic)
		{
			FlxG.log.error('Error on loading alphabet data: $e');
			trace('Error on loading alphabet data: $e');
		}

		if(!allLetters.exists('?'))
			allLetters.set('?', {anim: 'question'});
	}

	var parent:Alphabet;
	public var alignOffset:Float = 0; //Don't change this
	public var letterOffset:Array<Float> = [0, 0];

	public var row:Int = 0;
	public var rowWidth:Float = 0;
	public var character:String = '?';
	public function new()
	{
		super(x, y);
		image = 'alphabet';
		antialiasing = ClientPrefs.data.antialiasing;
	}
	
	public var curLetter:Letter = null;
	//Weight the Alphabet asked for. Atlas frames of a different weight may be drawn
	//instead (see setupAlphaCharacter), and the baseline still has to follow this one.
	public var boldLetter:Bool = false;
	public function setupAlphaCharacter(x:Float, y:Float, ?character:String = null, ?bold:Null<Bool> = null)
	{
		this.x = x;
		this.y = y;

		if(parent != null)
		{
			if(bold == null)
				bold = parent.bold;
			this.scale.x = parent.scaleX;
			this.scale.y = parent.scaleY;
		}
		boldLetter = bold == true;
		
		if(character != null)
		{
			this.character = character;
			curLetter = null;
			var lowercase:String = this.character.toLowerCase();
			if(allLetters.exists(lowercase)) curLetter = allLetters.get(lowercase);
			else curLetter = allLetters.get('?');

			var postfix:String = '';
			if(!bold)
			{
				if(isTypeAlphabet(lowercase))
				{
					if(lowercase != this.character)
						postfix = ' uppercase';
					else
						postfix = ' lowercase';
				}
				else postfix = ' normal';
			}
			else postfix = ' bold';

			var alphaAnim:String = lowercase;
			if(curLetter != null && curLetter.anim != null) alphaAnim = curLetter.anim;

			var anim:String = alphaAnim + postfix;

			//Atlases aren't always complete: the Cyrillic ones only have "lowercase", "uppercase"
			//and "bold" frames (never "normal"), and a few letters have no bold frame at all.
			//Any of the letter's own variants beats the "?" placeholder.
			var caseAnim:String = (lowercase != this.character) ? ' uppercase' : ' lowercase';
			var variants:Array<String> = [
				anim,
				alphaAnim + caseAnim,
				alphaAnim + ' uppercase',
				alphaAnim + ' lowercase',
				alphaAnim + ' normal',
				alphaAnim + ' bold'
			];

			var played:Bool = false;
			for (variant in variants)
			{
				animation.addByPrefix(variant, variant, 24);
				if (!animation.exists(variant)) continue;
				animation.play(variant, true);
				played = true;
				break;
			}

			if(!played)
			{
				if(postfix != ' bold') postfix = ' normal';
				anim = 'question' + postfix;
				animation.addByPrefix(anim, anim, 24);
				animation.play(anim, true);
			}
		}
		updateHitbox();
	}

	public static function isTypeAlphabet(c:String) // thanks kade
	{
		var ascii = StringTools.fastCodeAt(c, 0);
		return (ascii >= 65 && ascii <= 90)
			|| (ascii >= 97 && ascii <= 122)
			|| (ascii >= 192 && ascii <= 214)
			|| (ascii >= 216 && ascii <= 246)
			|| (ascii >= 248 && ascii <= 255);
	}

	private function set_image(name:String)
	{
		if(frames == null) //first setup
		{
			image = name;
			frames = Paths.getSparrowAtlas(name);
			return name;
		}

		var lastAnim:String = null;
		if (animation != null)
		{
			lastAnim = animation.name;
		}
		image = name;
		frames = Paths.getSparrowAtlas(name);
		this.scale.x = parent.scaleX;
		this.scale.y = parent.scaleY;
		alignOffset = 0;
		
		if (lastAnim != null)
		{
			animation.addByPrefix(lastAnim, lastAnim, 24);
			animation.play(lastAnim, true);
			
			updateHitbox();
		}
		return name;
	}

	public function updateLetterOffset()
	{
		if (animation.curAnim == null)
		{
			trace(character);
			return;
		}

		var add:Float = 110;
		if(boldLetter)
		{
			if(curLetter != null && curLetter.offsetsBold != null)
			{
				letterOffset[0] = curLetter.offsetsBold[0];
				letterOffset[1] = curLetter.offsetsBold[1];
			}
			add = 70;
		}
		else
		{
			if(curLetter != null && curLetter.offsets != null)
			{
				letterOffset[0] = curLetter.offsets[0];
				letterOffset[1] = curLetter.offsets[1];
			}
		}
		add *= scale.y;
		offset.x += letterOffset[0] * scale.x;
		offset.y += letterOffset[1] * scale.y - (add - height);
	}

	override public function updateHitbox()
	{
		super.updateHitbox();
		updateLetterOffset();
	}
}
