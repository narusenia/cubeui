module shader;
import qbui, qbui::kit;

// A panel filled by the gradient shader, which sways between two colors as time goes on, above a frosted panel: an
// effect over its children, which blurs and tints how they look while their buttons still take clicks.
struct Waves {
	Shader gradient;
	Shader frost;
	int clicks;
}

fn void Waves.click(&self, Cx* cx) => self.clicks++;

fn void Waves.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 2, .p = t.space * 4 }) {
		cx.text("A gradient from a custom shader, and an effect over a panel");
		cx.shader(
			self.gradient,
			{ .grow = 1, .rounded = t.radius.md * 2 },
			a: { 0.23, 0.51, 0.96, 1 },
			b: { 0.93, 0.29, 0.60, 1 },
			animated: true
		);
		cx.@shader(
			self.frost,
			{ .p = t.space * 3, .gap = t.space * 2, .flex = COLUMN, .rounded = t.radius.lg, .bg = t.surface },
			a: { 1, 1, 1, 0.2 }
		) {
			cx.textf("Frosted; clicked %d times", self.clicks);
			cx.@div({ .gap = t.space * 2 }) {
				kit::button(cx, "Click", cx.on_click(&Waves.click), PRIMARY);
				kit::button(cx, "Reset", cx.on_click(&Waves.reset));
			};
		};
	};
}

fn void Waves.reset(&self, Cx* cx) => self.clicks = 0;
