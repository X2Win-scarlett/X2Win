//! Starting the game with the engine for this PC: X2Win's own through
//! scripts\play.ps1, X2Win (NVIDIA) (CNF) by its larp.exe (`crate::cnf`), or
//! Darner (old) through its play-nvidia.ps1.

use crate::detect::{Detected, NO_WINDOW};
use crate::engine::{self, Engine, NvidiaStart};
use crate::settings::{Settings, root};
use std::os::windows::process::CommandExt;
use std::process::{Child, Command};

pub fn logs() -> std::path::PathBuf {
    root().join("logs")
}

/// What was detected, kept in launcher.ini (Play GTA VI.exe has no time to
/// detect at every start): detected now if it is not there yet.
fn remember_pc(settings: &mut Settings) {
    if !settings.get("Vendor").is_empty() && !settings.get("VramGB").is_empty() {
        return;
    }
    let d = Detected::run();
    settings.set("Vendor", d.vendor.as_str());
    settings.set("AutoConsole", d.auto("Console"));
    settings.set("VramGB", if d.vram_gb.is_empty() { "?" } else { d.vram_gb.as_str() });
}

/// The streaming budget an AMD engine is started with on a graphics chip with little memory of
/// its own: an integrated Radeon (the 880M here: 512 MB set aside, 290 MB as D3D12 counts it)
/// plays from the PC's RAM, but LarpCity's and Vodka RDNA's automatic budget is a third of the
/// chip's own memory (96 MB here), and the title breaks at +0x2219650 three seconds in. 4000 MB
/// is at or above the title's own (3977 on Series S), which then stands. A card of 4 GB or more
/// keeps the engines' own choice.
fn shared_memory_budget(engine: Engine, vram_gb: &str) -> Option<&'static str> {
    let amd = matches!(engine, Engine::LarpAmd | Engine::VodkaRdna);
    let gb: f64 = vram_gb.trim().parse().ok()?;
    (amd && gb > 0.0 && gb < 4.0).then_some("4000")
}

/// Room an engine wants before the game starts, in GB: (memory Windows can still promise,
/// RAM plus page file; RAM free now). X2Win (AMD) and Darner crashed by writing to an empty
/// address when the PC ran out (Dec 2 logs, with 36 GB promisable at the start). The larp
/// engines promise far less: X2Win Vodka held 17.7 GB in play and stayed smooth with 3 GB of
/// RAM left free (Dec 11 benches), so 40 / 12 warned on every 32 GB PC.
fn need_gb(engine: Engine) -> (f64, f64) {
    if engine.is_larp() { (22.0, 6.0) } else { (40.0, 12.0) }
}

/// Free (RAM, RAM plus page file) in GB.
fn free_memory() -> Option<(f64, f64)> {
    #[repr(C)]
    #[derive(Default)]
    struct MemoryStatusEx {
        length: u32,
        load: u32,
        total_phys: u64,
        avail_phys: u64,
        total_page_file: u64,
        avail_page_file: u64,
        total_virtual: u64,
        avail_virtual: u64,
        avail_extended_virtual: u64,
    }
    unsafe extern "system" {
        fn GlobalMemoryStatusEx(status: *mut MemoryStatusEx) -> i32;
    }
    let mut m = MemoryStatusEx { length: std::mem::size_of::<MemoryStatusEx>() as u32, ..Default::default() };
    // SAFETY: a MEMORYSTATUSEX with its length set, alive across the call.
    if unsafe { GlobalMemoryStatusEx(&mut m) } == 0 {
        return None;
    }
    const GB: f64 = 1024.0 * 1024.0 * 1024.0;
    Some((m.avail_phys as f64 / GB, m.avail_page_file as f64 / GB))
}

/// A warning to show before `engine` starts the game when the PC is short of memory.
pub fn memory_warning(engine: Engine) -> Option<String> {
    let (ram, commit) = free_memory()?;
    memory_message(ram, commit, need_gb(engine))
}

fn memory_message(ram: f64, commit: f64, (need_commit, need_ram): (f64, f64)) -> Option<String> {
    if ram >= need_ram && commit >= need_commit {
        return None;
    }
    Some(format!(
        "Your PC is low on memory ({ram:.0} GB of RAM free, {commit:.0} GB in all with the page file; the game wants about \
         {need_ram:.0} and {need_commit:.0}). It may crash. Close other programs or restart the PC first."
    ))
}

/// Starts the game; the child is the PowerShell that waits for it.
/// Returns it and the engine that plays.
pub fn start(settings: &mut Settings) -> Result<(Child, Engine), String> {
    let exe = settings.game_exe().ok_or(
        "Your game's game_scarlett_master.exe was not found. Choose it in Settings, or run Setup.",
    )?;
    remember_pc(settings);
    let (engine, _) = engine::resolve(settings);
    let build = if settings.get("Build").is_empty() { "diag".to_owned() } else { settings.get("Build").to_owned() };
    if engine == Engine::X2Win {
        let victory = root().join("target").join(&build).join("victory.exe");
        if !victory.is_file() {
            return Err(format!("The emulator is not built yet (target\\{build}\\victory.exe). Run Setup first."));
        }
    }
    settings.set("GameExe", exe.to_string_lossy());
    let stamp = timestamp();
    // The saves are copied aside before the other engine first plays them.
    let last = settings.get("LastEngine").to_owned();
    if !last.is_empty() && engine::saves_key_of(&last) != engine.saves_key() {
        engine::back_up_saves(&stamp, engine).map_err(|e| format!("Could not copy your saves aside before changing engine: {e}"))?;
    }
    // An engine with saves of its own starts from a copy of the shared ones (the first time).
    engine::seed_own_saves(settings, engine).map_err(|e| format!("Could not copy your saves for this engine: {e}"))?;
    settings.set("LastEngine", engine.saves_key());
    settings.save().map_err(|e| format!("Could not save launcher.ini: {e}"))?;
    std::fs::create_dir_all(logs()).ok();
    let log = logs().join(format!("{stamp}.log"));
    let child = match engine {
        Engine::X2Win => Command::new("powershell.exe")
            .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
            .arg(root().join("scripts").join("play.ps1"))
            .arg("-SettingsFile")
            .arg(crate::settings::ini())
            .arg("-Log")
            .arg(&log)
            .current_dir(root())
            .creation_flags(NO_WINDOW)
            .spawn(),
        Engine::Cnf | Engine::Vodka | Engine::LarpAmd | Engine::VodkaRdna | Engine::LarpNvidia => {
            cnf_command(engine, settings, &exe, &log)?.spawn()
        }
        Engine::Nvidia | Engine::Legacy => {
            let victory = engine::nvidia_exe(engine, &build).ok_or(format!("{} is not built: run Setup & Update.", engine.name()))?;
            // Darner's driving keys, from the Controls page, if they were never written
            // (bindings.ini itself is left alone: Darner's F1 may have changed it).
            if let Some(p) = crate::controls::darner_path().map(|p| p.with_file_name("bindings-driving.ini")) {
                if engine == Engine::Nvidia && !p.exists() && p.parent().is_some_and(|d| d.exists()) {
                    let _ = std::fs::write(&p, crate::controls::Controls::load().darner_driving_text());
                }
            }
            // The build that is there (release is used when diag is missing, and the other way round).
            let build = victory.parent().and_then(|p| p.file_name()).map(|n| n.to_string_lossy().to_string()).unwrap_or(build);
            let command = engine::nvidia_command(&nvidia_start(engine, settings, &exe, &build, &log));
            Command::new("powershell.exe")
                .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"])
                .arg(command)
                .current_dir(engine::nvidia_dir(engine))
                .creation_flags(NO_WINDOW)
                .spawn()
        }
    };
    child.map(|c| (c, engine)).map_err(|e| format!("Could not start PowerShell: {e}"))
}

/// X2Win (NVIDIA): `larp.exe run "<game>" --execute --console <console>` in engines\cnf,
/// with the `LARP_*` variables of the launcher's choices (`crate::cnf::env`), its keys
/// and, before its first start, its menu's settings from the player's X2Win ones. Its
/// words go into the launcher's log for this start.
fn cnf_command(engine: Engine, settings: &Settings, exe: &std::path::Path, log: &std::path::Path) -> Result<Command, String> {
    let larp = crate::cnf::exe_of(engine).ok_or(format!("{} is not built: run Setup & Update.", engine.name()))?;
    crate::cnf::write_controls().map_err(|e| format!("Could not write X2Win (NVIDIA)'s controls.ini: {e}"))?;
    crate::cnf::seed_settings(settings).map_err(|e| format!("Could not write X2Win (NVIDIA)'s settings.ini: {e}"))?;
    let menu = crate::cnf::darner_menu();
    let mut args: Vec<std::ffi::OsString> = vec![
        "run".into(),
        exe.as_os_str().to_owned(),
        "--execute".into(),
        "--console".into(),
        crate::cnf::console(settings, &menu).into(),
    ];
    if let Some(mb) = shared_memory_budget(engine, settings.get("VramGB")) {
        args.extend(["--stream-budget".into(), mb.into()]);
    }
    // Vodka's first start here: the D3D12 runtime it is built for (Microsoft's Agility SDK,
    // D3D12\D3D12Core.dll beside vodka.exe) is not there yet, and without it Vodka stops at its
    // first D3D12 call. Its own script fetches it (nuget.org, checked against its SHA-256 and
    // Microsoft's signature), then Vodka starts, in the same child the launcher waits for.
    let mut c = match runtime_fetch(engine, &larp, &args) {
        Some(command) => {
            let mut c = Command::new("powershell.exe");
            c.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"]).arg(command);
            c
        }
        None => {
            let mut c = Command::new(&larp);
            c.args(&args);
            c
        }
    };
    // The launcher's own environment carries no LARP_* of an earlier test.
    for (k, _) in std::env::vars_os() {
        if k.to_string_lossy().to_ascii_uppercase().starts_with("LARP_") {
            c.env_remove(k);
        }
    }
    c.envs(crate::cnf::env(settings, &menu, &engine::dlss_dir(Engine::Cnf)));
    // Its own choice of saves (shared by default, as CNF's).
    c.env("LARP_DATA_DIR", crate::settings::saves_dir_for(settings, engine.saves_key()));
    if matches!(engine, Engine::Vodka | Engine::VodkaRdna) {
        // The vodkas read Darner's key files (bindings.ini, bindings-driving.ini) as they are
        // (Vodka RDNA, on vodka 0.5.5, only the walking one).
        if let Some(walk) = crate::controls::darner_path().filter(|p| p.is_file()) {
            let wheel = walk.with_file_name("bindings-driving.ini");
            if wheel.is_file() && engine == Engine::Vodka {
                c.env("LARP_MNK_BINDINGS_DRIVING", &wheel);
            }
            c.env("LARP_MNK_BINDINGS", walk);
        }
    }
    if engine == Engine::Vodka {
        c.env("LARP_STREAMLINE_DIR", engine::dlss_dir(Engine::Vodka));
    }
    if let Some(shaders) = vodka_shaders(engine, &crate::cnf::dir_of(engine)) {
        c.env("LARP_SHADER_REPLACE", shaders);
    }
    if let Some(fsr) = amd_fsr(engine, &larp) {
        c.env("LARP_FSR_PATH", fsr);
    }
    if let Some(own) = own_cache(engine) {
        // Its own shader cache: one shared with X2Win CNF would make each throw away the
        // other's list of made pipelines at every switch (each larp version keeps its own).
        c.env("LARP_CACHE_DIR", crate::cnf::cache_dir().with_file_name(own));
    }
    if let Ok(out) = std::fs::File::create(log) {
        if let Ok(err) = out.try_clone() {
            c.stdout(out).stderr(err);
        }
    }
    c.current_dir(crate::cnf::dir_of(engine)).creation_flags(NO_WINDOW);
    Ok(c)
}

/// A vodka's replacement shaders, as its build made them: `target\shader-replace`. The vodkas look
/// beside vodka.exe and in `..\..\shader-replace` from its folder, which is `target` only for a
/// build with a target triple (`target\<triple>\release`); X2Win's builds are `target\release`, so
/// without this a fresh build stops at its start ("no replacement shaders"), and an old copy
/// beside vodka.exe would be taken in place of the build's (one here lacked v0.6.0's fog shader).
/// LarpCity's engines find `target\shader-replace` themselves.
fn vodka_shaders(engine: Engine, engine_dir: &std::path::Path) -> Option<std::path::PathBuf> {
    if !matches!(engine, Engine::Vodka | Engine::VodkaRdna) {
        return None;
    }
    let built = engine_dir.join("target").join("shader-replace");
    built.is_dir().then_some(built)
}

/// AMD's FSR files for an AMD engine: the `fsr` folder beside its program, which the runtime
/// fetch fills ([`missing_runtimes`]). Vodka RDNA (on vodka 0.5.5) finds FSR only through
/// `LARP_FSR_PATH` ("FSR not there: LARP_FSR_PATH unset"); LarpCity's looks there itself.
fn amd_fsr(engine: Engine, program: &std::path::Path) -> Option<std::path::PathBuf> {
    if !matches!(engine, Engine::LarpAmd | Engine::VodkaRdna) {
        return None;
    }
    Some(program.parent()?.join("fsr"))
}

/// The shader cache folder of an engine with one of its own (beside X2Win CNF's `cache`).
fn own_cache(engine: Engine) -> Option<&'static str> {
    match engine {
        Engine::Vodka => Some("cache-vodka"),
        Engine::VodkaRdna => Some("cache-vodka-rdna"),
        Engine::LarpAmd => Some("cache-larpcity-amd"),
        Engine::LarpNvidia => Some("cache-larpcity-nvidia"),
        _ => None,
    }
}

/// The runtime files an engine needs and lacks: Microsoft's D3D12 runtime (vodka.exe is built for
/// it and stops at its first D3D12 call without it), and for the AMD engines AMD's FSR too (their
/// upscaler and frame generation on Radeon cards: without it the Series S profile has no room for
/// the full-size picture, +0x2219650). The components `scripts\get-runtimes.ps1` takes, and the
/// file that shows each is there.
fn missing_runtimes(engine: Engine, folder: &std::path::Path) -> Vec<(&'static str, std::path::PathBuf)> {
    let wanted: &[(&'static str, &[&str])] = match engine {
        Engine::Vodka => &[("D3D12", &["D3D12", "D3D12Core.dll"])],
        Engine::VodkaRdna | Engine::LarpAmd => &[("D3D12", &["D3D12", "D3D12Core.dll"]), ("FSR", &["fsr", "amd_fidelityfx_loader_dx12.dll"])],
        _ => &[],
    };
    wanted
        .iter()
        .map(|(c, parts)| (*c, parts.iter().fold(folder.to_path_buf(), |p, s| p.join(s))))
        .filter(|(_, file)| !file.is_file())
        .collect()
}

/// An engine's runtime files, if any is missing: the PowerShell command that fetches them with
/// its `scripts\get-runtimes.ps1` (LarpCity's source has none: X2Win's own, the same files) and
/// then starts `program` with `args` (exiting with its code), or, for a vodka, with 1 and a line
/// for the log when the D3D12 runtime could not be had (FSR missing only leaves the upscaler
/// off; LarpCity (AMD) without D3D12 uses Windows' own runtime).
fn runtime_fetch(engine: Engine, program: &std::path::Path, args: &[std::ffi::OsString]) -> Option<String> {
    let folder = program.parent()?;
    let missing = missing_runtimes(engine, folder);
    if missing.is_empty() {
        return None;
    }
    let own = crate::cnf::dir_of(engine).join("scripts").join("get-runtimes.ps1");
    let script = if own.is_file() { own } else { crate::settings::root().join("scripts").join("get-runtimes.ps1") };
    let components: Vec<&str> = missing.iter().map(|(c, _)| *c).collect();
    let needs_d3d12 = matches!(engine, Engine::Vodka | Engine::VodkaRdna);
    Some(runtime_fetch_command(&script, folder, program, args, &components, engine.name(), needs_d3d12))
}

fn runtime_fetch_command(
    script: &std::path::Path,
    folder: &std::path::Path,
    program: &std::path::Path,
    args: &[std::ffi::OsString],
    components: &[&str],
    name: &str,
    needs_d3d12: bool,
) -> String {
    let q = |s: &std::ffi::OsStr| format!("'{}'", s.to_string_lossy().replace('\'', "''"));
    let core = folder.join("D3D12").join("D3D12Core.dll");
    let args: Vec<String> = args.iter().map(|a| q(a)).collect();
    let what = if components == ["D3D12"] { "the D3D12 runtime it needs (35 MB, once)".to_owned() } else { format!("the runtime files it needs ({}, once)", components.join(", ")) };
    let name_q = name.replace('\'', "''");
    let check = if needs_d3d12 {
        format!(
            "if (-not (Test-Path -LiteralPath {core})) {{ Write-Output 'X2Win: {name_q} needs D3D12\\D3D12Core.dll and it is still missing (no internet?)'; exit 1 }}; ",
            core = q(core.as_os_str()),
        )
    } else {
        String::new()
    };
    format!(
        "Write-Output 'X2Win: first start of {name} here: fetching {what}'; \
         try {{ & {script} -Components {list} -Destination {folder} }} catch {{ Write-Output \"X2Win: the runtime files could not be fetched: $_\" }}; \
         {check}& {program} {args}; exit $LASTEXITCODE",
        name = name_q,
        list = components.join(","),
        script = q(script.as_os_str()),
        folder = q(folder.as_os_str()),
        program = q(program.as_os_str()),
        args = args.join(" "),
    )
}

/// The launcher's settings as Darner's (or VIctory-NVIDIA's) options. Its F1
/// menu's own saved choices still win over these. Darner: mouse and keyboard
/// on (DARNER_MNK), with the keys the launcher's Controls page writes to its
/// bindings.ini. VIctory-NVIDIA reads controls.txt itself.
fn nvidia_start<'a>(
    engine: Engine,
    s: &'a Settings,
    game: &'a std::path::Path,
    build: &'a str,
    log: &'a std::path::Path,
) -> NvidiaStart<'a> {
    let custom = s.custom();
    let console = if custom && !s.get("Console").is_empty() && s.get("Console") != "auto" { s.get("Console") } else { s.get("AutoConsole") };
    let old = engine == Engine::Legacy;
    // Darner's switches are VIctory's renamed.
    let key = |darner: &'static str, victory: &'static str| if old { victory } else { darner };
    let mut more: Vec<(&'static str, String)> = vec![(key("DARNER_DATA_DIR", "VICTORY_DATA_DIR"), crate::settings::saves_dir_for(s, engine.saves_key()).to_string_lossy().to_string())];
    if !old {
        more.push(("DARNER_MNK", "1".to_owned()));
    }
    // The card: the one chosen in Settings, else the NVIDIA one.
    let card = s.get("VICTORY_D3D12_ADAPTER");
    if !card.is_empty() {
        more.push((key("DARNER_ADAPTER", "VICTORY_ADAPTER"), card.to_owned()));
    } else if s.get("Vendor") == "nvidia" {
        more.push((key("DARNER_ADAPTER", "VICTORY_ADAPTER"), "NVIDIA".to_owned()));
    }
    if custom && !s.get("VICTORY_AMBIENT").is_empty() {
        more.push((key("DARNER_AMBIENT", "VICTORY_AMBIENT"), s.get("VICTORY_AMBIENT").to_owned()));
    }
    let dlss = match s.get("NvDlss") {
        d @ ("dlaa" | "quality" | "balanced" | "performance") => d,
        _ => "off",
    };
    NvidiaStart {
        logs: if old { r"victory\logs\victory-nvidia-*.log" } else { r"darner\logs\darner-nvidia-*.log" },
        script: engine::nvidia_script(engine),
        game,
        build,
        series_s: console == "series-s",
        dlss,
        frame_gen: s.get("NvFrameGen").parse::<u32>().ok().filter(|n| (2..=6).contains(n)).unwrap_or(0),
        fps: if !s.get("VICTORY_FRAME_INTERVAL_MS").is_empty() { 60 } else { 30 },
        more,
        log,
    }
}

/// yyyyMMdd-HHmmss in local time, from the system clock (no extra crate).
pub(crate) fn timestamp() -> String {
    #[repr(C)]
    #[derive(Default)]
    struct SystemTime {
        year: u16,
        month: u16,
        _dow: u16,
        day: u16,
        hour: u16,
        minute: u16,
        second: u16,
        _ms: u16,
    }
    unsafe extern "system" {
        fn GetLocalTime(t: *mut SystemTime);
    }
    let mut t = SystemTime::default();
    // SAFETY: a plain out-structure of the documented layout.
    unsafe { GetLocalTime(&mut t) };
    format!("{:04}{:02}{:02}-{:02}{:02}{:02}", t.year, t.month, t.day, t.hour, t.minute, t.second)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn vodka_without_its_d3d12_runtime_fetches_it_then_starts() {
        let dir = std::path::Path::new(r"D:\Games\X2Win's\engines\vodka-x2win\target\release");
        let args: Vec<std::ffi::OsString> = vec!["run".into(), r"D:\GTA VI\game.exe".into(), "--console".into(), "series-s".into()];
        let c = runtime_fetch_command(std::path::Path::new(r"D:\v\scripts\get-runtimes.ps1"), dir, &dir.join("vodka.exe"), &args, &["D3D12"], "X2Win Vodka", true);
        assert!(c.contains(r"& 'D:\v\scripts\get-runtimes.ps1' -Components D3D12 -Destination 'D:\Games\X2Win''s\engines\vodka-x2win\target\release'"));
        assert!(c.contains(r"Test-Path -LiteralPath 'D:\Games\X2Win''s\engines\vodka-x2win\target\release\D3D12\D3D12Core.dll'"));
        assert!(c.ends_with(r"& 'D:\Games\X2Win''s\engines\vodka-x2win\target\release\vodka.exe' 'run' 'D:\GTA VI\game.exe' '--console' 'series-s'; exit $LASTEXITCODE"));
        // CNF never fetches it.
        assert!(runtime_fetch(Engine::Cnf, &dir.join("larp.exe"), &args).is_none());
    }

    #[test]
    fn vodka_rdna_fetches_fsr_too() {
        let nowhere = std::path::Path::new(r"Z:\no\such\folder");
        let rdna: Vec<&str> = missing_runtimes(Engine::VodkaRdna, nowhere).iter().map(|(c, _)| *c).collect();
        assert_eq!(rdna, ["D3D12", "FSR"]);
        let vodka: Vec<&str> = missing_runtimes(Engine::Vodka, nowhere).iter().map(|(c, _)| *c).collect();
        assert_eq!(vodka, ["D3D12"]);
        let args: Vec<std::ffi::OsString> = vec!["run".into()];
        let c = runtime_fetch_command(std::path::Path::new(r"D:\r\scripts\get-runtimes.ps1"), nowhere, &nowhere.join("vodka.exe"), &args, &rdna, "Vodka RDNA (AMD)", true);
        assert!(c.contains("-Components D3D12,FSR -Destination"), "{c}");
        assert!(c.contains("first start of Vodka RDNA (AMD) here"), "{c}");
        assert!(c.contains("still missing"), "{c}");
        // LarpCity (AMD) fetches both too (with X2Win's script: its source has none), and
        // starts without D3D12 (Windows' own runtime then).
        let larp: Vec<&str> = missing_runtimes(Engine::LarpAmd, nowhere).iter().map(|(c, _)| *c).collect();
        assert_eq!(larp, ["D3D12", "FSR"]);
        let c = runtime_fetch(Engine::LarpAmd, &nowhere.join("larp.exe"), &args).expect("fetches");
        assert!(c.contains(r"\scripts\get-runtimes.ps1' -Components D3D12,FSR"), "{c}");
        assert!(!c.contains("still missing"), "{c}");
        assert!(c.ends_with(r"& 'Z:\no\such\folder\larp.exe' 'run'; exit $LASTEXITCODE"), "{c}");
        // Each larp engine but CNF keeps a shader cache of its own.
        assert_eq!(own_cache(Engine::Cnf), None);
        assert_ne!(own_cache(Engine::VodkaRdna), own_cache(Engine::Vodka));
        assert_ne!(own_cache(Engine::LarpAmd), own_cache(Engine::Cnf));
    }

    #[test]
    fn vodkas_take_their_builds_shaders() {
        let here = std::env::temp_dir().join(format!("x2win-vodka-shaders-{}", std::process::id()));
        let built = here.join("target").join("shader-replace");
        std::fs::create_dir_all(&built).unwrap();
        assert_eq!(vodka_shaders(Engine::Vodka, &here), Some(built.clone()));
        assert_eq!(vodka_shaders(Engine::VodkaRdna, &here), Some(built));
        assert_eq!(vodka_shaders(Engine::LarpAmd, &here), None);
        assert_eq!(vodka_shaders(Engine::Cnf, &here), None);
        assert_eq!(vodka_shaders(Engine::Vodka, &here.join("nothing")), None);
        std::fs::remove_dir_all(&here).unwrap();
        // The AMD engines are told where FSR is; the NVIDIA ones are not.
        let exe = std::path::Path::new(r"D:\X\engines\vodka-rdna\target\release\vodka.exe");
        assert_eq!(amd_fsr(Engine::VodkaRdna, exe), Some(std::path::PathBuf::from(r"D:\X\engines\vodka-rdna\target\release\fsr")));
        assert!(amd_fsr(Engine::LarpAmd, exe).is_some());
        assert_eq!(amd_fsr(Engine::Vodka, exe), None);
        assert_eq!(amd_fsr(Engine::Cnf, exe), None);
    }

    #[test]
    fn amd_engines_keep_the_titles_stream_budget_on_integrated_graphics() {
        assert_eq!(shared_memory_budget(Engine::LarpAmd, "0.5"), Some("4000"));
        assert_eq!(shared_memory_budget(Engine::VodkaRdna, "2"), Some("4000"));
        assert_eq!(shared_memory_budget(Engine::VodkaRdna, "16"), None);
        assert_eq!(shared_memory_budget(Engine::LarpAmd, "4"), None);
        assert_eq!(shared_memory_budget(Engine::Cnf, "0.5"), None);
        assert_eq!(shared_memory_budget(Engine::Vodka, "0.5"), None);
        assert_eq!(shared_memory_budget(Engine::LarpAmd, "?"), None);
        assert_eq!(shared_memory_budget(Engine::LarpAmd, ""), None);
        assert_eq!(shared_memory_budget(Engine::LarpAmd, "0"), None);
    }

    #[test]
    fn warns_only_when_short_of_memory() {
        let old = need_gb(Engine::Nvidia);
        assert!(memory_message(16.0, 50.0, old).is_none());
        let low_commit = memory_message(16.0, 36.0, old).expect("Dec 2 crash state");
        assert!(low_commit.contains("16 GB of RAM free, 36 GB in all"), "{low_commit}");
        assert!(memory_message(5.0, 50.0, old).is_some());
        assert_eq!(need_gb(Engine::X2Win), old);
    }

    #[test]
    fn the_larp_engines_play_on_a_32_gb_pc_without_a_warning() {
        for e in [Engine::Vodka, Engine::Cnf] {
            // This PC with Firefox, Discord and the rest open (2026-12-12): 12 GB free, 28 GB promisable.
            assert!(memory_message(12.2, 28.4, need_gb(e)).is_none(), "{e:?}");
            assert!(memory_message(12.0, 18.0, need_gb(e)).is_some(), "{e:?}: less than its 18 GB in play");
            assert!(memory_message(4.0, 30.0, need_gb(e)).is_some(), "{e:?}");
        }
    }

    #[test]
    fn reads_this_pc() {
        let (ram, commit) = free_memory().expect("GlobalMemoryStatusEx");
        assert!(ram > 0.0 && commit >= ram, "{ram} {commit}");
    }
}
