// std::thread::ThreadPool (new in 0.8.4, not deprecated): init, add_task, destroy (drains) / destroy_now (drops).
// Atomic{T} for counters shared between threads.
// expect: ran 8
import std::io, std::thread, std::atomic;

Atomic{int} ran;

fn void job(void* arg) => ran.add(1);

fn void main()
{
	ThreadPool pool;
	pool.init(mem, 4)!!;
	for (int i = 0; i < 8; i++) pool.add_task(&job, null)!!;
	pool.destroy();
	io::printfn("ran %d", ran.load());
}
