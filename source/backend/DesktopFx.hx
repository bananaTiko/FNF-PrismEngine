package backend;

#if windows
import winapi.WindowsAPI;
import winapi.WindowsAPI.WindowsVersion;
import winapi.gdi.WindowsGDI;
import winapi.gdi.WindowsGDIThread;
#end

/**
 * Facade over the Windows payload that ships with `sl-windows-api`.
 *
 * The dependency is the native half of Slushi Engine's `funkinscsource/slushi/windows`
 * folder: the GDI screen effects (`winapi.gdi.WindowsGDI`), the desktop/window calls
 * (`winapi.WindowsAPI`) and the console helpers. It was already a dependency of this
 * project but nothing called it, so the whole payload was dead weight in the build.
 *
 * Two rules keep it from surprising anyone:
 *  - every call needs `ClientPrefs.data.desktopEffects` on, because these act on the
 *    player's desktop and not only on the game window;
 *  - nothing runs at load time. The effects need `start()`, which spawns the library's
 *    own thread, and `stop()` puts the desktop back the way it was.
 */
class DesktopFx
{
	/** GDI effects the library can run, in the order the docs list them. */
	public static final EFFECTS:Array<String> = ['DrawIcons', 'ScreenBlink', 'ScreenGlitches', 'ScreenTunnel', 'ScreenShake'];

	/** True when the platform has the payload at all (Windows C++ builds). */
	public static inline function isSupported():Bool
	{
		#if windows
		return true;
		#else
		return false;
		#end
	}

	/** True when the player allowed desktop effects. */
	public static inline function isEnabled():Bool
	{
		#if windows
		return ClientPrefs.data.desktopEffects == true;
		#else
		return false;
		#end
	}

	public static inline function isEffectName(name:String):Bool
	{
		return name != null && EFFECTS.contains(name);
	}

	/** Starts the effect thread. Harmless to call more than once. */
	public static function start():Bool
	{
		#if windows
		if (!isEnabled()) return false;
		WindowsGDIThread.runningThread = true;
		WindowsGDIThread.initWindowsGDIThread();
		return true;
		#else
		return false;
		#end
	}

	/**
	 * Adds (or replaces) a GDI effect and starts it right away.
	 * @param name One of `EFFECTS`.
	 * @param wait Milliseconds between updates; 0 runs every tick of the payload thread.
	 */
	public static function addEffect(name:String, wait:Float = 0):Bool
	{
		#if windows
		if (!isEnabled() || !isEffectName(name)) return false;
		start();
		WindowsGDI.prepareGDIEffect(name, wait);
		WindowsGDI.enableGDIEffect(name, true);
		return WindowsGDIThread.gdiEffects.exists(name);
		#else
		return false;
		#end
	}

	public static function setEffectEnabled(name:String, on:Bool):Void
	{
		#if windows
		if (!isEnabled() || !isEffectName(name)) return;
		WindowsGDI.enableGDIEffect(name, on);
		#end
	}

	public static function setEffectWait(name:String, wait:Float):Void
	{
		#if windows
		if (!isEnabled() || !isEffectName(name)) return;
		WindowsGDI.setGDIEffectWaitTime(name, wait);
		#end
	}

	public static function removeEffect(name:String):Void
	{
		#if windows
		WindowsGDI.removeGDIEffect(name);
		#end
	}

	/** Removes every effect and stops the payload thread. */
	public static function stop():Void
	{
		#if windows
		WindowsGDIThread.stopWindowsGDIThread();
		#end
	}

	// ------------------------------------------------------------------ desktop

	/** Hides or shows the taskbar. Restored by `restoreDesktop()`. */
	public static function setTaskbarHidden(hide:Bool):Void
	{
		#if windows
		if (!isEnabled()) return;
		WindowsAPI.hideTaskbar(hide);
		#end
	}

	/** Hides or shows the desktop icons. Restored by `restoreDesktop()`. */
	public static function setDesktopIconsHidden(hide:Bool):Void
	{
		#if windows
		if (!isEnabled()) return;
		WindowsAPI.hideDesktopIcons(hide);
		#end
	}

	/**
	 * Sets the desktop wallpaper. The previous one is saved first, so
	 * `restoreDesktop()` can put it back.
	 */
	public static function setWallpaper(path:String):Bool
	{
		#if windows
		if (!isEnabled() || path == null || !sys.FileSystem.exists(path)) return false;
		WindowsAPI.saveCurrentWindowsWallpaper();
		WindowsAPI.setWallpaper(path);
		return true;
		#else
		return false;
		#end
	}

	/** Puts back the wallpaper, taskbar, icons and window colours this class changed. */
	public static function restoreDesktop():Void
	{
		#if windows
		WindowsAPI.resetWindowsFuncs();
		#end
	}

	/** Saves a screenshot of the desktop to `path`. */
	public static function screenshot(path:String):Bool
	{
		#if windows
		if (!isEnabled() || path == null) return false;
		WindowsAPI.windowsScreenShot(path);
		return sys.FileSystem.exists(path);
		#else
		return false;
		#end
	}

	// ------------------------------------------------------------------- window

	public static function setWindowAlpha(alpha:Float):Void
	{
		#if windows
		if (!isEnabled()) return;
		WindowsAPI.setWindowOppacity(FlxMath.bound(alpha, 0, 1));
		#end
	}

	public static function getWindowAlpha():Float
	{
		#if windows
		return WindowsAPI.getWindowOppacity();
		#else
		return 1;
		#end
	}

	public static function setWindowBorderColor(r:Int, g:Int, b:Int):Void
	{
		#if windows
		if (!isEnabled()) return;
		WindowsAPI.setWindowBorderColor(r, g, b);
		#end
	}

	public static function notify(title:String, desc:String):Void
	{
		#if windows
		if (!isEnabled()) return;
		WindowsAPI.sendWindowsNotification(title, desc);
		#end
	}

	// --------------------------------------------------------------- system info

	/** OS version as a readable string, or "Unknown" off Windows. */
	public static function windowsVersionName():String
	{
		#if windows
		return switch (WindowsAPI.getWindowsVersion())
		{
			case Windows_11: 'Windows 11';
			case Windows_10: 'Windows 10';
			case Windows_8_1: 'Windows 8.1';
			case Windows_8: 'Windows 8';
			case Windows_7: 'Windows 7';
			case Unknown: 'Unknown';
		};
		#else
		return 'Unknown';
		#end
	}

	/** Installed physical RAM in GB, or 0 when it cannot be read. */
	public static inline function installedRAM():Float
	{
		return Native.getRAM();
	}

	/** The game window handle as a number, or 0 when it cannot be read. */
	public static inline function windowHandle():Float
	{
		return Native.getHWNDWindow();
	}
}
