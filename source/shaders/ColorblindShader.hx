package shaders;

import flixel.system.FlxAssets.FlxShader;
import openfl.filters.ShaderFilter;

/**
 * Colour-vision-deficiency filter.
 *
 * Each mode is the standard daltonize colour matrix for that deficiency, so reds and greens (or
 * blues and greens) that used to collapse into the same shade become distinguishable instead of
 * just tinted. Used as a camera filter, so it covers the stage and the HUD in one pass.
 */
class ColorblindShader extends FlxShader
{
	public static final OFF:String = 'Off';
	public static final MODES:Array<String> = [
		OFF,
		'Protanopia',
		'Protanomaly',
		'Deuteranopia',
		'Deuteranomaly',
		'Tritanopia',
		'Tritanomaly',
		'Achromatopsia',
		'Achromatomaly'
	];

	/**
	 * Row-major matrices: output channel = row . input rgb.
	 * Protanopia (no red cones), deuteranopia (no green cones), tritanopia (no blue cones).
	 */
	static final MATRICES:Map<String, Array<Float>> = [
		'Protanopia' => [
			0.152286, 1.052583, -0.204868,
			0.114503, 0.786281, 0.099216,
			-0.003882, -0.048116, 1.051998
		],
		'Deuteranopia' => [
			0.367322, 0.860646, -0.227968,
			0.280085, 0.672501, 0.047413,
			-0.011820, 0.042940, 0.968881
		],
		'Tritanopia' => [
			1.255528, -0.076749, -0.178779,
			-0.078411, 0.930809, 0.147602,
			0.004733, 0.691367, 0.303900
		],
		// The -anomaly variants are the milder forms: same cone, reduced sensitivity
		// instead of none, so they keep more of the original colour.
		'Protanomaly' => [
			0.817, 0.183, 0.000,
			0.333, 0.667, 0.000,
			0.000, 0.125, 0.875
		],
		'Deuteranomaly' => [
			0.800, 0.200, 0.000,
			0.258, 0.742, 0.000,
			0.000, 0.142, 0.858
		],
		'Tritanomaly' => [
			0.967, 0.033, 0.000,
			0.000, 0.733, 0.267,
			0.000, 0.183, 0.817
		],
		// Total and partial colour blindness: luma-preserving greys with a slight tint.
		'Achromatopsia' => [
			0.299, 0.587, 0.114,
			0.299, 0.587, 0.114,
			0.299, 0.587, 0.114
		],
		'Achromatomaly' => [
			0.618, 0.320, 0.062,
			0.163, 0.775, 0.062,
			0.163, 0.320, 0.516
		]
	];

	/** One shared filter per mode, so cameras can hold on to the same instance. */
	static var cache:Map<String, ShaderFilter> = [];

	/**
	 * The filter for `mode`, or null when the filter is off. `strength` is 0-1: how much of the
	 * shifted colour to mix in, so a full matrix can be dialled back instead of only on or off.
	 */
	public static function filterFor(mode:String, strength:Float = 1):ShaderFilter
	{
		if (mode == null || mode == OFF || !MATRICES.exists(mode)) return null;

		if (!cache.exists(mode))
		{
			var shader = new ColorblindShader();
			shader.mode = mode;
			cache.set(mode, new ShaderFilter(shader));
		}

		var filter:ShaderFilter = cache.get(mode);
		// Every camera renders through this one shader, so the strength lives on it.
		cast(filter.shader, ColorblindShader).strength = strength;
		return filter;
	}

	public var mode(default, set):String;

	/** 0 keeps the original colours, 1 applies the matrix at full force. */
	public var strength(default, set):Float = 1;

	function set_strength(value:Float):Float
	{
		strength = FlxMath.bound(value, 0, 1);
		colorStrength.value = [strength];
		return strength;
	}

	function set_mode(value:String):String
	{
		mode = value;

		var rows:Array<Float> = MATRICES.get(value);
		if (rows == null)
			rows = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0];

		// GLSL matrices are column-major, so the flat value list transposes the rows above.
		colorMatrix.value = [
			rows[0], rows[3], rows[6],
			rows[1], rows[4], rows[7],
			rows[2], rows[5], rows[8]
		];
		return mode;
	}

	@:glFragmentSource('
		#pragma header

		uniform mat3 colorMatrix;
		uniform float colorStrength;

		void main()
		{
			vec4 col = flixel_texture2D(bitmap, openfl_TextureCoordv);

			// The camera render texture is premultiplied, as everywhere else in Flixel.
			vec3 rgb = col.a > 0.0 ? col.rgb / col.a : col.rgb;
			vec3 shifted = colorMatrix * rgb;

			gl_FragColor = vec4(mix(rgb, shifted, colorStrength) * col.a, col.a);
		}
	')
	public function new()
	{
		super();
		mode = OFF;
		strength = 1;
	}
}
