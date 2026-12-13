package backend;

/**
 * TEMPORARY diagnostic for the start-up crash.
 *
 * Writes every start-up step to bootlog.txt in the game folder, and writes the exception
 * plus its call stack when a state's create() throws. The window that shows the plain
 * "Null Object Reference" box hides the stack, so this file is the only way to see it.
 * Remove this class and its calls once the crash is found.
 */
class BootLog
{
	static var text:String = '';

	public static function log(msg:String):Void
	{
		var line:String = Date.now().toString() + '  ' + msg;
		Sys.println('[boot] ' + line);
		text += line + '\n';
		write();
	}

	public static function crash(where:String, e:Dynamic):Void
	{
		var stack:String = haxe.CallStack.toString(haxe.CallStack.exceptionStack(true));
		log('CRASH in ' + where + ': ' + Std.string(e));
		log('STACK:\n' + stack);
	}

	static function write():Void
	{
		try
		{
			sys.io.File.saveContent('bootlog.txt', text);
		}
		catch (e:Dynamic) {}
	}
}
