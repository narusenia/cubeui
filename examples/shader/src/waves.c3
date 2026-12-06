module shader;
import qbui;

// A panel filled by the gradient shader, which sways between two colors as time goes on.
struct Waves {
	Shader gradient;
}

fn void Waves.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 2, .p = t.space * 4 }) {
		cx.text("A gradient from a custom shader");
		cx.shader(
			self.gradient,
			{ .grow = 1, .rounded = t.radius.md * 2 },
			a: { 0.23, 0.51, 0.96, 1 },
			b: { 0.93, 0.29, 0.60, 1 },
			animated: true
		);
	};
}
