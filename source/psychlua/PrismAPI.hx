package psychlua;

#if HSCRIPT_ALLOWED
import backend.Paths;

/**
 * Gives Prism scripts the Lua-style globals that HScript does not have, without taking away
 * the real classes HScript already exposes. Everything here is a thin adapter over the same
 * helpers the Lua API uses, so both languages see one engine.
 */
class PrismAPI
{
	static inline function define(script:HScript, name:String, value:Dynamic):Void
		script.defineGlobal(name, value);

	static function logValue(value:Dynamic):Dynamic
	{
		var text:String = Std.string(value);
		if(PlayState.instance != null) PlayState.instance.addTextToDebug(text, FlxColor.WHITE);
		else trace(text);
		return value;
	}

	public static function inject(script:HScript):Void
	{
		if(script.scriptTimers == null) script.scriptTimers = new ScriptTimers();

		// --- Property access, the way Lua scripts spell it ---
		define(script, 'getProperty', function(name:String, ?variable:String = null) {
			// Both Lua spellings work: getProperty('sprite', 'alpha') and getProperty('sprite.alpha')
			if(variable == null && name.contains('.'))
			{
				variable = name.substr(name.indexOf('.') + 1);
				name = name.substr(0, name.indexOf('.'));
			}
			var obj:Dynamic = LuaUtils.getObjectDirectly(name);
			if(variable == null) return obj;
			return obj == null ? null : LuaUtils.getVarInArray(obj, variable);
		});
		define(script, 'setProperty', function(name:String, variable:String, ?value:Dynamic = null) {
			// setProperty('sprite', 'alpha', 0.5) or setProperty('sprite.alpha', 0.5)
			if(value == null && variable != null && name.contains('.'))
			{
				value = variable;
				variable = name.substr(name.indexOf('.') + 1);
				name = name.substr(0, name.indexOf('.'));
			}
			var obj:Dynamic = LuaUtils.getObjectDirectly(name);
			if(obj != null) LuaUtils.setVarInArray(obj, variable, value);
		});
		define(script, 'getPropertyFromClass', function(className:String, variable:String) {
			var cl:Dynamic = Type.resolveClass(className);
			return cl == null ? null : LuaUtils.getVarInArray(cl, variable);
		});
		define(script, 'setPropertyFromClass', function(className:String, variable:String, value:Dynamic) {
			var cl:Dynamic = Type.resolveClass(className);
			if(cl != null) LuaUtils.setVarInArray(cl, variable, value);
		});
		define(script, 'object', function(name:String) return LuaUtils.getObjectDirectly(name));

		// --- Notes ---
		define(script, 'note', function(id:Int) {
			var game:PlayState = PlayState.instance;
			if(game == null || game.notes == null || id < 0 || id >= game.notes.members.length) return null;
			return game.notes.members[id];
		});
		define(script, 'noteCount', function() {
			var game:PlayState = PlayState.instance;
			return (game == null || game.notes == null) ? 0 : game.notes.members.length;
		});

		// --- Audio ---
		define(script, 'playSound', function(name:String, ?volume:Float = 1) return FlxG.sound.play(Paths.sound(name), volume));
		define(script, 'playMusic', function(name:String, ?volume:Float = 1) return FlxG.sound.playMusic(Paths.music(name), volume));

		// --- Timers, with Haxe closures instead of Lua function names ---
		define(script, 'setTimeout', function(name:String, ms:Float, callback:Void->Void) {
			return script.scriptTimers.setTimeout(name, ms / 1000, callback);
		});
		define(script, 'setInterval', function(name:String, ms:Float, callback:Void->Void) {
			return script.scriptTimers.setInterval(name, ms / 1000, callback);
		});
		define(script, 'cancelTimer', function(name:String) return script.scriptTimers.cancel(name));
		define(script, 'clearTimers', function() {
			script.scriptTimers.clear();
			return true;
		});

		// --- Small conveniences: Python-ish, so simple scripts stay short ---
		define(script, 'print', function(value:Dynamic) return logValue(value));
		define(script, 'println', function(value:Dynamic) return logValue(value));
		define(script, 'len', function(value:Dynamic) {
			if(value == null) return 0;
			if(Std.isOfType(value, Array)) return (cast value : Array<Dynamic>).length;
			if(Std.isOfType(value, String)) return (value : String).length;
			return 0;
		});
		define(script, 'str', function(value:Dynamic) return Std.string(value));
		define(script, 'int', function(value:Dynamic) return Std.int(Std.parseFloat(Std.string(value))));
		define(script, 'float', function(value:Dynamic) return Std.parseFloat(Std.string(value)));
		define(script, 'range', function(count:Int) {
			var out:Array<Int> = [];
			for (i in 0...Std.int(Math.max(count, 0))) out.push(i);
			return out;
		});

		// --- Song time, so timing code stays short ---
		define(script, 'songPosition', function():Float return Conductor.songPosition);
		define(script, 'curStep', function():Int return Std.int(Conductor.getStep(Conductor.songPosition)));
		define(script, 'curBeat', function():Int return Std.int(Conductor.getBeat(Conductor.songPosition)));

		// --- Maths ---
		define(script, 'clamp', function(value:Float, min:Float, max:Float):Float
			return Math.max(min, Math.min(max, value)));
		define(script, 'lerp', function(from:Float, to:Float, amount:Float):Float
			return from + (to - from) * amount);
		define(script, 'sign', function(value:Float):Int
			return value > 0 ? 1 : (value < 0 ? -1 : 0));
		define(script, 'random', function(?min:Float = 0, ?max:Float = 1):Float
			return min + Math.random() * (max - min));
		define(script, 'randomInt', function(min:Int, max:Int):Int
			return min + Std.int(Math.random() * (max - min + 1)));
		define(script, 'choose', function(items:Array<Dynamic>):Dynamic {
			if(items == null || items.length < 1) return null;
			return items[Std.int(Math.random() * items.length)];
		});
		define(script, 'snap', function(value:Float, step:Float):Float {
			if(step <= 0) return value;
			return Math.round(value / step) * step;
		});

		// --- Collections ---
		define(script, 'keys', function(map:Dynamic):Array<String> {
			var out:Array<String> = [];
			if(map != null)
				for (key in Reflect.fields(map)) out.push(key);
			return out;
		});
		define(script, 'hasKey', function(map:Dynamic, key:String):Bool
			return map != null && Reflect.hasField(map, key));
		define(script, 'join', function(items:Array<Dynamic>, ?separator:String = ', '):String
			return items == null ? '' : items.join(separator));
		define(script, 'append', function(items:Array<Dynamic>, value:Dynamic):Dynamic {
			if(items != null) items.push(value);
			return value;
		});

		// --- Text: format('score {0} x{1}', [score, combo]) or format('hi {name}', [player]) ---
		define(script, 'format', function(text:String, args:Array<Dynamic>):String {
			if(text == null) return '';
			if(args == null) args = [];

			var regex:EReg = ~/\{([^}]*)\}/g;
			var out:String = '';
			var last:Int = 0;
			var next:Int = 0;

			while(regex.match(text))
			{
				var start:Int = regex.matchedPos().pos;
				var length:Int = regex.matchedPos().len;
				out += text.substring(last, start);

				var key:String = regex.matched(1).trim();
				if(key.length < 1) out += Std.string(args[next++]);
				else
				{
					var index:Null<Int> = Std.parseInt(key);
					if(index != null) out += (index >= 0 && index < args.length) ? Std.string(args[index]) : '';
					else out += (args.length > 0 && args[0] != null && Reflect.hasField(args[0], key)) ? Std.string(Reflect.field(args[0], key)) : '';
				}

				last = start + length;
			}
			return out + text.substr(last);
		});

		// --- Making and placing objects ---
		define(script, 'sprite', function(?image:String = null, ?x:Float = 0, ?y:Float = 0) {
			var result:flixel.FlxSprite = new flixel.FlxSprite(x, y);
			if(image != null && image.length > 0)
			{
				try result.loadGraphic(Paths.image(image))
				catch(e:Dynamic) result.makeGraphic(1, 1, FlxColor.WHITE);
			}
			else result.makeGraphic(1, 1, FlxColor.WHITE);
			return result;
		});
		define(script, 'text', function(content:String, ?x:Float = 0, ?y:Float = 0, ?size:Int = 16) {
			return new flixel.text.FlxText(x, y, 0, content, size);
		});
		define(script, 'add', function(obj:Dynamic):Dynamic {
			var state:flixel.FlxState = FlxG.state;
			if(state != null && obj != null) state.add(cast obj);
			return obj;
		});
		define(script, 'remove', function(obj:Dynamic):Dynamic {
			var state:flixel.FlxState = FlxG.state;
			if(state == null || obj == null) return null;
			return state.remove(cast(obj, flixel.FlxBasic), true);
		});

		// --- Camera ---
		define(script, 'shake', function(?intensity:Float = 0.05, ?duration:Float = 0.5) {
			if(FlxG.camera != null) FlxG.camera.shake(intensity, duration);
		});
		define(script, 'flash', function(?color:Int = FlxColor.WHITE, ?duration:Float = 1) {
			if(FlxG.camera != null) FlxG.camera.flash(color, duration);
		});

		// --- Tweens: tween(sprite, {alpha: 0}, 0.5, 'quadInOut', function() print('done')) ---
		define(script, 'tween', function(target:Dynamic, properties:Dynamic, time:Float, ?ease:Dynamic = null, ?onComplete:Void->Void = null) {
			var options:Dynamic = {};
			if(ease != null)
			{
				var found:Dynamic = Std.isOfType(ease, String) ? Reflect.field(flixel.tweens.FlxEase, ease) : ease;
				if(found != null) options.ease = found;
			}
			if(onComplete != null) options.onComplete = function(_:Dynamic) onComplete();
			return flixel.tweens.FlxTween.tween(target, properties, time, options);
		});
		define(script, 'cancelTweens', function(target:Dynamic) {
			if(target != null) flixel.tweens.FlxTween.cancelTweensOf(target);
		});

		// --- Local events: one script can talk to its own parts ---
		var listeners:Map<String, Array<Dynamic>> = new Map();

		function addListener(name:String, callback:Dynamic):Bool
		{
			if(name == null || callback == null) return false;
			var list:Array<Dynamic> = listeners.get(name);
			if(list == null)
			{
				list = [];
				listeners.set(name, list);
			}
			list.push(callback);
			return true;
		}

		function removeListener(name:String, callback:Dynamic):Bool
		{
			var list:Array<Dynamic> = listeners.get(name);
			if(list == null) return false;

			var removed:Bool = list.remove(callback);
			if(list.length < 1) listeners.remove(name);
			return removed;
		}

		define(script, 'on', function(name:String, callback:Dynamic):Bool return addListener(name, callback));
		define(script, 'once', function(name:String, callback:Dynamic):Bool {
			if(name == null || callback == null) return false;

			var wrapper:Dynamic = null;
			wrapper = function(data:Dynamic) {
				removeListener(name, wrapper);
				//Call the listener once. Retrying with no argument ran its side effects twice.
				try Reflect.callMethod(null, callback, [data])
				catch(e:Dynamic) trace('prism: listener for $name failed: $e');
			};
			return addListener(name, wrapper);
		});
		define(script, 'off', function(name:String):Bool return listeners.remove(name));
		define(script, 'emit', function(name:String, ?data:Dynamic):Int {
			var list:Array<Dynamic> = listeners.get(name);
			if(list == null) return 0;

			var count:Int = 0;
			for (callback in list.copy())
			{
				try {
					Reflect.callMethod(null, callback, [data]);
					count++;
				} catch(e:Dynamic) {
					//Report once. Retrying without the argument ran a listener twice.
					trace('prism: listener for $name failed: $e');
				}
			}
			return count;
		});

		// --- Stop constants, same values the Lua side uses ---
		define(script, 'Function_Continue', LuaUtils.Function_Continue);
		define(script, 'Function_Stop', LuaUtils.Function_Stop);
		define(script, 'Function_StopLua', LuaUtils.Function_StopLua);
		define(script, 'Function_StopHScript', LuaUtils.Function_StopHScript);
		define(script, 'Function_StopAll', LuaUtils.Function_StopAll);

		define(script, 'MathUtils', backend.MathUtils);
	}
}
#end
