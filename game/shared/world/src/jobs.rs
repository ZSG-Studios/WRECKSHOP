use std::num::NonZero;

use bevy_tasks::{ComputeTaskPool, TaskPool, TaskPoolBuilder};

/// Sizes the pool Bevy's schedules use and returns its actual size.
///
/// The first call in a process decides. Call this before the first world update,
/// or Bevy sizes the pool from the processor count.
pub fn start_compute_workers(threads: NonZero<usize>) -> usize {
    ComputeTaskPool::get_or_init(|| {
        TaskPoolBuilder::new()
            .num_threads(threads.get())
            .thread_name("Compute".into())
            .build()
    })
    .thread_num()
}

/// Runs jobs on the pool's own threads and returns results in request order,
/// whatever order they finish in.
pub fn run_jobs<T, F>(pool: &TaskPool, jobs: impl IntoIterator<Item = F>) -> Vec<T>
where
    T: Send + 'static,
    F: Future<Output = T> + Send,
{
    pool.scope_with_executor(false, None, |scope| {
        for job in jobs {
            scope.spawn(job);
        }
    })
}
