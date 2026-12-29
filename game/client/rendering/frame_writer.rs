//! Bounded native-window evidence writing. The worker never takes the app's ledger lock.

use std::{
    collections::BTreeMap,
    fs::File,
    io::{BufWriter, ErrorKind, Write},
    path::{Path, PathBuf},
    sync::{
        Arc, Mutex, MutexGuard,
        atomic::{AtomicBool, Ordering},
        mpsc::{self, Receiver, SyncSender},
    },
    thread,
    time::{Duration, Instant},
};

use bevy::{image::ImageFormat, prelude::*};

use super::super::play::Screen;

const MAX_RAW_IMAGES: usize = 8;
const MAX_RAW_BYTES: usize = 64 * 1024 * 1024;
const MAX_IMAGE_BYTES: usize = 32 * 1024 * 1024;
const DRAIN_LIMIT: Duration = Duration::from_secs(3);

#[derive(Clone, Copy)]
pub(super) struct Request {
    pub frame: u32,
    pub kind: &'static str,
    pub mode: Screen,
    pub tick: Option<u64>,
    pub cue: Option<u64>,
    pub extent: [u32; 2],
    pub ordinary: Option<usize>,
    pub attempt: u8,
    pub max_attempts: u8,
}

struct Outstanding {
    request: Request,
    path: PathBuf,
    raw_bytes: usize,
}

struct Job {
    frame: u32,
    image: Image,
    path: PathBuf,
}

struct Completion {
    frame: u32,
    result: Result<(), String>,
    elapsed: Duration,
    file_created: bool,
}

#[derive(Clone, Resource)]
pub(in crate::client) struct FrameCaptureDrain(Arc<Mutex<Writer>>);

impl FrameCaptureDrain {
    pub(super) fn start(directory: PathBuf) -> std::io::Result<Self> {
        let (tx, jobs) = mpsc::sync_channel::<Job>(MAX_RAW_IMAGES);
        let (finished, rx) = mpsc::channel();
        let cancelled = Arc::new(AtomicBool::new(false));
        let worker_cancelled = cancelled.clone();
        thread::Builder::new()
            .name("wreckshop-frame-writer".into())
            .spawn(move || {
                for job in jobs {
                    if worker_cancelled.load(Ordering::Acquire) {
                        break;
                    }
                    let start = Instant::now();
                    let mut file_created = false;
                    let result =
                        write_image(job.image, &job.path, &mut file_created, &worker_cancelled)
                            .map_err(|error| error.to_string());
                    if finished
                        .send(Completion {
                            frame: job.frame,
                            result,
                            elapsed: start.elapsed(),
                            file_created,
                        })
                        .is_err()
                    {
                        break;
                    }
                }
            })?;
        Ok(Self(Arc::new(Mutex::new(Writer {
            directory,
            tx: Some(tx),
            rx,
            cancelled,
            pending: BTreeMap::new(),
            deferred: Vec::new(),
            release_controls: false,
            finished: [false; 3],
            ordinary_failed: [false; 3],
            control_failed: false,
        }))))
    }

    pub(super) fn ledger(&self) -> MutexGuard<'_, Writer> {
        self.0.lock().expect("frame capture ledger")
    }

    /// Call only after the app runner has returned. The deadline covers the entire drain.
    pub(in crate::client) fn finish(self) -> Result<(), String> {
        self.ledger().finish()
    }
}

pub(super) struct Writer {
    directory: PathBuf,
    tx: Option<SyncSender<Job>>,
    rx: Receiver<Completion>,
    cancelled: Arc<AtomicBool>,
    pending: BTreeMap<u32, Outstanding>,
    deferred: Vec<Job>,
    release_controls: bool,
    pub(super) finished: [bool; 3],
    ordinary_failed: [bool; 3],
    control_failed: bool,
}

#[derive(Clone, Copy)]
pub(super) struct OrdinaryReadback {
    pub(super) frame: u32,
    pub(super) raw_received: bool,
}

impl Writer {
    pub(super) fn ordinary_succeeded(&self, index: usize) -> bool {
        self.finished[index] && !self.ordinary_failed[index]
    }

    pub(super) fn ordinary_readback(&self, index: usize) -> Option<OrdinaryReadback> {
        self.pending
            .values()
            .find(|record| record.request.ordinary == Some(index))
            .map(|record| OrdinaryReadback {
                frame: record.request.frame,
                raw_received: record.raw_bytes != 0,
            })
    }

    pub(super) fn register(&mut self, request: Request) {
        let path = self.directory.join(format!("{}.png", request.kind));
        self.pending.insert(
            request.frame,
            Outstanding {
                request,
                path,
                raw_bytes: 0,
            },
        );
    }

    pub(super) fn fail(&mut self, frame: u32, reason: &str) {
        self.complete(frame, Err(reason.to_owned()), false, None);
    }

    pub(super) fn receive(&mut self, frame: u32, image: Image) {
        let Some(record) = self.pending.get(&frame) else {
            return;
        };
        if record.raw_bytes != 0 {
            return;
        }
        if [image.width(), image.height()] != record.request.extent {
            self.fail(
                frame,
                "readback extent changed from the requested primary window",
            );
            return;
        }
        let bytes = image.data.as_ref().map_or(0, Vec::len);
        let count = self
            .pending
            .values()
            .filter(|record| record.raw_bytes != 0)
            .count();
        let used: usize = self.pending.values().map(|record| record.raw_bytes).sum();
        if bytes == 0
            || bytes > MAX_IMAGE_BYTES
            || count >= MAX_RAW_IMAGES
            || bytes > MAX_RAW_BYTES - used
        {
            self.fail(frame, &format!(
                "raw readback budget failed (image_bytes={bytes} retained_images={count} retained_bytes={used})"
            ));
            return;
        }
        let deferred = record.request.ordinary.is_none() && !self.release_controls;
        let job = Job {
            frame,
            image,
            path: record.path.clone(),
        };
        self.pending
            .get_mut(&frame)
            .expect("registered readback")
            .raw_bytes = bytes;
        println!(
            "client_frame_readback_buffered bevy_frame={frame} image_bytes={bytes} retained_images={} retained_bytes={} deferred={deferred}",
            count + 1,
            used + bytes,
        );
        if deferred {
            self.deferred.push(job);
        } else {
            self.submit(job);
        }
    }

    fn submit(&mut self, job: Job) {
        let frame = job.frame;
        if !self.tx.as_ref().is_some_and(|tx| tx.try_send(job).is_ok()) {
            self.fail(frame, "PNG worker queue unavailable");
        }
    }

    pub(super) fn release_controls(&mut self) {
        self.release_controls = true;
        for job in std::mem::take(&mut self.deferred) {
            self.submit(job);
        }
    }

    pub(super) fn poll(&mut self) {
        while let Ok(completion) = self.rx.try_recv() {
            self.report(completion);
        }
    }

    fn report(&mut self, completion: Completion) {
        self.complete(
            completion.frame,
            completion.result,
            completion.file_created,
            Some(completion.elapsed),
        );
    }

    fn complete(
        &mut self,
        frame: u32,
        result: Result<(), String>,
        file_created: bool,
        elapsed: Option<Duration>,
    ) {
        let Some(Outstanding { request, path, .. }) = self.pending.remove(&frame) else {
            return;
        };
        let Request {
            kind,
            attempt,
            max_attempts,
            mode,
            tick,
            cue,
            extent: [width, height],
            ordinary,
            ..
        } = request;
        if let Some(elapsed) = elapsed {
            println!(
                "client_frame_readback_write kind={kind} bevy_frame={frame} attempt={attempt} worker_ns={}",
                elapsed.as_nanos()
            );
        }
        match result {
            Ok(()) => {
                let attempt_field = if let Some(index) = ordinary {
                    self.finished[index] = true;
                    self.ordinary_failed[index] = false;
                    String::new()
                } else {
                    format!(" attempt={attempt}")
                };
                println!(
                    "client_frame_readback kind={kind} screen={mode:?} bevy_frame={frame} confirmed_tick={tick:?} cue_id={cue:?} width={width} height={height} path={path:?}{attempt_field}"
                );
            }
            Err(error) => {
                if let Some(index) = ordinary {
                    self.finished[index] = file_created;
                    self.ordinary_failed[index] = true;
                } else {
                    self.control_failed = true;
                }
                error!(
                    "client_frame_readback_error kind={kind} attempt={attempt}/{max_attempts} bevy_frame={frame} path={path:?} error={error}"
                );
            }
        }
    }

    fn finish(&mut self) -> Result<(), String> {
        let deadline = Instant::now() + DRAIN_LIMIT;
        self.poll();
        let awaiting: Vec<u32> = self
            .pending
            .iter()
            .filter_map(|(&frame, record)| (record.raw_bytes == 0).then_some(frame))
            .collect();
        for frame in awaiting {
            self.fail(frame, "app exited before native readback completed");
        }
        self.release_controls();
        self.tx.take();
        while !self.pending.is_empty() {
            let Ok(completion) = self
                .rx
                .recv_timeout(deadline.saturating_duration_since(Instant::now()))
            else {
                break;
            };
            self.report(completion);
        }
        if !self.pending.is_empty() {
            self.cancelled.store(true, Ordering::Release);
        }
        while let Some((&frame, _)) = self.pending.first_key_value() {
            self.fail(frame, "PNG writer did not complete within shutdown drain");
        }
        if self.control_failed || self.ordinary_failed.contains(&true) {
            Err("one or more frame readbacks failed; see client_frame_readback_error".into())
        } else {
            Ok(())
        }
    }
}

fn write_image(
    image: Image,
    path: &Path,
    file_created: &mut bool,
    cancelled: &AtomicBool,
) -> Result<(), Box<dyn std::error::Error>> {
    let (width, height) = (image.width(), image.height());
    let png = ImageFormat::Png
        .as_image_crate_format()
        .ok_or("PNG unavailable")?;
    let pixels = image.try_into_dynamic()?;
    // Validate RGB, not alpha. A black image with opaque alpha is not evidence.
    let rgb = pixels.to_rgb8();
    let mut bright = 0;
    let mut dark = 0;
    let mut scene = 0;
    for (x, y, pixel) in rgb.enumerate_pixels() {
        let level = pixel.0.into_iter().max().unwrap_or(0);
        if x < width / 2 && y < height / 2 {
            bright += u32::from(level >= 120);
            dark += u32::from(level <= 65);
        }
        if x >= width / 3 && x < width / 3 * 2 && y >= height / 3 && y < height / 3 * 2 {
            let [r, g, b] = pixel.0;
            scene += u32::from(b >= 45 && b > g && g > r);
        }
    }
    if bright < 16 || dark < 16 || scene < 16 {
        return Err(format!(
            "unusable RGB readback: expected HUD contrast and blue floor distinct from clear color (bright={bright}, dark={dark}, floor={scene})"
        ).into());
    }
    if cancelled.load(Ordering::Acquire) {
        return Err("PNG write cancelled after shutdown deadline".into());
    }
    let file = File::create_new(path).inspect_err(|error| {
        *file_created = error.kind() == ErrorKind::AlreadyExists;
    })?;
    *file_created = true;
    let mut file = BufWriter::new(file);
    pixels.write_to(&mut file, png)?;
    file.flush()?;
    Ok(())
}
