package shaders;

import flixel.system.FlxAssets.FlxShader;
import flixel.addons.display.FlxRuntimeShader;
import lime.graphics.opengl.GLProgram;
import lime.app.Application;

class ErrorHandledShader extends FlxShader implements IErrorHandler
{
	public var shaderName:String = '';
	public dynamic function onError(error:Dynamic):Void {}
	public function new(?shaderName:String)
	{
		this.shaderName = shaderName;
		super();
	}

	override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			final res = super.__createGLProgram(vertexSource, fragmentSource);
			return res;
		}
		catch (error)
		{
			ErrorHandledShader.crashSave(this.shaderName, error, onError);
			return null;
		}
	}
	
	public static function crashSave(shaderName:String, error:Dynamic, onError:Dynamic) // prevent the app from dying immediately
	{
		if(shaderName == null || shaderName.length < 1) shaderName = 'unnamed';
		var alertTitle:String = 'Error on Shader: "$shaderName"';

		trace(error);

		#if !debug
		// Save a crash log on Release builds. This is the handler for a failed shader, so nothing in
		// it may throw: the error itself is a Dynamic (not a String), the crash folder can be
		// read-only, and a shader name can hold a path separator.
		var shownName:String = shaderName.split('/').join('_').split('\\').join('_');
		var dateNow:String = Date.now().toString().replace(" ", "_").replace(":", "'");

		var crashLogPath:String = './crash/shader_${shownName}_${dateNow}.txt';
		try
		{
			if (!FileSystem.exists('./crash/'))
				FileSystem.createDirectory('./crash/');

			File.saveContent(crashLogPath, Std.string(error));
		}
		catch (fail:Dynamic)
		{
			crashLogPath = null;
		}

		if (crashLogPath != null)
			showAlert('Error log saved at: $crashLogPath', alertTitle);
		else
			showAlert('The shader failed and the log could not be saved. Check the trace log instead.', alertTitle);
		#else
		showAlert('Error logs aren\'t created on debug builds, check the trace log instead.', alertTitle);
		#end

		onError(error);
	}

	/** The alert can only fail (and take the game with it) when there is no window to show it in. */
	static function showAlert(message:String, title:String):Void
	{
		try
		{
			var app = Application.current;
			if (app != null && app.window != null)
				app.window.alert(message, title);
		}
		catch (e:Dynamic) {}
	}
}

class ErrorHandledRuntimeShader extends FlxRuntimeShader implements IErrorHandler
{
	public var shaderName:String = '';
	public dynamic function onError(error:Dynamic):Void {}
	public function new(?shaderName:String, ?fragmentSource:String, ?vertexSource:String)
	{
		this.shaderName = shaderName;
		super(fragmentSource, vertexSource);
	}

	override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			final res = super.__createGLProgram(vertexSource, fragmentSource);
			return res;
		}
		catch (error)
		{
			ErrorHandledShader.crashSave(this.shaderName, error, onError);
			return null;
		}
	}
}

interface IErrorHandler
{
	public var shaderName:String;
	public dynamic function onError(error:Dynamic):Void;
}