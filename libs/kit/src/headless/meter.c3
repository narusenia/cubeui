// An audio level meter with a peak hold, and a waveform reduced to a column for each pixel.
module qbui::kit::headless;
import qbui, std::math, std::time;

<* A part of a level meter's range, colored by the kit's look. *>
enum MeterZone {
	GREEN,
	YELLOW,
	RED,
}

<*
 A level meter's state, in decibels below full scale: the level now, and the highest level of the last `hold`, which
 then falls to the level. Zones start at `yellow` and `red` decibels; the meter shows `floor` to 0.
*>
struct LevelMeter {
	float level; // dBFS
	float peak; // dBFS
	Duration peak_at; // when the peak was reached
	Duration hold;
	float floor; // the lowest level shown
	float yellow, red; // where the zones start
}

<* A meter from `floor` to 0 dBFS, with zones from `yellow` and `red`, holding its peak for `hold`. *>
fn LevelMeter level_meter(float floor = -60, float yellow = -12, float red = -3, Duration hold = 1500 * time::MS) {
	return { .level = floor, .peak = floor, .floor = floor, .yellow = yellow, .red = red, .hold = hold };
}

<* Show `level` dBFS at `now`: the peak rises to it at once, and drops to it once the peak is older than `hold`. *>
fn void LevelMeter.feed(&self, float level, Duration now) {
	self.level = math::clamp(level, self.floor, 0f);
	if (self.level >= self.peak || now - self.peak_at > self.hold) {
		self.peak = self.level;
		self.peak_at = now;
	}
}

<* The zone of `level` dBFS. *>
fn MeterZone LevelMeter.zone(&self, float level) {
	if (level >= self.red) return RED;
	if (level >= self.yellow) return YELLOW;
	return GREEN;
}

<* Where `level` dBFS lies on the meter, from 0 at `floor` to 1 at 0 dBFS. *>
fn float LevelMeter.fraction(&self, float level) {
	return self.floor < 0 ? math::clamp((level - self.floor) / -self.floor, 0f, 1f) : 0;
}

<*
 Reduce `samples` to `out.len` columns of the lowest and highest sample in each: column `i` covers the samples from
 `first + i * per_column` up to the next column's. A column that covers no sample takes the sample it falls on, and
 columns past the end are 0.
 @require per_column > 0
*>
fn void reduce_waveform(float[] samples, double first, double per_column, float[2][] out) {
	foreach (i, &column : out) {
		double from = first + i * per_column;
		sz a = (sz)math::max(math::floor(from), 0.0);
		sz b = (sz)math::max(math::floor(from + per_column), 0.0);
		if (b <= a) b = a + 1;
		if (from < 0 || a >= samples.len) {
			*column = { 0, 0 };
			continue;
		}
		b = math::min(b, samples.len);
		float low = samples[a];
		float high = samples[a];
		for (sz s = a + 1; s < b; s++) {
			low = math::min(low, samples[s]);
			high = math::max(high, samples[s]);
		}
		*column = { low, high };
	}
}
