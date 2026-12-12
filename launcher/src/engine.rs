//! Which emulator plays the game: X2Win's own (from Belobug's AMD version),
//! X2Win (NVIDIA) (X2Win's fork of CNF/LarpCity, the main NVIDIA engine since
//! 2026-12-08), or Darner (old) (VIctory-NVIDIA's continuation, X2Win's NVIDIA
//! engine before), picked from the graphics card unless Settings names one. The
//! old VIctory-NVIDIA can be chosen too where it is still built
//! (engines\victory-nvidia): it was taken down, so setup cannot download it any more.
//!
//! X2Win (NVIDIA) lives in engines\cnf (the `x2win` branch) and its larp.exe is
//! started straight from here (`crate::cnf`). Darner lives in engines\darner and
//! starts through its own scripts\play-nvidia.ps1; VIctory-NVIDIA through its
//! scripts\play-foxhound.ps1. The engines read the same saves (data_dir): the
//! saves are copied aside whenever the engine changes.

use crate::settings::{Settings, data_dir, root};
use std::path::{Path, PathBuf};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Engine {
    X2Win,
    /// X2Win (NVIDIA): X2Win's fork of CNF/LarpCity (engines\cnf).
    Cnf,
    /// Darner (old).
    Nvidia,
    /// The old VIctory-NVIDIA, where it is still built.
    Legacy,
    /// X2Win Vodka: X2Win's changes on vodka (skuza-oss/vodka, a larp fork; engines\vodka-x2win).
    Vodka,
    /// LarpCity (AMD): LarpCity's own AMD Radeon build (larpcity/larp, release/amd-*; engines\larpcity-amd).
    LarpAmd,
    /// Vodka RDNA: vodka made to run on AMD Radeon cards (VGLALALA/vodka-rdna; engines\vodka-rdna).
    VodkaRdna,
    /// LarpCity (NVIDIA): upstream LarpCity as it is (larpcity/larp, main; engines\larpcity-nvidia).
    LarpNvidia,
}

/// launcher.ini's Engine values, in the settings page's order. "nvidia" is the
/// main NVIDIA engine, X2Win (NVIDIA) (Darner); "cnf" X2Win's CNF/LarpCity fork, the
/// other NVIDIA choice. Darner was measured smoother (2026-12-08: 0 hitches and pauses
/// a minute with its textures kept cut, against CNF's 1-1.4 and a 1.2 s freeze).
/// "darner" (CNF's main days) is read as "nvidia".
pub const CHOICES: [&str; 9] =
    ["auto", "x2win", "nvidia", "cnf", "victory-nvidia", "vodka", "larpcity-amd", "vodka-rdna", "larpcity-nvidia"];

/// Every engine, for the saves picker.
pub const ALL: [Engine; 8] = [
    Engine::X2Win,
    Engine::Nvidia,
    Engine::Cnf,
    Engine::Vodka,
    Engine::LarpAmd,
    Engine::VodkaRdna,
    Engine::LarpNvidia,
    Engine::Legacy,
];

impl Engine {
    /// Its Engine value in launcher.ini.
    #[allow(dead_code)]
    pub fn key(self) -> &'static str {
        match self {
            Engine::X2Win => "x2win",
            Engine::Cnf => "cnf",
            Engine::Nvidia => "nvidia",
            Engine::Legacy => "victory-nvidia",
            Engine::Vodka => "vodka",
            Engine::LarpAmd => "larpcity-amd",
            Engine::VodkaRdna => "vodka-rdna",
            Engine::LarpNvidia => "larpcity-nvidia",
        }
    }

    /// What launcher.ini's LastEngine says for it: the engine that last wrote the
    /// saves (a change copies them aside first).
    pub fn saves_key(self) -> &'static str {
        match self {
            Engine::X2Win => "x2win",
            Engine::Cnf => "cnf",
            Engine::Nvidia => "darner",
            Engine::Legacy => "victory-nvidia",
            Engine::Vodka => "vodka",
            Engine::LarpAmd => "larpcity-amd",
            Engine::VodkaRdna => "vodka-rdna",
            Engine::LarpNvidia => "larpcity-nvidia",
        }
    }

    /// Whether it is larp (CNF / LarpCity) or a fork of it: started and set up alike.
    pub fn is_larp(self) -> bool {
        matches!(self, Engine::Cnf | Engine::Vodka | Engine::LarpAmd | Engine::VodkaRdna | Engine::LarpNvidia)
    }

    /// Whether it is made for AMD Radeon cards.
    pub fn is_amd(self) -> bool {
        matches!(self, Engine::X2Win | Engine::LarpAmd | Engine::VodkaRdna)
    }

    pub fn name(self) -> &'static str {
        match self {
            // Belobug's: the first AMD engine, long outdated (it no longer reaches the game on
            // the PCs tried, 2026-12-12); played only when chosen or when nothing else is built.
            Engine::X2Win => "X2Win (AMD, old)",
            Engine::Cnf => "X2Win CNF",
            Engine::Nvidia => "X2Win (NVIDIA)",
            Engine::Legacy => "VIctory-NVIDIA",
            Engine::Vodka => "X2Win Vodka",
            Engine::LarpAmd => "LarpCity (AMD)",
            Engine::VodkaRdna => "Vodka RDNA (AMD)",
            Engine::LarpNvidia => "LarpCity (NVIDIA)",
        }
    }
}

/// A LastEngine value as [`Engine::saves_key`] spells it: before CNF, "nvidia" was Darner.
pub fn saves_key_of(last: &str) -> &str {
    if last == "nvidia" { "darner" } else { last }
}

/// An NVIDIA engine's folder.
pub fn nvidia_dir(e: Engine) -> PathBuf {
    root().join("engines").join(match e {
        Engine::Legacy => "victory-nvidia",
        Engine::Cnf => "cnf",
        Engine::Vodka => "vodka-x2win",
        Engine::LarpAmd => "larpcity-amd",
        Engine::VodkaRdna => "vodka-rdna",
        Engine::LarpNvidia => "larpcity-nvidia",
        _ => "darner",
    })
}

/// Where an engine's NVIDIA DLSS files are: X2Win (NVIDIA) uses Darner's
/// (Get-NVIDIA-DLSS.cmd is Darner's), every other engine its own.
fn files_dir(e: Engine) -> PathBuf {
    nvidia_dir(if e.is_larp() { Engine::Nvidia } else { e })
}

/// The folder with NVIDIA's Streamline and DLSS files, for LARP_DLSS_PATH.
pub fn dlss_dir(e: Engine) -> PathBuf {
    files_dir(e).join("nvidia-sdk").join("Streamline").join("bin").join("x64")
}

/// Its emulator for a build ("diag" or "release"): that build, else the
/// other one when only it is built.
pub fn nvidia_exe(e: Engine, build: &str) -> Option<PathBuf> {
    let other = if build == "release" { "diag" } else { "release" };
    let name = if e == Engine::Legacy { "victory.exe" } else { "darner.exe" };
    [build, other].iter().map(|b| nvidia_dir(e).join("target").join(b).join(name)).find(|p| p.is_file())
}

/// The script that starts it.
pub fn nvidia_script(e: Engine) -> PathBuf {
    nvidia_dir(e).join("scripts").join(if e == Engine::Legacy { "play-foxhound.ps1" } else { "play-nvidia.ps1" })
}

pub fn nvidia_installed(e: Engine) -> bool {
    if e.is_larp() {
        return crate::cnf::exe_of(e).is_some();
    }
    nvidia_exe(e, "diag").is_some() && nvidia_script(e).is_file()
}

/// NVIDIA's DLSS files (Get-NVIDIA-DLSS.cmd puts them there). A folder with
/// the frame generation file but not the upscaler's is not enough.
pub fn nvidia_files(e: Engine) -> bool {
    let sl = dlss_dir(e);
    sl.join("sl.interposer.dll").is_file() && sl.join("sl.dlss.dll").is_file()
}

/// What its F1 menu saved: applied at every start, over the launcher's choices.
/// X2Win (NVIDIA)'s menu (F10) keeps its settings in the title's settings.ini
/// beside the saves (`crate::cnf::settings_file`).
pub fn menu_file(e: Engine) -> PathBuf {
    match e {
        e if e.is_larp() => crate::cnf::settings_file(),
        Engine::Legacy => nvidia_dir(e).join("victory-settings.txt"),
        _ => nvidia_dir(e).join("darner-settings.txt"),
    }
}

/// Which engines are built here: X2Win (NVIDIA), Darner, and the old VIctory-NVIDIA.
#[derive(Clone, Copy, Debug, Default)]
pub struct Built {
    pub cnf: bool,
    pub darner: bool,
    pub legacy: bool,
    pub vodka: bool,
    pub larp_amd: bool,
    pub vodka_rdna: bool,
    pub larp_nvidia: bool,
}

pub fn built() -> Built {
    Built {
        cnf: nvidia_installed(Engine::Cnf),
        darner: nvidia_installed(Engine::Nvidia),
        legacy: nvidia_installed(Engine::Legacy),
        vodka: nvidia_installed(Engine::Vodka),
        larp_amd: nvidia_installed(Engine::LarpAmd),
        vodka_rdna: nvidia_installed(Engine::VodkaRdna),
        larp_nvidia: nvidia_installed(Engine::LarpNvidia),
    }
}

/// The engine for a choice ("auto", "x2win", "nvidia", "cnf", "victory-nvidia"; "darner"
/// as "nvidia"), the card's maker and which engines are built, and why.
pub fn resolve_with(choice: &str, vendor: &str, built: Built) -> (Engine, &'static str) {
    match choice {
        "x2win" => (Engine::X2Win, "chosen in Settings"),
        "vodka" if built.vodka => (Engine::Vodka, "chosen in Settings"),
        "vodka" if built.cnf => (Engine::Cnf, "X2Win Vodka is not built here, so X2Win CNF plays"),
        "vodka" if built.darner => (Engine::Nvidia, "X2Win Vodka is not built here, so X2Win (NVIDIA) plays"),
        "vodka" => instead(vendor, built, "X2Win Vodka is not built here: Setup & Update builds it"),
        "victory-nvidia" if built.legacy => (Engine::Legacy, "chosen in Settings"),
        // A choice not built here plays the best NVIDIA engine that is (a tester's PC with only
        // some built played X2Win (AMD), 2026-12-12), X2Win (AMD) only when none is.
        "victory-nvidia" if built.darner => (Engine::Nvidia, "VIctory-NVIDIA is not built here, so X2Win (NVIDIA) plays"),
        "victory-nvidia" if built.vodka => (Engine::Vodka, "VIctory-NVIDIA is not built here, so X2Win Vodka plays"),
        "victory-nvidia" if built.cnf => (Engine::Cnf, "VIctory-NVIDIA is not built here, so X2Win CNF plays"),
        "victory-nvidia" => instead(vendor, built, "VIctory-NVIDIA is not built here"),
        "cnf" if built.cnf => (Engine::Cnf, "chosen in Settings"),
        "cnf" if built.vodka => (Engine::Vodka, "X2Win CNF is not built here, so X2Win Vodka plays"),
        "cnf" if built.darner => (Engine::Nvidia, "X2Win CNF is not built here, so X2Win (NVIDIA) plays"),
        "cnf" => instead(vendor, built, "X2Win CNF is not built here: Setup & Update builds it"),
        "nvidia" | "darner" if built.darner => (Engine::Nvidia, "chosen in Settings"),
        "nvidia" | "darner" if built.vodka => (Engine::Vodka, "X2Win (NVIDIA) is not built yet, so X2Win Vodka plays"),
        "nvidia" | "darner" if built.cnf => (Engine::Cnf, "X2Win (NVIDIA) is not built yet, so X2Win CNF plays"),
        "nvidia" | "darner" => instead(vendor, built, "X2Win (NVIDIA) is chosen but not installed: Setup & Update builds it"),
        "larpcity-amd" if built.larp_amd => (Engine::LarpAmd, "chosen in Settings"),
        "larpcity-amd" if built.vodka_rdna => (Engine::VodkaRdna, "LarpCity (AMD) is not built here, so Vodka RDNA plays"),
        "larpcity-amd" => instead(vendor, built, "LarpCity (AMD) is not built here: Setup & Update builds it"),
        "vodka-rdna" if built.vodka_rdna => (Engine::VodkaRdna, "chosen in Settings"),
        "vodka-rdna" if built.larp_amd => (Engine::LarpAmd, "Vodka RDNA is not built here, so LarpCity (AMD) plays"),
        "vodka-rdna" => instead(vendor, built, "Vodka RDNA is not built here: Setup & Update builds it"),
        "larpcity-nvidia" if built.larp_nvidia => (Engine::LarpNvidia, "chosen in Settings"),
        "larpcity-nvidia" if built.cnf => (Engine::Cnf, "LarpCity (NVIDIA) is not built here, so X2Win CNF plays"),
        "larpcity-nvidia" => instead(vendor, built, "LarpCity (NVIDIA) is not built here: Setup builds it when asked"),
        _ => automatic(vendor, built),
    }
}

/// The automatic engine for the card's maker and what is built here.
fn automatic(vendor: &str, built: Built) -> (Engine, &'static str) {
    match vendor {
        // X2Win Vodka first where it is built: on the same save and settings (2026-12-11, RT on and
        // off, no frame generation) it made 26.3-26.8 fps, 1 % low 21.5-21.7, against X2Win CNF's
        // 17.3-17.8 and 12-13.6, with no pauses. Then X2Win CNF: on the same settings and spot
        // (2026-12-08, 4x frame generation) it was smooth in 3 runs of 3, X2Win (NVIDIA) in about half.
        "nvidia" if built.vodka => (Engine::Vodka, "automatic: an NVIDIA card"),
        "nvidia" if built.cnf => (Engine::Cnf, "automatic: an NVIDIA card (X2Win Vodka is not built here)"),
        "nvidia" if built.larp_nvidia => (Engine::LarpNvidia, "automatic: an NVIDIA card (X2Win Vodka and CNF are not built here)"),
        "nvidia" if built.darner => (Engine::Nvidia, "automatic: an NVIDIA card (X2Win CNF is not built yet)"),
        "nvidia" => (Engine::X2Win, "automatic: X2Win (NVIDIA) is not installed yet (Setup & Update builds it)"),
        // On AMD: LarpCity's own AMD build (the user, 2026-12-12: "for amd it's larpCity"), then
        // Vodka RDNA (vodka made for Radeon cards); Belobug's old X2Win (AMD) only when neither is
        // built (2026-12-12: it no longer reaches the game).
        "amd" if built.larp_amd => (Engine::LarpAmd, "automatic: an AMD card"),
        "amd" if built.vodka_rdna => (Engine::VodkaRdna, "automatic: an AMD card (LarpCity (AMD) is not built here)"),
        "amd" => (Engine::X2Win, "automatic: an AMD card, and no AMD engine is built yet (Setup & Update builds them)"),
        "" => (Engine::X2Win, "automatic"),
        _ if built.larp_amd => (Engine::LarpAmd, "automatic: not an NVIDIA or AMD card"),
        _ if built.vodka_rdna => (Engine::VodkaRdna, "automatic: not an NVIDIA or AMD card"),
        _ => (Engine::X2Win, "automatic: not an NVIDIA card"),
    }
}

/// A choice not built here: the automatic engine, or X2Win (AMD) with why.
fn instead(vendor: &str, built: Built, missing: &'static str) -> (Engine, &'static str) {
    match automatic(vendor, built) {
        (Engine::X2Win, _) => (Engine::X2Win, missing),
        (e, _) => (e, "the engine chosen is not built here, so the automatic one plays"),
    }
}

pub fn resolve(s: &Settings) -> (Engine, &'static str) {
    resolve_with(s.get("Engine"), s.get("Vendor"), built())
}

/// Copies every title's saves to <data_dir>\x2win-save-backups\<stamp> before
/// <engine> when the engine changes, so a save one engine cannot read is not
/// lost. Returns where they went.
pub fn back_up_saves(stamp: &str, to: Engine) -> std::io::Result<Option<PathBuf>> {
    let data = crate::settings::saves_dir(to.saves_key());
    let backup = data.join("x2win-save-backups").join(format!("{stamp} before {}", to.name()));
    let mut any = false;
    let Ok(titles) = std::fs::read_dir(&data) else { return Ok(None) };
    for title in titles.flatten() {
        let saves = title.path().join("saves");
        if title.file_name() != "x2win-save-backups" && saves.is_dir() {
            copy_dir(&saves, &backup.join(title.file_name()).join("saves"))?;
            any = true;
        }
    }
    Ok(any.then_some(backup))
}

/// For an engine set to play a set of saves other than the shared one: that set's folder,
/// made the first time from a copy of the shared saves and menu settings (not their
/// backups). The saves are the same files for every engine (each reads the title's own
/// save format), so a copy is all the conversion it takes.
pub fn seed_own_saves(s: &Settings, e: Engine) -> std::io::Result<()> {
    let own = crate::settings::saves_dir_for(s, e.saves_key());
    let shared = data_dir();
    if own == shared || own.exists() {
        return Ok(());
    }
    std::fs::create_dir_all(&own)?;
    let Ok(entries) = std::fs::read_dir(&shared) else { return Ok(()) };
    for entry in entries.flatten() {
        if entry.file_name() == "x2win-save-backups" {
            continue;
        }
        let target = own.join(entry.file_name());
        if entry.file_type()?.is_dir() {
            copy_dir(&entry.path(), &target)?;
        } else {
            std::fs::copy(entry.path(), target)?;
        }
    }
    Ok(())
}

fn copy_dir(from: &Path, to: &Path) -> std::io::Result<()> {
    std::fs::create_dir_all(to)?;
    for entry in std::fs::read_dir(from)? {
        let entry = entry?;
        let target = to.join(entry.file_name());
        if entry.file_type()?.is_dir() {
            copy_dir(&entry.path(), &target)?;
        } else {
            std::fs::copy(entry.path(), target)?;
        }
    }
    Ok(())
}

/// A PowerShell single-quoted string.
fn q(s: &str) -> String {
    format!("'{}'", s.replace('\'', "''"))
}

/// How an NVIDIA engine (Darner or VIctory-NVIDIA) is started.
pub struct NvidiaStart<'a> {
    /// Its logs, under %LOCALAPPDATA%.
    pub logs: &'static str,
    pub script: PathBuf,
    pub game: &'a Path,
    pub build: &'a str,
    pub series_s: bool,
    /// off, dlaa, quality, balanced, performance
    pub dlss: &'a str,
    /// 0 (off) or 2 to 4 frames shown for each one made
    pub frame_gen: u32,
    pub fps: u32,
    /// DARNER_* (VICTORY_* for VIctory-NVIDIA) switches for -More.
    pub more: Vec<(&'static str, String)>,
    /// Where its log is copied when the game ends (the launcher's logs).
    pub log: &'a Path,
}

/// The PowerShell -Command that starts it, waits for the game and copies its
/// log next to X2Win's.
pub fn nvidia_command(s: &NvidiaStart) -> String {
    // Frame generation needs DLSS upscaling with this script.
    let dlss = if s.frame_gen > 0 && s.dlss == "off" { "quality" } else { s.dlss };
    let mut c = format!("$began = Get-Date; & {} -Exe {} -Build {}", q(&s.script.to_string_lossy()), q(&s.game.to_string_lossy()), s.build);
    if s.series_s {
        c.push_str(" -SeriesS");
    }
    c.push_str(&format!(" -Dlss {dlss}"));
    if s.frame_gen > 0 {
        c.push_str(&format!(" -FrameGen -FrameGenX {}", s.frame_gen.clamp(2, 6)));
    }
    c.push_str(&format!(" -Fps {}", s.fps.clamp(1, 1000)));
    if !s.more.is_empty() {
        let more: Vec<String> = s.more.iter().map(|(k, v)| format!("{k}={}", q(v))).collect();
        c.push_str(&format!(" -More @{{{}}}", more.join("; ")));
    }
    c.push_str(&format!(
        "; $l = Get-ChildItem (Join-Path $env:LOCALAPPDATA {}) -ErrorAction SilentlyContinue | \
         Where-Object LastWriteTime -ge $began | Sort-Object LastWriteTime | Select-Object -Last 1; \
         if ($l) {{ Copy-Item -LiteralPath $l.FullName -Destination {} }}",
        q(s.logs),
        q(&s.log.to_string_lossy())
    ));
    c
}

/// Opens Get-NVIDIA-DLSS.cmd in its own window: it downloads NVIDIA's files
/// (about 70 MB, from NVIDIA's GitHub) once, and shows what it does.
pub fn get_nvidia_files(e: Engine) -> Result<(), String> {
    let dir = files_dir(e);
    let cmd = dir.join("Get-NVIDIA-DLSS.cmd");
    if !cmd.is_file() {
        return Err(format!("{} is not installed: run Setup & Update first.", e.name()));
    }
    use std::os::windows::process::CommandExt;
    // `start` takes the window title as its first quoted argument: written out as is.
    std::process::Command::new("cmd.exe")
        .raw_arg(format!("/c start \"NVIDIA DLSS files\" /d \"{}\" \"{}\"", dir.display(), cmd.display()))
        .spawn()
        .map(|_| ())
        .map_err(|e| format!("Could not open Get-NVIDIA-DLSS.cmd: {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    const DARNER: Built = Built { cnf: false, darner: true, legacy: false, vodka: false, larp_amd: false, vodka_rdna: false, larp_nvidia: false };
    const CNF: Built = Built { cnf: true, darner: true, legacy: false, vodka: false, larp_amd: false, vodka_rdna: false, larp_nvidia: false };
    const NONE: Built = Built { cnf: false, darner: false, legacy: false, vodka: false, larp_amd: false, vodka_rdna: false, larp_nvidia: false };
    const ALL: Built = Built { cnf: true, darner: true, legacy: true, vodka: false, larp_amd: false, vodka_rdna: false, larp_nvidia: false };

    #[test]
    fn automatic_follows_the_card_and_what_is_installed() {
        assert_eq!(resolve_with("auto", "nvidia", CNF).0, Engine::Cnf, "X2Win CNF where Vodka is not built");
        assert_eq!(resolve_with("auto", "nvidia", Built { vodka: true, ..CNF }).0, Engine::Vodka, "X2Win Vodka is the main NVIDIA engine");
        assert_eq!(resolve_with("auto", "amd", Built { vodka: true, ..CNF }).0, Engine::X2Win, "Vodka needs an NVIDIA card");
        assert_eq!(resolve_with("cnf", "nvidia", Built { vodka: true, ..CNF }).0, Engine::Cnf, "X2Win CNF stays selectable");
        assert_eq!(resolve_with("auto", "nvidia", Built { cnf: false, ..CNF }).0, Engine::Nvidia, "Darner until CNF is built");
        assert_eq!(resolve_with("", "nvidia", ALL).0, Engine::Cnf, "never an old one by itself");
        assert_eq!(resolve_with("auto", "nvidia", NONE).0, Engine::X2Win);
        assert_eq!(resolve_with("auto", "amd", CNF).0, Engine::X2Win);
        assert_eq!(resolve_with("auto", "intel", CNF).0, Engine::X2Win);
        assert_eq!(resolve_with("auto", "", CNF).0, Engine::X2Win);
    }

    #[test]
    fn a_chosen_engine_wins_unless_it_is_missing() {
        assert_eq!(resolve_with("x2win", "nvidia", CNF).0, Engine::X2Win);
        assert_eq!(resolve_with("nvidia", "amd", CNF).0, Engine::Nvidia);
        assert_eq!(resolve_with("darner", "nvidia", CNF).0, Engine::Nvidia, "CNF's days' Darner (old) is the main one");
        assert_eq!(resolve_with("cnf", "nvidia", CNF).0, Engine::Cnf, "X2Win CNF stays selectable");
        assert_eq!(resolve_with("cnf", "nvidia", DARNER).0, Engine::Nvidia);
        assert_eq!(resolve_with("nvidia", "nvidia", Built { darner: false, ..CNF }).0, Engine::Cnf);
        assert_eq!(resolve_with("nvidia", "nvidia", NONE).0, Engine::X2Win);
        assert_eq!(resolve_with("victory-nvidia", "nvidia", ALL).0, Engine::Legacy);
        assert_eq!(resolve_with("victory-nvidia", "nvidia", CNF).0, Engine::Nvidia);
        assert_eq!(resolve_with("victory-nvidia", "nvidia", NONE).0, Engine::X2Win);
    }

    #[test]
    fn last_engine_nvidia_from_before_cnf_was_darner() {
        assert_eq!(saves_key_of("nvidia"), Engine::Nvidia.saves_key());
        assert_ne!(saves_key_of("nvidia"), Engine::Cnf.saves_key(), "the first CNF start copies the saves aside");
        assert_eq!(saves_key_of("cnf"), Engine::Cnf.saves_key());
        assert_eq!(Engine::Nvidia.key(), "nvidia", "Engine=nvidia picks the main NVIDIA engine");
        assert_eq!(Engine::Cnf.key(), "cnf");
    }

    #[test]
    fn each_nvidia_engine_has_its_own_files() {
        assert!(nvidia_dir(Engine::Legacy).ends_with(r"engines\victory-nvidia"));
        assert!(nvidia_dir(Engine::Nvidia).ends_with(r"engines\darner"));
        assert!(nvidia_dir(Engine::Cnf).ends_with(r"engines\cnf"));
        assert!(dlss_dir(Engine::Cnf).starts_with(nvidia_dir(Engine::Nvidia)), "CNF uses Darner's DLSS files");
        assert!(nvidia_script(Engine::Nvidia).ends_with("play-nvidia.ps1"), "Darner has no play-foxhound.ps1");
        assert!(nvidia_script(Engine::Legacy).ends_with("play-foxhound.ps1"));
        assert!(menu_file(Engine::Legacy).ends_with("victory-settings.txt"));
    }

    #[test]
    fn the_command_quotes_paths_and_turns_dlss_on_for_frame_generation() {
        let script = PathBuf::from(r"C:\X2Win\engines\darner\scripts\play-nvidia.ps1");
        let game = PathBuf::from(r"D:\Bob's Games\game_scarlett_master.exe");
        let log = PathBuf::from(r"C:\X2Win\logs\1.log");
        let start = NvidiaStart {
            logs: r"darner\logs\darner-nvidia-*.log",
            script,
            game: &game,
            build: "diag",
            series_s: true,
            dlss: "off",
            frame_gen: 3,
            fps: 30,
            more: vec![("DARNER_ADAPTER", "NVIDIA".to_owned()), ("DARNER_DATA_DIR", r"D:\data".to_owned())],
            log: &log,
        };
        let c = nvidia_command(&start);
        assert!(c.contains(r"-Exe 'D:\Bob''s Games\game_scarlett_master.exe'"), "{c}");
        assert!(c.contains("-Build diag -SeriesS -Dlss quality -FrameGen -FrameGenX 3 -Fps 30"), "{c}");
        assert!(c.contains(r"-More @{DARNER_ADAPTER='NVIDIA'; DARNER_DATA_DIR='D:\data'}"), "{c}");
        assert!(c.ends_with(r"Copy-Item -LiteralPath $l.FullName -Destination 'C:\X2Win\logs\1.log' }"), "{c}");

        let off = NvidiaStart { frame_gen: 0, series_s: false, more: Vec::new(), ..start };
        let c = nvidia_command(&off);
        assert!(c.contains("-Build diag -Dlss off -Fps 30;"), "{c}");
        assert!(!c.contains("-More") && !c.contains("-FrameGen"), "{c}");
    }

    #[test]
    fn saves_are_copied_with_their_folders() {
        let dir = std::env::temp_dir().join(format!("x2win-copy-test-{}", std::process::id()));
        let from = dir.join("from");
        std::fs::create_dir_all(from.join("slot1")).unwrap();
        std::fs::write(from.join("slot1").join("save.bin"), b"abc").unwrap();
        std::fs::write(from.join("index"), b"1").unwrap();
        copy_dir(&from, &dir.join("to")).unwrap();
        assert_eq!(std::fs::read(dir.join("to").join("slot1").join("save.bin")).unwrap(), b"abc");
        assert_eq!(std::fs::read(dir.join("to").join("index")).unwrap(), b"1");
        std::fs::remove_dir_all(&dir).unwrap();
    }
}

#[cfg(test)]
mod vodka_tests {
    use super::*;

    #[test]
    fn vodka_is_a_larp_engine_with_its_own_folder_and_shared_saves_key() {
        assert!(Engine::Vodka.is_larp() && Engine::Cnf.is_larp() && !Engine::Nvidia.is_larp());
        assert!(nvidia_dir(Engine::Vodka).ends_with(r"engines\vodka-x2win"));
        assert!(dlss_dir(Engine::Vodka).starts_with(nvidia_dir(Engine::Nvidia)), "vodka uses Darner's DLSS files");
        assert_eq!(Engine::Vodka.key(), "vodka");
        let built = Built { cnf: true, darner: true, legacy: false, vodka: true, larp_amd: false, vodka_rdna: false, larp_nvidia: false };
        assert_eq!(resolve_with("vodka", "nvidia", built).0, Engine::Vodka);
        assert_eq!(resolve_with("vodka", "nvidia", Built { vodka: false, ..built }).0, Engine::Cnf);
        assert_eq!(resolve_with("auto", "nvidia", built).0, Engine::Vodka, "automatic: X2Win Vodka where it is built (2026-12-11)");
    }

    #[test]
    fn a_choice_not_built_plays_a_built_nvidia_engine_before_x2win_amd() {
        let only_vodka = Built { cnf: false, darner: false, legacy: false, vodka: true, larp_amd: false, vodka_rdna: false, larp_nvidia: false };
        for choice in ["cnf", "nvidia", "darner", "victory-nvidia"] {
            let (e, why) = resolve_with(choice, "nvidia", only_vodka);
            assert_eq!(e, Engine::Vodka, "{choice}");
            assert!(why.contains("so X2Win Vodka plays"), "{choice}: {why}");
        }
        let only_darner = Built { cnf: false, darner: true, legacy: false, vodka: false, larp_amd: false, vodka_rdna: false, larp_nvidia: false };
        assert_eq!(resolve_with("vodka", "nvidia", only_darner).0, Engine::Nvidia);
        assert_eq!(resolve_with("cnf", "nvidia", only_darner).0, Engine::Nvidia);
        let none = Built { cnf: false, darner: false, legacy: false, vodka: false, larp_amd: false, vodka_rdna: false, larp_nvidia: false };
        assert_eq!(resolve_with("vodka", "nvidia", none).0, Engine::X2Win);
        assert_eq!(resolve_with("x2win", "nvidia", only_vodka).0, Engine::X2Win, "chosen: kept");
    }
}

#[cfg(test)]
mod amd_tests {
    use super::*;

    const NVIDIA_BUILT: Built = Built { cnf: true, darner: true, legacy: false, vodka: true, larp_amd: false, vodka_rdna: false, larp_nvidia: false };

    #[test]
    fn automatic_on_amd_is_larpcity_amd_then_vodka_rdna_then_the_old_one() {
        let both = Built { larp_amd: true, vodka_rdna: true, ..Built::default() };
        assert_eq!(resolve_with("auto", "amd", both).0, Engine::LarpAmd, "the user, 2026-12-12: for amd it's larpCity");
        assert_eq!(resolve_with("auto", "amd", Built { larp_amd: false, ..both }).0, Engine::VodkaRdna, "no LarpCity (AMD): Vodka RDNA");
        assert_eq!(resolve_with("auto", "amd", Built::default()).0, Engine::X2Win, "nothing built: the old one");
        assert_eq!(resolve_with("auto", "intel", both).0, Engine::LarpAmd, "neither NVIDIA nor AMD: LarpCity's AMD build");
        assert_eq!(resolve_with("auto", "nvidia", Built { larp_amd: true, vodka_rdna: true, ..NVIDIA_BUILT }).0, Engine::Vodka);
    }

    #[test]
    fn larpcity_nvidia_is_a_choice_never_the_automatic_engine_where_vodka_is_built() {
        let built = Built { larp_nvidia: true, ..NVIDIA_BUILT };
        assert_eq!(resolve_with("larpcity-nvidia", "nvidia", built).0, Engine::LarpNvidia);
        assert_eq!(resolve_with("auto", "nvidia", built).0, Engine::Vodka, "the user: for Nvidia it's vodka");
        assert_eq!(resolve_with("larpcity-nvidia", "nvidia", NVIDIA_BUILT).0, Engine::Cnf, "not built: X2Win CNF");
        assert_eq!(resolve_with("auto", "nvidia", Built { larp_nvidia: true, ..Built::default() }).0, Engine::LarpNvidia);
        let e = Engine::LarpNvidia;
        assert!(e.is_larp() && !e.is_amd());
        assert!(nvidia_dir(e).ends_with(r"engines\larpcity-nvidia"));
        assert_eq!(e.key(), "larpcity-nvidia");
        assert!(CHOICES.contains(&e.key()) && ALL.contains(&e));
    }
    #[test]
    fn amd_choices_fall_back_to_the_other_amd_engine_then_automatic() {
        let rdna = Built { vodka_rdna: true, ..Built::default() };
        let larp = Built { larp_amd: true, ..Built::default() };
        assert_eq!(resolve_with("vodka-rdna", "amd", rdna).0, Engine::VodkaRdna);
        assert_eq!(resolve_with("larpcity-amd", "amd", larp).0, Engine::LarpAmd);
        assert_eq!(resolve_with("vodka-rdna", "amd", larp).0, Engine::LarpAmd);
        assert_eq!(resolve_with("larpcity-amd", "amd", rdna).0, Engine::VodkaRdna);
        assert_eq!(resolve_with("cnf", "amd", rdna).0, Engine::VodkaRdna, "an NVIDIA choice on an AMD PC: the AMD engine built");
        assert_eq!(resolve_with("vodka-rdna", "amd", Built::default()).0, Engine::X2Win);
        assert_eq!(resolve_with("x2win", "amd", rdna).0, Engine::X2Win, "the old one stays choosable");
    }

    #[test]
    fn amd_engines_are_larp_engines_with_their_own_folders_and_saves_keys() {
        for (e, dir, key) in [(Engine::LarpAmd, r"engines\larpcity-amd", "larpcity-amd"), (Engine::VodkaRdna, r"engines\vodka-rdna", "vodka-rdna")] {
            assert!(e.is_larp() && e.is_amd(), "{e:?}");
            assert!(nvidia_dir(e).ends_with(dir), "{e:?}");
            assert_eq!(e.key(), key);
            assert!(CHOICES.contains(&key));
            assert!(ALL.contains(&e));
        }
        assert!(crate::cnf::dir_of(Engine::VodkaRdna).ends_with(r"engines\vodka-rdna"));
        assert!(!Engine::Vodka.is_amd() && !Engine::Cnf.is_amd());
    }
}
