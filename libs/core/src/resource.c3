// Resources: a value loaded on a worker thread from an input a method of the entity computes, read like a signal.
module qbui::resources <Type, Input, Value>;
import qbui, qbui::entity, qbui::signals, synx;

alias InputFn = fn Input(Type*, Cx*);
alias LoadFn = fn Value?(Input);

<* One load: the work, its input, and which load of the resource it is. *>
struct Load {
	LoadFn work;
	Input input;
	uint id;
}

<* The result of a load, sent back to the resource. *>
struct Loaded {
	uint id;
	Value value;
	fault err;
}

<* Run a load on a worker thread. *>
fn Loaded run(Load job) {
	Value? value = job.work(job.input);
	if (catch err = value) return { .id = job.id, .err = err };
	return { .id = job.id, .value = value };
}

<* A load run as a coroutine: the work, its input, and where its result goes. *>
struct CoroutineLoad {
	App* app;
	Handle{ResourceCell} cell;
	LoadFn work;
	Input input;
	uint id;
}

<* Run a load as a coroutine on the main thread and send its result to the resource; a cancelled one sends nothing. *>
fn void? load_on_coroutine(CoroutineLoad job) {
	Value? value = job.work(job.input);
	if (catch err = value) {
		if (err != synx::CANCELLED) job.cell.send(job.app, (Loaded) { .id = job.id, .err = err });
		return;
	}
	job.cell.send(job.app, (Loaded) { .id = job.id, .value = value });
}

<* The entity that keeps a resource: how to get its input and load it, and the last result. *>
struct ResourceCell {
	InputFn input_of;
	LoadFn work;
	bool on_coroutine; // load as a coroutine of the App instead of on a worker thread
	synx::Task{void} task; // the coroutine of the load running, when it loads as one
	uint owner;
	uint owner_generation;
	Input input;
	bool started;
	uint load_id; // the load whose result is kept; results of older loads are dropped
	bool ready;
	Value value;
	fault err;
}

fn void ResourceCell.update(&self, Cx* cx, Loaded loaded) {
	if (loaded.id != self.load_id) {
		cx.skip_render(); // a load the input has moved on from
		return;
	}
	self.ready = true;
	self.value = loaded.value;
	self.err = loaded.err;
}

<* Compute the input again, recording what it reads, and start a load when it changed; true when one started. *>
fn bool compute(void* cell, Cx* cx) {
	ResourceCell* r = cell;
	entity::Slot* owner = &cx.app.entities.slots[r.owner];
	if (!owner.live || owner.generation != r.owner_generation) return false;
	Input input = r.input_of(owner.value.ptr, cx);
	if (r.started && signals::same{Input}(r.input, input)) return false;
	r.input = input;
	r.started = true;
	r.load_id++;
	r.ready = false;
	Handle{ResourceCell} me = { cx.computed, cx.app.entities.slots[cx.computed].generation };
	if (r.on_coroutine) {
		if (r.task.scheduler) r.task.cancel(); // the older load is dropped anyway; stop its work
		CoroutineLoad job = { cx.app, me, r.work, input, r.load_id };
		if (try task = cx.app.coroutines.go(&load_on_coroutine, job)) {
			r.task = task;
			qbui::adopt_coroutine(cx.app, cx.computed, task);
		} else {
			r.ready = true;
			r.err = @catch(cx.app.coroutines.go(&load_on_coroutine, job));
		}
		return true;
	}
	if (catch err = me.spawn(cx.app, &run, (Load) { r.work, input, r.load_id })) {
		r.ready = true;
		r.err = err;
	}
	return true;
}

<* The resource of `input_of` and `work` for the entity of `cx`: its value, LOADING, or the fault of its load. *>
macro Value? get(Cx* cx, InputFn input_of, LoadFn work, bool on_coroutine) {
	App* app = cx.app;
	uint index;
	if (try found = qbui::find_computed(app, cx.entity, input_of, work)) {
		index = found;
		qbui::refresh_computed(app, index);
	} else {
		uint generation = app.entities.slots[cx.entity].generation;
		ResourceCell cell = {
			.input_of = input_of,
			.work = work,
			.on_coroutine = on_coroutine,
			.owner = cx.entity,
			.owner_generation = generation
		};
		Handle{ResourceCell} h = qbui::create{ResourceCell}(app, cell);
		index = h.index;
		app.entities.own(index, cx.entity);
		app.entities.slots[index].compute = &compute;
		app.entities.slots[index].dirty = false;
		app.computed.push(
			{
				(ulong)cx.entity << 32 | generation,
				(void*)input_of,
				(void*)work,
				index,
				app.entities.slots[index].generation
			}
		);
		qbui::run_compute(app, index);
	}
	if (cx.rendering) entity::note_read(&app.entities, cx.reader(), index, app.entities.slots[index].generation);
	ResourceCell* r = app.entities.slots[index].value.ptr;
	if (!r.ready) return qbui::LOADING~;
	if (r.err) return r.err~;
	return r.value;
}

module qbui;
import qbui::resources;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* A resource is still loading. *>
excuse LOADING;
// c3fmt on

<* Where a resource loads. *>
enum LoadOn : char {
	WORKER, // on a worker thread
	COROUTINE, // as a coroutine of the App on the main thread, which can wait with synx and `qbui::work`
}

<*
 A value loaded on a worker thread, or `on: COROUTINE` as a coroutine of the App: `work(input)`, where `input` is
 what `input_of`, a method of the entity of the Cx, returns. It loads the first time and again when what `input_of`
 read changed, such as a signal, giving the input another value; a result that comes back after a newer load started
 is dropped, and a newer load cancels an older coroutine. Returns the value, LOADING while it loads, or the fault
 `work` returned; read in a render, the view renders again when that changes.
 `if (try text = cx.resource(&Doc.path, &read_text)) ...`
*>
macro Cx.resource(&self, input_of, work, LoadOn on = WORKER) {
	var $Type = $Typefrom($Typeof(input_of)::params[0].type.inner);
	var $Input = $Typefrom($Typeof(input_of)::returns);
	var $Value = $Typefrom($Typeof(work)::returns.inner);
	assert(self.app.entities.slots[self.entity].value.type
		== $Type::typeid, "a resource of %s in the Cx of another type", $Type::name);
	return resources::get{$Type, $Input, $Value}(self, input_of, work, on == COROUTINE);
}
