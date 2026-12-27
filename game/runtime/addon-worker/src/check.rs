//! Explicit development check for the WRECKSHOP movement examples.
//! Production stdin validation never instantiates a module.
mod wasi;

use crate::bindings::{Record, WIRE_BYTES};
use std::{ffi::OsString, fs::File};
use wasmtime::{
    Config, Engine, Instance, Linker, Memory, Module, OptLevel, Result, Store, StoreLimits,
    StoreLimitsBuilder, TypedFunc, bail, ensure, format_err,
};

const MIB: usize = 1024 * 1024;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Profile {
    Direct,
    QuickJs,
    Luau,
    Dotnet,
}

impl Profile {
    fn limits(self) -> (usize, u64) {
        match self {
            Self::Direct => (4 * MIB, 0),
            Self::QuickJs | Self::Luau => (4 * MIB, 16 * 1024),
            Self::Dotnet => (64 * MIB, 4 * MIB as u64),
        }
    }
}

struct Guest {
    limits: StoreLimits,
    clock: u64,
}

struct Fixture {
    store: Store<Guest>,
    memory: Memory,
    offset: usize,
    exchange: TypedFunc<u32, u32>,
    first_exchange: bool,
    managed: Option<Instance>,
}

fn engine() -> Result<Engine> {
    let mut config = Config::new();
    config
        .consume_fuel(true)
        .wasm_threads(false)
        .wasm_memory64(false)
        .wasm_multi_memory(false)
        .cranelift_opt_level(OptLevel::None);
    Engine::new(&config)
}

fn instantiate(module: &Module, profile: Profile) -> Result<(Store<Guest>, Instance)> {
    let limits = StoreLimitsBuilder::new()
        .memory_size(profile.limits().0)
        .memories(1)
        .instances(1)
        .tables(2)
        .table_elements(65536)
        .build();
    let mut store = Store::new(module.engine(), Guest { limits, clock: 0 });
    store.limiter(|state| &mut state.limits);
    store.set_fuel(if profile == Profile::Dotnet {
        300_000_000
    } else {
        20_000_000
    })?;
    let mut linker = Linker::new(module.engine());
    wasi::attach(&mut linker, profile)?;
    let instance = linker.instantiate(&mut store, module)?;
    Ok((store, instance))
}

impl Fixture {
    fn open(module: &Module, profile: Profile, payload: &[u8]) -> Result<Self> {
        ensure!(
            payload.len() as u64 <= profile.limits().1,
            "payload too large"
        );
        ensure!(
            payload.is_empty() == (profile == Profile::Direct),
            "wrong payload for profile"
        );
        let (mut store, instance) = instantiate(module, profile)?;
        let memory = instance
            .get_memory(&mut store, "memory")
            .ok_or_else(|| format_err!("missing memory"))?;
        let buffer = instance.get_typed_func::<(), u32>(&mut store, "wreck_buffer")?;
        let exchange = instance.get_typed_func::<u32, u32>(&mut store, "wreck_exchange")?;
        if profile == Profile::Direct {
            let pages = memory.ty(&store);
            ensure!(
                (pages.minimum(), pages.maximum()) == (1, Some(1)),
                "direct guest memory must be exactly one page, found {} to {:?}",
                pages.minimum(),
                pages.maximum()
            );
        } else {
            instance
                .get_typed_func::<(), ()>(&mut store, "_initialize")?
                .call(&mut store, ())?;
            let len = payload.len() as u32;
            let (address, loader) = if profile == Profile::Dotnet {
                let alloc =
                    instance.get_typed_func::<u32, u32>(&mut store, "wreck_managed_alloc")?;
                (alloc.call(&mut store, len)?, "wreck_managed_load")
            } else {
                (buffer.call(&mut store, ())?, "wreck_load")
            };
            ensure!(address != 0, "missing payload space");
            memory.write(&mut store, address as usize, payload)?;
            let load = instance.get_typed_func::<u32, u32>(&mut store, loader)?;
            let loaded = load.call(&mut store, len).map_err(|e| {
                format_err!(
                    "{loader} failed with {} fuel left: {e:#}",
                    store.get_fuel().unwrap_or(0)
                )
            })?;
            ensure!(loaded == 1, "guest rejected payload");
        }
        let offset = buffer.call(&mut store, ())? as usize;
        ensure!(
            offset != 0 && offset + 64 <= memory.data_size(&store),
            "invalid exchange buffer"
        );
        Ok(Self {
            store,
            memory,
            offset,
            exchange,
            first_exchange: true,
            managed: (profile == Profile::Dotnet).then_some(instance),
        })
    }

    fn check(
        &mut self,
        name: &str,
        input: Record,
        length: u32,
        expected: Option<Record>,
    ) -> Result<()> {
        // The first tick includes lazy runtime initialization. Subsequent calls
        // use the much smaller steady-state budget from the EGP movement fixture.
        let fuel = if std::mem::take(&mut self.first_exchange) {
            100_000_000
        } else {
            100_000
        };
        self.store.set_fuel(fuel)?;
        let bytes = input.map(u32::to_le_bytes);
        self.memory
            .write(&mut self.store, self.offset, bytes.as_flattened())?;
        let written = self.exchange.call(&mut self.store, length).map_err(|e| {
            format_err!(
                "{name}: exchange failed with {} fuel left: {e:#}",
                self.store.get_fuel().unwrap_or(0)
            )
        })?;
        if let Some(reply) = expected {
            ensure!(
                written == WIRE_BYTES,
                "{name}: expected 48 bytes, got {written}"
            );
            let mut actual = [[0u8; 4]; 12];
            self.memory
                .read(&self.store, self.offset, actual.as_flattened_mut())?;
            let actual = actual.map(u32::from_le_bytes);
            ensure!(actual == reply, "{name}: unexpected reply {actual:?}");
        } else {
            ensure!(written == 0, "{name}: invalid request accepted");
        }
        Ok(())
    }

    fn run(&mut self) -> Result<()> {
        // ABI v2. The signed coordinates are encoded as little-endian two's-complement words.
        let x = (-320i32) as u32;
        let neg = (-1i32) as u32;
        let request = [48, 2, 17, 3, 41, 7, x, neg, 1, 15, 2, 0];
        let reply = [48, 2, 17, 3, 41, 7, neg, x, 16, 3, 1, 0];
        self.check("move and contact", request, 48, Some(reply))?;
        self.check("short exchange", request, 47, None)?;
        for (name, word, invalid) in [
            ("length", 0, 47),
            ("version", 1, 3),
            ("owner", 2, 0),
            ("generation", 3, 0),
            ("sequence", 4, 0),
            ("unknown grant", 5, 8),
            ("no move grant", 5, 6),
            ("no read grant", 5, 5),
            ("no contact grant", 5, 3),
            ("position", 6, 9001),
            ("movement", 7, 2),
            ("contact", 8, 2),
            ("overflow", 9, u32::MAX),
            ("hits", 10, 16),
            ("reserved", 11, 1),
        ] {
            let mut bad = request;
            bad[word] = invalid;
            self.check(name, bad, 48, None)?;
        }
        self.check(
            "no grants",
            [48, 2, 17, 3, 42, 0, 0, 0, 0, 16, 3, 0],
            48,
            Some([48, 2, 17, 3, 42, 0, 0, 0, 17, 3, 0, 0]),
        )?;
        self.check(
            "resume",
            [48, 2, 17, 3, 43, 3, 9000, 1, 0, 17, 3, 0],
            48,
            Some([48, 2, 17, 3, 43, 3, 1, 9000, 18, 3, 0, 0]),
        )?;
        if let Some(instance) = self.managed {
            // Check that rejected requests did not advance the managed counter.
            for (name, expected, fuel) in [
                ("wreck_managed_ticks", 3, 1_000_000),
                ("wreck_managed_proof", 1, 1_000_000),
                ("wreck_managed_features", 0xffff, 1_200_000_000),
            ] {
                self.store.set_fuel(fuel)?;
                let function = instance.get_typed_func::<(), u32>(&mut self.store, name)?;
                let actual = function.call(&mut self.store, ())?;
                ensure!(
                    actual == expected,
                    "{name}: expected {expected:#x}, got {actual:#x}"
                );
            }
        }
        Ok(())
    }
}

pub(crate) fn run(args: &[OsString]) -> Result<()> {
    let profile = match args.first().and_then(|s| s.to_str()) {
        Some("direct") => Profile::Direct,
        Some("quickjs") => Profile::QuickJs,
        Some("luau") => Profile::Luau,
        Some("dotnet") => Profile::Dotnet,
        _ => bail!("expected direct, quickjs, luau or dotnet"),
    };
    ensure!(
        args.len() == if profile == Profile::Direct { 2 } else { 3 },
        "usage: --check-addon <profile> <module.wasm> [payload]"
    );
    let bytes = super::read_limited(File::open(&args[1])?, super::MAX_INPUT_BYTES)?;
    let payload = if args.len() == 3 {
        super::read_limited(File::open(&args[2])?, profile.limits().1)?
    } else {
        Vec::new()
    };
    let module = Module::from_binary(&engine()?, &bytes)?;
    Fixture::open(&module, profile, &payload)?.run()?;
    println!("PASS  ABI v2 movement, permissions, malformed inputs and recovery");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn compile(wat: &str) -> Module {
        Module::new(&engine().unwrap(), wat).unwrap()
    }

    #[test]
    fn direct_guests_cannot_import_host_functions() {
        let module = compile(
            r#"(module
            (import "wasi_snapshot_preview1" "fd_close" (func (param i32) (result i32))))"#,
        );
        assert!(instantiate(&module, Profile::Direct).is_err());
        assert!(instantiate(&module, Profile::QuickJs).is_ok());
    }

    #[test]
    fn runtime_imports_are_limited_to_the_selected_profile() {
        let module = compile(
            r#"(module
            (import "wasi_snapshot_preview1" "environ_get" (func (param i32 i32) (result i32))))"#,
        );
        assert!(instantiate(&module, Profile::Luau).is_err());
        assert!(instantiate(&module, Profile::QuickJs).is_err());
        assert!(instantiate(&module, Profile::Dotnet).is_ok());
        let other = compile(r#"(module (import "env" "other" (func)))"#);
        assert!(instantiate(&other, Profile::Dotnet).is_err());
    }

    /// Opens a direct guest with these memory limits, export names and buffer address.
    fn open(memory: &str, [buffer, exchange]: [&str; 2], address: u32) -> Result<Fixture> {
        let module = compile(&format!(
            r#"(module
            (memory (export "memory") {memory})
            (func (export "{buffer}") (result i32) i32.const {address})
            (func (export "{exchange}") (param i32) (result i32) i32.const 0))"#,
        ));
        Fixture::open(&module, Profile::Direct, &[])
    }

    fn refused(guest: Result<Fixture>, reason: &str) {
        let error = format!("{:#}", guest.err().expect("the guest was accepted"));
        assert!(error.contains(reason), "expected {reason:?}, got {error:?}");
    }

    const NAMES: [&str; 2] = ["wreck_buffer", "wreck_exchange"];

    #[test]
    fn refuses_a_guest_with_other_export_names() {
        open("1 1", NAMES, 1024).unwrap();
        refused(
            open("1 1", ["old_buffer", "old_exchange"], 1024),
            "`wreck_buffer`",
        );
        refused(
            open("1 1", ["wreck_buffer", "old_exchange"], 1024),
            "`wreck_exchange`",
        );
        // The name comes first, so an old guest with more memory reports it too.
        refused(
            open("17", ["old_buffer", "old_exchange"], 1024),
            "`wreck_buffer`",
        );
    }

    #[test]
    fn direct_guests_declare_exactly_one_page() {
        for memory in ["0 1", "1", "1 2", "2 2", "17"] {
            refused(open(memory, NAMES, 1024), "exactly one page");
        }
    }

    #[test]
    fn rejects_excess_memory_and_incomplete_exchange_buffers() {
        let module = compile("(module (memory 65))");
        assert!(instantiate(&module, Profile::Direct).is_err());
        open("1 1", NAMES, 65472).unwrap();
        refused(open("1 1", NAMES, 65473), "invalid exchange buffer");
    }

    #[test]
    fn separate_stores_do_not_share_memory_or_fuel() {
        let module = compile(
            r#"(module
            (memory (export "memory") 1)
            (func (export "read") (result i32) i32.const 0 i32.load))"#,
        );
        let (mut a, first) = instantiate(&module, Profile::Direct).unwrap();
        let (mut b, second) = instantiate(&module, Profile::Direct).unwrap();
        let memory = first.get_memory(&mut a, "memory").unwrap();
        memory.write(&mut a, 0, &[1]).unwrap();
        let read_a = first.get_typed_func::<(), u32>(&mut a, "read").unwrap();
        let read_b = second.get_typed_func::<(), u32>(&mut b, "read").unwrap();
        assert_eq!(read_a.call(&mut a, ()).unwrap(), 1);
        a.set_fuel(0).unwrap();
        assert!(read_a.call(&mut a, ()).is_err());
        assert_eq!(read_b.call(&mut b, ()).unwrap(), 0);
    }
}
