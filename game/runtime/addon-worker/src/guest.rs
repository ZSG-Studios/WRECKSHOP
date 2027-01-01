//! The worker's one guest runtime: admission, per-call budgets, faults and the
//! 48-byte exchange. A guest that breaks the contract loses its store.

mod admission;
mod clock;
mod wasi;

pub(crate) use admission::AdmissionError;

use crate::bindings::{Record, WIRE_BYTES};
use clock::Clock;
use std::{fmt, sync::Arc};
use wasmtime::{
    Config, Engine, Instance, Linker, Memory, Module, OptLevel, Store, StoreLimits,
    StoreLimitsBuilder, Trap, TypedFunc, WasmParams, WasmResults,
};

const MIB: usize = 1024 * 1024;
const PAGE: usize = 64 * 1024;
const RECORD_BYTES: usize = WIRE_BYTES as usize;
/// The record, then 16 bytes that a direct guest must leave alone on refusal.
const BUFFER_BYTES: usize = 64;
const SENTINEL: u8 = 0xA5;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Profile {
    Direct,
    Luau,
    Dotnet,
}

impl Profile {
    fn memory_limit(self) -> usize {
        match self {
            Self::Direct => PAGE,
            Self::Luau => 4 * MIB,
            Self::Dotnet => 64 * MIB,
        }
    }

    pub(crate) fn payload_limit(self) -> u64 {
        match self {
            Self::Direct => 0,
            Self::Luau => 16 * 1024,
            Self::Dotnet => 4 * MIB as u64,
        }
    }
}

/// Work and elapsed-time allowance for one call into a guest. An epoch is one
/// clock tick.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Budget {
    pub(crate) fuel: u64,
    pub(crate) epochs: u64,
}

const fn budget(fuel: u64, epochs: u64) -> Budget {
    Budget { fuel, epochs }
}

/// Check limits, not gameplay limits. LIVE-01 sets those. The time limits are
/// generous, so that a busy machine does not fail a healthy call.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Budgets {
    pub(crate) setup: Budget,
    pub(crate) managed_setup: Budget,
    pub(crate) first_exchange: Budget,
    pub(crate) warm_exchange: Budget,
    pub(crate) managed_counter: Budget,
    pub(crate) managed_features: Budget,
}

const BUDGETS: Budgets = Budgets {
    setup: budget(20_000_000, 100),
    managed_setup: budget(300_000_000, 1_000),
    first_exchange: budget(100_000_000, 100),
    warm_exchange: budget(100_000, 100),
    managed_counter: budget(1_000_000, 100),
    managed_features: budget(1_200_000_000, 1_000),
};

/// Data owned by one guest's store.
pub(super) struct State {
    limits: StoreLimits,
    clock: u64,
    /// A guest keeps the clock running, so its deadlines outlive the runtime.
    _ticker: Arc<Clock>,
    /// Counts the stores that are still alive.
    _live: Arc<()>,
}

/// Why a call ended a guest.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Fault {
    Trap(Trap),
    /// The exchange returned neither 0 nor 48.
    BadLength(u32),
    /// The guest declined a request but changed it or the bytes behind it.
    AlteredRequest,
    /// A host function or resource limit refused.
    Host(String),
}

impl From<wasmtime::Error> for Fault {
    fn from(error: wasmtime::Error) -> Self {
        match error.downcast_ref::<Trap>() {
            Some(trap) => Self::Trap(*trap),
            None => Self::Host(format!("{error:#}")),
        }
    }
}

impl fmt::Display for Fault {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Trap(trap) => write!(f, "{trap}"),
            Self::BadLength(length) => write!(f, "expected 0 or {WIRE_BYTES} bytes, got {length}"),
            Self::AlteredRequest => f.write_str("declined request was altered"),
            Self::Host(message) => f.write_str(message),
        }
    }
}

impl std::error::Error for Fault {}

/// Why a module did not become a guest.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum OpenError {
    Admission(AdmissionError),
    PayloadTooLarge,
    WrongPayload,
    Call { name: &'static str, fault: Fault },
    NoPayloadSpace,
    PayloadRejected,
    InvalidBuffer,
}

impl fmt::Display for OpenError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Admission(error) => write!(f, "{error}"),
            Self::PayloadTooLarge => f.write_str("payload too large"),
            Self::WrongPayload => f.write_str("wrong payload for profile"),
            Self::Call { name, fault } => write!(f, "{name} failed: {fault}"),
            Self::NoPayloadSpace => f.write_str("missing payload space"),
            Self::PayloadRejected => f.write_str("guest rejected payload"),
            Self::InvalidBuffer => f.write_str("invalid exchange buffer"),
        }
    }
}

impl std::error::Error for OpenError {}

fn failed(name: &'static str) -> impl Fn(Fault) -> OpenError {
    move |fault| OpenError::Call { name, fault }
}

/// The answer of a guest that kept the contract.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Outcome {
    Reply(Record),
    Declined,
}

/// Read-only counters of the managed adapter.
#[derive(Clone, Copy, Debug)]
pub(crate) enum Query {
    Ticks,
    Proof,
    Features,
}

/// The engine settings every guest runs under.
pub(crate) fn config() -> Config {
    let mut config = Config::new();
    config
        .consume_fuel(true)
        .epoch_interruption(true)
        .wasm_threads(false)
        .wasm_memory64(false)
        .wasm_multi_memory(false)
        // A second heap would sit outside the memory limit. Exceptions stay on
        // for Luau, and their objects still use that heap.
        .wasm_gc(false)
        .cranelift_opt_level(OptLevel::None);
    config
}

fn arm(store: &mut Store<State>, budget: Budget) -> Result<(), Fault> {
    store.set_fuel(budget.fuel)?;
    store.set_epoch_deadline(budget.epochs);
    Ok(())
}

/// The only way this runtime calls a guest function.
fn call<P: WasmParams, R: WasmResults>(
    store: &mut Store<State>,
    function: &TypedFunc<P, R>,
    params: P,
    budget: Budget,
) -> Result<R, Fault> {
    arm(store, budget)?;
    Ok(function.call(store, params)?)
}

/// The fuel spent since the store was last armed with `budget`.
fn spent(store: &Store<State>, budget: Budget) -> u64 {
    let left = store.get_fuel().expect("every guest runs with fuel");
    budget.fuel.saturating_sub(left)
}

/// The setup call that used the most fuel.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct LoadFuel {
    pub(crate) name: &'static str,
    pub(crate) fuel: u64,
}

impl LoadFuel {
    fn observe(&mut self, name: &'static str, fuel: u64) {
        if fuel > self.fuel {
            *self = Self { name, fuel };
        }
    }
}

fn function<P: WasmParams, R: WasmResults>(
    store: &mut Store<State>,
    instance: Instance,
    name: &'static str,
) -> Result<TypedFunc<P, R>, OpenError> {
    instance
        .get_typed_func(store, name)
        .map_err(|error| failed(name)(error.into()))
}

pub(crate) struct Runtime {
    engine: Engine,
    pub(crate) budgets: Budgets,
    live: Arc<()>,
    clock: Arc<Clock>,
}

impl Runtime {
    pub(crate) fn new() -> wasmtime::Result<Self> {
        let engine = Engine::new(&config())?;
        let clock = Arc::new(Clock::start(&engine)?);
        Ok(Self {
            engine,
            budgets: BUDGETS,
            live: Arc::default(),
            clock,
        })
    }

    pub(crate) fn compile(&self, bytes: &[u8]) -> wasmtime::Result<Module> {
        Module::from_binary(&self.engine, bytes)
    }

    /// Checks declared imports, exports and memory before anything runs.
    fn admit(&self, module: &Module, profile: Profile) -> Result<Linker<State>, AdmissionError> {
        let mut linker = Linker::new(&self.engine);
        wasi::attach(&mut linker, profile)
            .map_err(|error| AdmissionError::Imports(format!("{error:#}")))?;
        admission::admit(&linker, module, profile)?;
        Ok(linker)
    }

    pub(crate) fn open(
        &self,
        module: &Module,
        profile: Profile,
        payload: &[u8],
    ) -> Result<Guest, OpenError> {
        if payload.len() as u64 > profile.payload_limit() {
            return Err(OpenError::PayloadTooLarge);
        }
        if payload.is_empty() != (profile == Profile::Direct) {
            return Err(OpenError::WrongPayload);
        }
        let linker = self.admit(module, profile).map_err(OpenError::Admission)?;
        let setup = if profile == Profile::Dotnet {
            self.budgets.managed_setup
        } else {
            self.budgets.setup
        };
        let limits = StoreLimitsBuilder::new()
            .memory_size(profile.memory_limit())
            .memories(1)
            .instances(1)
            .tables(2)
            .table_elements(65536)
            .build();
        let mut store = Store::new(
            &self.engine,
            State {
                limits,
                clock: 0,
                _ticker: self.clock.clone(),
                _live: self.live.clone(),
            },
        );
        store.limiter(|state| &mut state.limits);

        // Instantiation runs the start function, so it has a budget too.
        arm(&mut store, setup).map_err(failed("instantiate"))?;
        let instance = linker
            .instantiate(&mut store, module)
            .map_err(|error| failed("instantiate")(error.into()))?;
        let mut load_fuel = LoadFuel {
            name: "instantiate",
            fuel: spent(&store, setup),
        };
        let memory = instance
            .get_memory(&mut store, "memory")
            .ok_or(OpenError::InvalidBuffer)?;
        let buffer = function::<(), u32>(&mut store, instance, "wreck_buffer")?;
        let entry = function::<u32, u32>(&mut store, instance, "wreck_exchange")?;

        if profile != Profile::Direct {
            let initialize = function::<(), ()>(&mut store, instance, "_initialize")?;
            call(&mut store, &initialize, (), setup).map_err(failed("_initialize"))?;
            load_fuel.observe("_initialize", spent(&store, setup));
            let length = payload.len() as u32;
            let (address, loader) = if profile == Profile::Dotnet {
                let name = "wreck_managed_alloc";
                let alloc = function::<u32, u32>(&mut store, instance, name)?;
                let address = call(&mut store, &alloc, length, setup).map_err(failed(name))?;
                (address, "wreck_managed_load")
            } else {
                let address =
                    call(&mut store, &buffer, (), setup).map_err(failed("wreck_buffer"))?;
                (address, "wreck_load")
            };
            load_fuel.observe("payload space", spent(&store, setup));
            if address == 0 {
                return Err(OpenError::NoPayloadSpace);
            }
            memory
                .write(&mut store, address as usize, payload)
                .map_err(|_| OpenError::NoPayloadSpace)?;
            let load = function::<u32, u32>(&mut store, instance, loader)?;
            let accepted = call(&mut store, &load, length, setup).map_err(failed(loader))?;
            load_fuel.observe(loader, spent(&store, setup));
            if accepted != 1 {
                return Err(OpenError::PayloadRejected);
            }
        }

        let offset = call(&mut store, &buffer, (), setup).map_err(failed("wreck_buffer"))? as usize;
        load_fuel.observe("wreck_buffer", spent(&store, setup));
        let fits = offset
            .checked_add(BUFFER_BYTES)
            .is_some_and(|end| end <= memory.data_size(&store));
        if offset == 0 || !fits {
            return Err(OpenError::InvalidBuffer);
        }
        Ok(Guest {
            store,
            instance,
            memory,
            offset,
            entry,
            profile,
            budgets: self.budgets,
            warm: false,
            load_fuel,
        })
    }
}

#[cfg(test)]
impl Runtime {
    pub(crate) fn engine(&self) -> &Engine {
        &self.engine
    }

    pub(crate) fn live_guests(&self) -> usize {
        Arc::strong_count(&self.live) - 1
    }
}

/// One admitted guest with its own store.
pub(crate) struct Guest {
    store: Store<State>,
    instance: Instance,
    memory: Memory,
    offset: usize,
    entry: TypedFunc<u32, u32>,
    profile: Profile,
    budgets: Budgets,
    warm: bool,
    load_fuel: LoadFuel,
}

impl Guest {
    fn read(&self) -> Result<[u8; BUFFER_BYTES], Fault> {
        let mut bytes = [0; BUFFER_BYTES];
        self.memory
            .read(&self.store, self.offset, &mut bytes)
            .map_err(|error| Fault::Host(error.to_string()))?;
        Ok(bytes)
    }

    fn write(&mut self, at: usize, bytes: &[u8]) -> Result<(), Fault> {
        self.memory
            .write(&mut self.store, self.offset + at, bytes)
            .map_err(|error| Fault::Host(error.to_string()))
    }

    /// Applies the limits that the Host declared to every exchange.
    pub(crate) fn limit_exchanges(&mut self, limit: Budget) {
        self.budgets.first_exchange = limit;
        self.budgets.warm_exchange = limit;
    }

    /// Consumes the guest. It comes back only if it kept the contract.
    pub(crate) fn exchange(
        mut self,
        request: &Record,
        length: u32,
    ) -> Result<(Self, Outcome), Fault> {
        let direct = self.profile == Profile::Direct;
        self.write(0, request.map(u32::to_le_bytes).as_flattened())?;
        // The managed adapter keeps its own flag behind the record.
        if direct {
            self.write(RECORD_BYTES, &[SENTINEL; BUFFER_BYTES - RECORD_BYTES])?;
        }
        let before = self.read()?;

        // The first exchange includes lazy runtime initialization.
        let budget = if std::mem::replace(&mut self.warm, true) {
            self.budgets.warm_exchange
        } else {
            self.budgets.first_exchange
        };
        let written = call(&mut self.store, &self.entry, length, budget)?;
        let after = self.read()?;

        match written {
            0 => {
                let kept = if direct { BUFFER_BYTES } else { RECORD_BYTES };
                if after[..kept] != before[..kept] {
                    return Err(Fault::AlteredRequest);
                }
                Ok((self, Outcome::Declined))
            }
            WIRE_BYTES => {
                let mut reply = [[0; 4]; 12];
                reply
                    .as_flattened_mut()
                    .copy_from_slice(&after[..RECORD_BYTES]);
                Ok((self, Outcome::Reply(reply.map(u32::from_le_bytes))))
            }
            other => Err(Fault::BadLength(other)),
        }
    }

    pub(crate) fn load_fuel(&self) -> LoadFuel {
        self.load_fuel
    }

    /// The fuel that the latest exchange used. `first` says whether that was
    /// this guest's first exchange, because the two have different budgets.
    pub(crate) fn exchange_fuel(&self, first: bool) -> u64 {
        let budget = if first {
            self.budgets.first_exchange
        } else {
            self.budgets.warm_exchange
        };
        spent(&self.store, budget)
    }

    /// Consumes the guest like `exchange`.
    pub(crate) fn query(mut self, query: Query) -> Result<(Self, u32), Fault> {
        let (name, budget) = match query {
            Query::Ticks => ("wreck_managed_ticks", self.budgets.managed_counter),
            Query::Proof => ("wreck_managed_proof", self.budgets.managed_counter),
            Query::Features => ("wreck_managed_features", self.budgets.managed_features),
        };
        let function = self
            .instance
            .get_typed_func::<(), u32>(&mut self.store, name)?;
        let value = call(&mut self.store, &function, (), budget)?;
        Ok((self, value))
    }
}
