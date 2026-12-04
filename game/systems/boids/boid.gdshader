shader_type canvas_item;

// Sprite-sheet layout of the BoidType, set per type by BoidRenderer.
uniform int hframes = 1;
uniform int vframes = 1;

void vertex() {
	// QuadMesh UVs follow 3D (y up); 2D has y down, so v is flipped.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	// INSTANCE_CUSTOM.xy = column and row of the frame this boid shows.
	UV = (INSTANCE_CUSTOM.xy + uv) / vec2(float(hframes), float(vframes));
}