#[test]
fn w17_shutdown_joins_threads_and_drops_the_world_once() {
    for threads in [1, 4] {
        let started = Arc::new(AtomicUsize::new(0));
        let stopped = Arc::new(AtomicUsize::new(0));
        let (start, stop) = (Arc::clone(&started), Arc::clone(&stopped));
        let pool = TaskPoolBuilder::new()
            .num_threads(threads)
            .on_thread_spawn(move || {
                start.fetch_add(1, Ordering::Relaxed);
            })
            .on_thread_destroy(move || {
                stop.fetch_add(1, Ordering::Relaxed);
            })
            .build();
        let results = crate::run_jobs(&pool, (0..8).map(|job| async move { job * 2 }));
        assert_eq!(results, [0, 2, 4, 6, 8, 10, 12, 14]);
        assert_eq!(stopped.load(Ordering::Relaxed), 0);
        drop(pool);
        assert_eq!(started.load(Ordering::Relaxed), threads);
        assert_eq!(stopped.load(Ordering::Relaxed), threads);
    }

    crate::start_compute_workers(NonZero::new(4).unwrap());
    let dropped = Arc::new(AtomicUsize::new(0));
    let mut world = ObjectWorld::new(WorldId(NonZero::<u64>::MIN), Realm::Server).unwrap();
    world
        .app
        .world_mut()
        .insert_resource(DropMarker(Arc::clone(&dropped)));
    world.update();
    assert_eq!(dropped.load(Ordering::Relaxed), 0);
    drop(world);
    assert_eq!(dropped.load(Ordering::Relaxed), 1);
}
