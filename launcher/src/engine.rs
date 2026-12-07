//! Which emulator plays the game: X2Win's own (from Belobug's AMD version) or
//! Darner (VIctory-NVIDIA's continuation, by the same author), picked from the
//! graphics card unless Settings names one. The old VIctory-NVIDIA can be
//! chosen too where it is still built (engines\victory-nvidia): it was taken
//! down, so setup cannot download it any more.
//!
//! Darner lives in engines\darner (setup.ps1 downloads and builds it on PCs
//! with an NVIDIA card) and starts through its own scripts\play-nvidia.ps1;
//! VIctory-NVIDIA through its scripts\play-foxhound.ps1. The engines read the
//! same saves (data_dir); the saves are copied aside whenever the engine changes.

use crate::settings::{Settings, data_dir, root};
use std::path::{Path, PathBuf};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Engine {
    X2Win,
    /// Darner.
    Nvidia,
    /// The old VIctory-NVIDIA, where it is still built.
    Legacy,
}

/// launcher.ini's Engine values, in the settings page's order.
pub const CHOICES: [&str; 4] = ["auto", "x2win", "nvidia", "victory-nvidia"];

impl Engine {
    pub fn key(self) -> &'static str {
        match self {
            Engine::X2Win => "x2win",
            Engine::Nvidia => "nvidia",
            Engine::Legacy => "victory-nvidia",
        }
    }

    pub fn name(self) -> &'static str {
        match self {
            Engine::X2Win => "X2Win (AMD)",
            Engine::Nvidia => "X2Win (NVIDIA)",
            Engine::Legacy => "VIctory-NVIDIA",
        }
    }
}

/// An NVIDIA engine's folder (Darner's for X2Win, which has none of its own).
pub fn nvidia_dir(e: Engine) -> PathBuf {
    root().join("engines").join(if e == Engine::Legacy { "victory-nvidia" } else { "darner" })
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
    nvidia_exe(e, "diag").is_some() && nvidia_script(e).is_file()
}

/// NVIDIA's DLSS files (Get-NVIDIA-DLSS.cmd puts them there). A folder with
/// the frame generation file but not the upscaler's is not enough.
pub fn nvidia_files(e: Engine) -> bool {
    let sl = nvidia_dir(e).join("nvidia-sdk").join("Streamline").join("bin").join("x64");
    sl.join("sl.interposer.dll").is_file() && sl.join("sl.dlss.dll").is_file()
}

/// What its F1 menu saved: applied at every start, over the launcher's choices.
pub fn menu_file(e: Engine) -> PathBuf {
    nvidia_dir(e).join(if e == Engine::Legacy { "victory-settings.txt" } else { "darner-settings.txt" })
}

/// Which engines are built here: Darner, and the old VIctory-NVIDIA.
#[derive(Clone, Copy, Debug, Default)]
pub struct Built {
    pub darner: bool,
    pub legacy: bool,
}

pub fn built() -> Built {
    Built { darner: nvidia_installed(Engine::Nvidia), legacy: nvidia_installed(Engine::Legacy) }
}

/// The engine for a choice ("auto", "x2win", "nvidia", "victory-nvidia"), the
/// card's maker and which engines are built, and why.
pub fn resolve_with(choice: &str, vendor: &str, built: Built) -> (Engine, &'static str) {
    let installed = built.darner;
    match choice {
        "x2win" => (Engine::X2Win, "chosen in Settings"),
        "victory-nvidia" if built.legacy => (Engine::Legacy, "chosen in Settings"),
        "victory-nvidia" if installed => (Engine::Nvidia, "VIctory-NVIDIA is not built here, so X2Win (NVIDIA) plays"),
        "victory-nvidia" => (Engine::X2Win, "VIctory-NVIDIA is not built here"),
        "nvidia" if installed => (Engine::Nvidia, "chosen in Settings"),
        "nvidia" => (Engine::X2Win, "X2Win (NVIDIA) is chosen but not installed: Setup & Update builds it"),
        _ if vendor == "nvidia" && installed => (Engine::Nvidia, "automatic: an NVIDIA card"),
        _ if vendor == "nvidia" => (Engine::X2Win, "automatic: X2Win (NVIDIA) is not installed yet (Setup & Update builds it)"),
        _ if vendor.is_empty() => (Engine::X2Win, "automatic"),
        _ => (Engine::X2Win, "automatic: not an NVIDIA card"),
    }
}

pub fn resolve(s: &Settings) -> (Engine, &'static str) {
    resolve_with(s.get("Engine"), s.get("Vendor"), built())
}

/// Copies every title's saves to <data_dir>\x2win-save-backups\<stamp> before
/// <engine> when the engine changes, so a save one engine cannot read is not
/// lost. Returns where they went.
pub fn back_up_saves(stamp: &str, to: Engine) -> std::io::Result<Option<PathBuf>> {
    let data = data_dir();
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
    let cmd = nvidia_dir(e).join("Get-NVIDIA-DLSS.cmd");
    if !cmd.is_file() {
        return Err(format!("{} is not installed: run Setup & Update first.", e.name()));
    }
    use std::os::windows::process::CommandExt;
    // `start` takes the window title as its first quoted argument: written out as is.
    std::process::Command::new("cmd.exe")
        .raw_arg(format!("/c start \"NVIDIA DLSS files\" /d \"{}\" \"{}\"", nvidia_dir(e).display(), cmd.display()))
        .spawn()
        .map(|_| ())
        .map_err(|e| format!("Could not open Get-NVIDIA-DLSS.cmd: {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    const DARNER: Built = Built { darner: true, legacy: false };
    const NONE: Built = Built { darner: false, legacy: false };
    const BOTH: Built = Built { darner: true, legacy: true };

    #[test]
    fn automatic_follows_the_card_and_what_is_installed() {
        assert_eq!(resolve_with("auto", "nvidia", DARNER).0, Engine::Nvidia);
        assert_eq!(resolve_with("", "nvidia", BOTH).0, Engine::Nvidia, "never the old one by itself");
        assert_eq!(resolve_with("auto", "nvidia", NONE).0, Engine::X2Win);
        assert_eq!(resolve_with("auto", "amd", DARNER).0, Engine::X2Win);
        assert_eq!(resolve_with("auto", "intel", DARNER).0, Engine::X2Win);
        assert_eq!(resolve_with("auto", "", DARNER).0, Engine::X2Win);
    }

    #[test]
    fn a_chosen_engine_wins_unless_it_is_missing() {
        assert_eq!(resolve_with("x2win", "nvidia", DARNER).0, Engine::X2Win);
        assert_eq!(resolve_with("nvidia", "amd", DARNER).0, Engine::Nvidia);
        assert_eq!(resolve_with("nvidia", "nvidia", NONE).0, Engine::X2Win);
        assert_eq!(resolve_with("victory-nvidia", "nvidia", BOTH).0, Engine::Legacy);
        assert_eq!(resolve_with("victory-nvidia", "nvidia", DARNER).0, Engine::Nvidia, "Darner stands in");
        assert_eq!(resolve_with("victory-nvidia", "nvidia", NONE).0, Engine::X2Win);
    }

    #[test]
    fn each_nvidia_engine_has_its_own_files() {
        assert!(nvidia_dir(Engine::Legacy).ends_with(r"engines\victory-nvidia"));
        assert!(nvidia_dir(Engine::Nvidia).ends_with(r"engines\darner"));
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
