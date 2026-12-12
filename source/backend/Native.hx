package backend;

import lime.app.Application;
import lime.system.Display;
import lime.system.System;

import flixel.util.FlxColor;

#if (cpp && windows)
// The last three libraries belong to sl-windows-api's native code. Project.xml keeps
// winapi.WindowsAPI in the build for scripts, but the library links its system libraries
// through build.xml entries gated on HX_WINDOWS, which is not the condition hxcpp checks
// for the target, so the reference could arrive without the libraries. Declaring them here
// (this class is only compiled on Windows) keeps the link working either way.
@:buildXml('
<target id="haxe">
	<lib name="dwmapi.lib" if="windows"/>
	<lib name="gdi32.lib" if="windows"/>
	<lib name="user32.lib" if="windows"/>
	<lib name="ntdll.lib" if="windows"/>
	<lib name="advapi32.lib" if="windows"/>
</target>
')
@:cppFileCode('
#include <windows.h>
#include <dwmapi.h>
#include <winuser.h>
#include <wingdi.h>

#define attributeDarkMode 20
#define attributeDarkModeFallback 19

#define attributeCaptionColor 34
#define attributeTextColor 35
#define attributeBorderColor 36

struct HandleData {
	DWORD pid = 0;
	HWND handle = 0;
};

BOOL CALLBACK findByPID(HWND handle, LPARAM lParam) {
	DWORD targetPID = ((HandleData*)lParam)->pid;
	DWORD curPID = 0;

	GetWindowThreadProcessId(handle, &curPID);
	if (targetPID != curPID || GetWindow(handle, GW_OWNER) != (HWND)0 || !IsWindowVisible(handle)) {
		return TRUE;
	}

	((HandleData*)lParam)->handle = handle;
	return FALSE;
}

HWND curHandle = 0;
void getHandle() {
	if (curHandle == (HWND)0) {
		HandleData data;
		data.pid = GetCurrentProcessId();
		EnumWindows(findByPID, (LPARAM)&data);
		curHandle = data.handle;
	}
}
')
#end
class Native
{
	/**
	 * Handle of this process's main window, as a number, or 0 when it cannot be found.
	 *
	 * A Windows handle is pointer sized, so it is returned as a Float: a double holds
	 * every handle value exactly, while an Int would cut a 64-bit pointer in half.
	 * Cast it back with `(HWND)(intptr_t)value` in native code.
	 */
	#if (cpp && windows)
	@:functionCode('
		getHandle();
		return (double)(INT_PTR)curHandle;
	')
	public static function getHWNDWindow():Float
	{
		return 0;
	}
	#else
	public static function getHWNDWindow():Float
	{
		return 0;
	}
	#end

	/**
	 * Installed physical RAM in gigabytes, or 0 when Windows cannot report it.
	 *
	 * `GetPhysicallyInstalledSystemMemory` is looked up at call time so builds against
	 * an older Windows SDK still link; the fallback is the total physical memory that
	 * `GlobalMemoryStatusEx` reports.
	 */
	#if (cpp && windows)
	@:functionCode('
		typedef BOOL (WINAPI *PfnGetPhysicallyInstalledSystemMemory)(PULONGLONG);
		PfnGetPhysicallyInstalledSystemMemory pfn = (PfnGetPhysicallyInstalledSystemMemory)
			GetProcAddress(GetModuleHandleW(L"kernel32.dll"), "GetPhysicallyInstalledSystemMemory");

		ULONGLONG memoryKB = 0;
		if (pfn != NULL && pfn(&memoryKB) && memoryKB > 0)
			return (double)memoryKB / 1048576.0;

		MEMORYSTATUSEX status;
		status.dwLength = sizeof(status);
		if (GlobalMemoryStatusEx(&status))
			return (double)status.ullTotalPhys / 1073741824.0;

		return 0.0;
	')
	public static function getRAM():Float
	{
		return 0;
	}
	#else
	public static function getRAM():Float
	{
		return 0;
	}
	#end

	public static function __init__():Void
	{
		registerDPIAware();
	}

	/**
	 * Whether this build carries the Windows desktop/GDI payload (see `backend.DesktopFx`).
	 * Also keeps that facade in the build so its Windows branches are compiled and checked.
	 */
	public static function hasDesktopEffects():Bool
	{
		return DesktopFx.isSupported();
	}

	public static function registerDPIAware():Void
	{
		#if (cpp && windows)
		// DPI Scaling fix for windows 
		// this shouldn't be needed for other systems
		// Credit to YoshiCrafter29 for finding this function
		untyped __cpp__('
			SetProcessDPIAware();	
			#ifdef DPI_AWARENESS_CONTEXT
			SetProcessDpiAwarenessContext(
				#ifdef DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				#else
				DPI_AWARENESS_CONTEXT_SYSTEM_AWARE
				#endif
			);
			#endif
		');
		#end
	}

	private static var fixedScaling:Bool = false;
	public static function fixScaling():Void
	{
		if (fixedScaling) return;
		fixedScaling = true;

		#if (cpp && windows)
		final display:Null<Display> = System.getDisplay(0);
		if (display != null)
		{
			final dpiScale:Float = display.dpi / 96;
			@:privateAccess Application.current.window.width = Std.int(Main.game.width * dpiScale);
			@:privateAccess Application.current.window.height = Std.int(Main.game.height * dpiScale);

			//The window may not be attached to a display yet, and reading its bounds then throws.
			final windowDisplay:Null<Display> = Application.current.window.display;
			if (windowDisplay != null)
			{
				Application.current.window.x = Std.int((windowDisplay.bounds.width - Application.current.window.width) / 2);
				Application.current.window.y = Std.int((windowDisplay.bounds.height - Application.current.window.height) / 2);
			}
		}

		untyped __cpp__('
			getHandle();
			if (curHandle != (HWND)0) {
				HDC curHDC = GetDC(curHandle);
				RECT curRect;
				GetClientRect(curHandle, &curRect);
				FillRect(curHDC, &curRect, (HBRUSH)GetStockObject(BLACK_BRUSH));
				ReleaseDC(curHandle, curHDC);
			}
		');
		#end
	}
}