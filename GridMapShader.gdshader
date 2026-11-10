shader_type spatial;

uniform vec3 grid_color : source_color = vec3(0.3, 0.3, 0.3);
uniform float grid_spacing = 1.0;
uniform float line_thickness = 0.02;

varying vec3 world_pos;

void vertex() {
    // Pass the world position to the fragment shader
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    // Calculate the distance from the nearest grid line
    vec2 grid = abs(fract(world_pos.xz / grid_spacing - 0.5) - 0.5) / (line_thickness / grid_spacing);
    float line = 1.0 - clamp(min(grid.x, grid.y), 0.0, 1.0);
    
    ALBEDO = grid_color;
    ALPHA = line;
}
