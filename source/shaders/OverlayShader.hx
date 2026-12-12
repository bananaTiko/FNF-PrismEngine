package shaders;

import flixel.system.FlxAssets.FlxShader;

class OverlayShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header
		uniform vec4 uBlendColor;

		// GLSL has no named arguments: the old signature here read "base:Vec3" and "Vec3", which no
		// driver accepts, so this shader could never compile. It is plain vec3 now.
		vec3 blendLighten(vec3 base, vec3 blend) {
			return mix(
				1.0 - 2.0 * (1.0 - base) * (1.0 - blend),
				2.0 * base * blend,
				step( base, vec3(0.5) )
			);
		}

		vec4 blendLighten(vec4 base, vec4 blend, float opacity)
		{
			return vec4(
				mix(base.rgb, blendLighten(base.rgb, blend.rgb), opacity),
				mix(base.a, blend.a, opacity)
			);
		}

		void main()
		{
			vec4 base = texture2D(bitmap, openfl_TextureCoordv);
			gl_FragColor = blendLighten(base, uBlendColor, uBlendColor.a);
		}')
	public function new()
	{
		super();
	}
}
