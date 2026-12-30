// Extend the single sun beyond its cascade using the measured height of each
// lot. Nearer samples resolve the shop edge. Distant taps use a wider penumbra.
// The terrain path only runs outside the last 17% of the near shadow range.
vec2 hb_blocks_uv(vec2 p) {
	return (p-vec2(-64.,1280.))/vec2(1920.,640.);
}
float hb_tree_field(vec2 street) {
	float value=textureLod(zones,street,0.).a;
	return smoothstep(.038,.459,.502-value);
}
float hb_horizon(vec2 street, vec2 direction, float y, float raise, float depth, float mip) {
	vec2 q=street+direction*depth;
	float roof=textureLod(bounce_map,q,mip).a*210.;
	float gap=roof-(y+raise*depth);
	float penumbra=1.43+.122*depth;
	float inside=step(.0,min(min(q.x,q.y),min(1.-q.x,1.-q.y)));
	return inside*smoothstep(-penumbra*.76,penumbra,gap);
}
float hb_street_shadow(vec2 street, float height, vec3 solar, float foliage) {
	float side=max(.245,length(solar.xz));
	vec2 towards=solar.xz/side/vec2(1920.,640.);
	float slope=max(.24,solar.y)/side;
	float foot=height+1.12;
	float block=hb_horizon(street,towards,foot,slope,3.,.0);
	block=max(block,hb_horizon(street,towards,foot,slope,8.,.0));
	block=max(block,hb_horizon(street,towards,foot,slope,15.,.19));
	block=max(block,hb_horizon(street,towards,foot,slope,24.,.58));
	block=max(block,hb_horizon(street,towards,foot,slope,36.,.91));
	if(slope<1.12) {
		block=max(block,hb_horizon(street,towards,foot,slope,52.,1.26));
		block=max(block,hb_horizon(street,towards,foot,slope,74.,1.62));
	}
	float crown=0.;
	if(foliage>.01) {
		float offset=min(12.8,4.41/slope);
		crown=hb_tree_field(street+towards*offset);
		crown=.74*crown+.26*hb_tree_field(street+towards*(offset*.56));
	}
	return max(block*.937,crown*.837*foliage);
}
