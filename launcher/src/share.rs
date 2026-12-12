//! One file with all of a player's X2Win settings, to keep or to share: the launcher's
//! settings (launcher.ini), the in-game menus' (X2Win CNF and Vodka's F10 settings.ini,
//! Darner's F1 darner-settings.txt) and the controls (Darner's bindings.ini and
//! bindings-driving.ini, which the larp engines' controls are made from at each start).
//!
//! The file is text, so it can be pasted or sent anywhere:
//!
//! ```text
//! # X2Win settings ...
//! [x2win:settings]
//! version=1
//! [x2win:launcher]
//! Mode=custom
//! [x2win:ingame]
//! [picture]
//! frame_generation = 4x
//! ```
//!
//! A `[x2win:...]` line starts a part; any other line (an ini's own `[picture]` included)
//! belongs to the part above it. What is this PC's or private stays out of the file, and
//! stays as it was on import: the game's folder, the SteamGridDB key, the graphics card's
//! name, the detected values, the save choices, and any value that is a path.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

use crate::settings::Settings;

const HEADER: &str = "[x2win:settings]";
const VERSION: u32 = 1;
/// The parts besides the launcher's, with the file each one is.
const FILES: [&str; 4] = ["ingame", "darner", "controls", "controls-driving"];

/// launcher.ini keys that are this PC's or private: never exported, kept on import.
const LOCAL: [&str; 9] = [
    "GameExe",
    "SteamGridDbKey",
    "VICTORY_D3D12_ADAPTER",
    "Vendor",
    "AutoConsole",
    "LastEngine",
    "Intro",
    "Adult",
    "Build",
];

/// Whether a launcher.ini key stays on this PC.
fn local_key(key: &str) -> bool {
    let upper = key.to_ascii_uppercase();
    LOCAL.contains(&key)
        || key.starts_with("Saves_")
        || ["KEY", "TOKEN", "PASSWORD", "SECRET"].iter().any(|w| upper.ends_with(w))
}

/// A value naming a place on this PC (`C:\...`, `\\server\...`, `%LOCALAPPDATA%\...`).
fn looks_like_path(value: &str) -> bool {
    let v = value.trim();
    let b = v.as_bytes();
    (b.len() >= 3 && b[0].is_ascii_alphabetic() && b[1] == b':' && (b[2] == b'\\' || b[2] == b'/'))
        || v.starts_with("\\\\")
        || (v.starts_with('%') && v.contains("%\\"))
}

/// The launcher's settings as shared: no local keys, no paths (in `Extra`, its
/// `;`-separated lines one by one).
pub fn shared_launcher(s: &Settings) -> BTreeMap<String, String> {
    let mut out = BTreeMap::new();
    for (k, v) in &s.values {
        if local_key(k) {
            continue;
        }
        let v = if k == "Extra" {
            v.split(';').filter(|part| !part.split_once('=').is_some_and(|(_, val)| looks_like_path(val))).collect::<Vec<_>>().join(";")
        } else if looks_like_path(v) {
            continue;
        } else {
            v.clone()
        };
        if !v.is_empty() {
            out.insert(k.clone(), v);
        }
    }
    out
}

/// A file's lines worth sharing: its settings, without its comments, blank lines and
/// path values (an ini's `[section]` lines kept).
fn setting_lines(text: &str) -> Vec<String> {
    text.lines()
        .map(|l| l.trim().trim_start_matches('\u{feff}'))
        .filter(|l| !l.is_empty() && !l.starts_with('#') && !l.starts_with(';'))
        .filter(|l| !l.split_once('=').is_some_and(|(_, v)| looks_like_path(v)))
        .filter(|l| !l.to_ascii_lowercase().starts_with("[x2win:"))
        .map(str::to_owned)
        .collect()
}

/// The file's text: the launcher's shared settings and each part's file as read now
/// (`None`: not on this PC, left out). `made` says when, `card` the PC's kind of card.
pub fn export_text(s: &Settings, files: &BTreeMap<&str, Option<String>>, made: &str, card: &str) -> String {
    let mut out = format!(
        "# X2Win settings, exported by X2Win Launcher on {made}.\n\
         # To use them: X2Win Launcher > SETTINGS > IMPORT SETTINGS, and pick this file.\n\
         # Your game folder, Steam key, graphics card name and saves are not in it.\n\
         {HEADER}\nversion={VERSION}\n"
    );
    if !card.is_empty() {
        out.push_str(&format!("card={card}\n"));
    }
    out.push_str("[x2win:launcher]\n");
    for (k, v) in shared_launcher(s) {
        out.push_str(&format!("{k}={v}\n"));
    }
    for part in FILES {
        if let Some(Some(text)) = files.get(part) {
            out.push_str(&format!("[x2win:{part}]\n"));
            for line in setting_lines(text) {
                out.push_str(&line);
                out.push('\n');
            }
        }
    }
    out
}

/// A settings file read back: the launcher's values and the other parts' lines.
#[derive(Debug, Default, PartialEq)]
pub struct Bundle {
    pub card: String,
    pub launcher: BTreeMap<String, String>,
    pub parts: BTreeMap<String, Vec<String>>,
}

/// Reads a settings file; an error says in words why it is not one.
pub fn parse(text: &str) -> Result<Bundle, String> {
    let mut bundle = Bundle::default();
    let mut part: Option<String> = None;
    let mut version: Option<u32> = None;
    for raw in text.lines() {
        let line = raw.trim().trim_start_matches('\u{feff}');
        if let Some(name) = line.strip_prefix("[x2win:").and_then(|l| l.strip_suffix(']')) {
            part = Some(name.trim().to_ascii_lowercase());
            continue;
        }
        if line.is_empty() || line.starts_with('#') || line.starts_with(';') {
            continue;
        }
        match part.as_deref() {
            None => return Err("This is not an X2Win settings file (it does not start with [x2win:settings]).".into()),
            Some("settings") => {
                if let Some((k, v)) = line.split_once('=') {
                    match k.trim() {
                        "version" => version = v.trim().parse().ok(),
                        "card" => bundle.card = v.trim().to_owned(),
                        _ => {}
                    }
                }
            }
            Some("launcher") => {
                if let Some((k, v)) = line.split_once('=') {
                    bundle.launcher.insert(k.trim().to_owned(), v.trim().to_owned());
                }
            }
            Some(name) if FILES.contains(&name) => bundle.parts.entry(name.to_owned()).or_default().push(line.to_owned()),
            // A part a newer launcher writes: left alone.
            Some(_) => {}
        }
    }
    match version {
        None => Err("This is not an X2Win settings file (no [x2win:settings] version line).".into()),
        Some(v) if v > VERSION => Err(format!("These settings come from a newer X2Win (format {v}): update X2Win first.")),
        Some(_) => Ok(bundle),
    }
}

/// This PC's launcher settings with a file's applied: the file's shared values in place
/// of this PC's, this PC's local ones kept (a local key or a path in the file ignored).
pub fn apply_launcher(current: &Settings, bundle: &Bundle) -> Settings {
    let mut s = Settings::default();
    for (k, v) in &current.values {
        if local_key(k) {
            s.set(k, v.clone());
        }
    }
    for (k, v) in &bundle.launcher {
        if !local_key(k) && !looks_like_path(v) {
            s.set(k, v.clone());
        }
    }
    s
}

/// The files the parts are on this PC.
pub fn part_paths() -> BTreeMap<&'static str, PathBuf> {
    let mut m = BTreeMap::new();
    m.insert("ingame", crate::cnf::settings_file());
    m.insert("darner", crate::engine::menu_file(crate::engine::Engine::Nvidia));
    if let Some(walk) = crate::controls::darner_path() {
        m.insert("controls-driving", walk.with_file_name("bindings-driving.ini"));
        m.insert("controls", walk);
    }
    m
}

/// The parts' files as they are now (`None` where a file is not there).
pub fn read_parts() -> BTreeMap<&'static str, Option<String>> {
    part_paths().into_iter().map(|(k, p)| (k, std::fs::read_to_string(p).ok())).collect()
}

/// A part's text as its file: a note on top, then its lines.
fn part_text(part: &str, lines: &[String]) -> String {
    let note = match part {
        "controls" | "controls-driving" => "# Imported by X2Win Launcher from an X2Win settings file.\n",
        _ => "; Imported by X2Win Launcher from an X2Win settings file.\n",
    };
    let mut text = String::from(note);
    for line in lines {
        text.push_str(line);
        text.push('\n');
    }
    text
}

/// Writes a part's file, the one it replaces kept beside it as `<name>.before-import-<stamp>`.
fn write_part(path: &Path, text: &str, stamp: &str) -> std::io::Result<()> {
    if let Some(dir) = path.parent() {
        std::fs::create_dir_all(dir)?;
    }
    if path.is_file() {
        let name = path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
        std::fs::copy(path, path.with_file_name(format!("{name}.before-import-{stamp}")))?;
    }
    std::fs::write(path, text)
}

/// The time now as the file's "exported on" says it: `2026-12-12 01:05`.
fn made_now() -> String {
    let t = crate::game::timestamp();
    format!("{}-{}-{} {}:{}", &t[0..4], &t[4..6], &t[6..8], &t[9..11], &t[11..13])
}

/// Writes this PC's settings file to `path` (SETTINGS > EXPORT SETTINGS, or
/// `X2Win Launcher.exe --export-settings <file>`).
pub fn export_file(s: &Settings, path: &Path) -> Result<(), String> {
    let text = export_text(s, &read_parts(), &made_now(), s.get("Vendor"));
    std::fs::write(path, text).map_err(|e| format!("Could not write {}: {e}", path.display()))
}

/// A file's text: UTF-8, or UTF-16 where a text editor saved it so.
fn file_text(bytes: &[u8]) -> String {
    match bytes {
        [0xff, 0xfe, rest @ ..] => String::from_utf16_lossy(&rest.chunks_exact(2).map(|c| u16::from_le_bytes([c[0], c[1]])).collect::<Vec<_>>()),
        [0xfe, 0xff, rest @ ..] => String::from_utf16_lossy(&rest.chunks_exact(2).map(|c| u16::from_be_bytes([c[0], c[1]])).collect::<Vec<_>>()),
        _ => String::from_utf8_lossy(bytes).into_owned(),
    }
}

/// Imports the settings file at `path` (SETTINGS > IMPORT SETTINGS, or
/// `X2Win Launcher.exe --import-settings <file>`).
pub fn import_file(path: &Path, current: &Settings) -> Result<(Settings, Vec<&'static str>), String> {
    let bytes = std::fs::read(path).map_err(|e| format!("Could not read {}: {e}", path.display()))?;
    import_to(&file_text(&bytes), current, &crate::game::timestamp(), &crate::settings::ini(), &part_paths())
}

/// Imports a settings file: `ini` (kept as launcher.ini.before-import-<stamp>) and every
/// part the file has, at `paths`. The new launcher settings, and what was replaced, in words.
fn import_to(
    text: &str,
    current: &Settings,
    stamp: &str,
    ini: &Path,
    paths: &BTreeMap<&'static str, PathBuf>,
) -> Result<(Settings, Vec<&'static str>), String> {
    let bundle = parse(text)?;
    let s = apply_launcher(current, &bundle);
    write_part(ini, &s.text(), stamp).map_err(|e| format!("Could not write launcher.ini: {e}"))?;
    let mut done = vec!["launcher settings"];
    for part in FILES {
        let (Some(lines), Some(path)) = (bundle.parts.get(part), paths.get(part)) else { continue };
        write_part(path, &part_text(part, lines), stamp).map_err(|e| format!("Could not write {}: {e}", path.display()))?;
        match part {
            "ingame" => done.push("in-game settings (F10)"),
            "darner" => done.push("Darner's F1 settings"),
            "controls" => done.push("controls"),
            // Said with the controls.
            _ => {}
        }
    }
    Ok((s, done))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn settings(pairs: &[(&str, &str)]) -> Settings {
        let mut s = Settings::default();
        for (k, v) in pairs {
            s.set(k, *v);
        }
        s
    }

    fn files() -> BTreeMap<&'static str, Option<String>> {
        let mut f = BTreeMap::new();
        f.insert("ingame", Some("; written by the launcher\n[picture]\nframe_generation = 4x\nray_tracing = off\n\n[untested]\nwater_quality = low\n".to_owned()));
        f.insert("darner", Some("# F1\nDARNER_MENU_FRAMEGEN=5\nDARNER_SHOTS=C:\\Users\\me\\shots\n".to_owned()));
        f.insert("controls", Some("# keys\nSensitivity = 0.015\nMoveUp = W\n".to_owned()));
        f.insert("controls-driving", None);
        f
    }

    #[test]
    fn export_leaves_out_this_pcs_and_private_values() {
        let s = settings(&[
            ("Mode", "custom"),
            ("NvFrameGen", "4"),
            ("GameExe", "D:\\Games\\GTA VI\\game_scarlett_master.exe"),
            ("SteamGridDbKey", "abc123"),
            ("VICTORY_D3D12_ADAPTER", "NVIDIA GeForce RTX 5070 Ti Laptop GPU"),
            ("Saves_cnf", "slot2"),
            ("Vendor", "nvidia"),
            ("Extra", "VICTORY_A=1;VICTORY_DUMP=C:\\dump"),
        ]);
        let text = export_text(&s, &files(), "2026-12-12 00:40", "nvidia");
        for gone in ["GameExe", "abc123", "RTX 5070", "Saves_cnf", "Vendor=", "C:\\dump", "C:\\Users", "written by the launcher"] {
            assert!(!text.contains(gone), "{gone} must not be exported:\n{text}");
        }
        for kept in ["Mode=custom", "NvFrameGen=4", "Extra=VICTORY_A=1", "[picture]", "frame_generation = 4x", "[untested]", "DARNER_MENU_FRAMEGEN=5", "MoveUp = W", "card=nvidia"] {
            assert!(text.contains(kept), "{kept} must be exported:\n{text}");
        }
        assert!(!text.contains("[x2win:controls-driving]"), "a part not on this PC is left out");
    }

    #[test]
    fn a_file_reads_back_as_it_was_written() {
        let s = settings(&[("Mode", "custom"), ("Quality", "performance"), ("Engine", "vodka")]);
        let text = export_text(&s, &files(), "now", "");
        let b = parse(&text).unwrap();
        assert_eq!(b.launcher.get("Engine").map(String::as_str), Some("vodka"));
        assert_eq!(b.parts["ingame"], vec!["[picture]", "frame_generation = 4x", "ray_tracing = off", "[untested]", "water_quality = low"]);
        assert_eq!(b.parts["controls"], vec!["Sensitivity = 0.015", "MoveUp = W"]);
        assert!(!b.parts.contains_key("controls-driving"));
        // Exported again from what was imported: the same settings.
        let again = apply_launcher(&Settings::default(), &b);
        assert_eq!(shared_launcher(&again), shared_launcher(&s));
    }

    #[test]
    fn import_keeps_this_pcs_values_and_replaces_the_shared_ones() {
        let here = settings(&[
            ("GameExe", "E:\\GTA\\game_scarlett_master.exe"),
            ("SteamGridDbKey", "mine"),
            ("Vendor", "amd"),
            ("Saves_cnf", "slot1"),
            ("Quality", "quality"),
            ("RayTracing", "1"),
        ]);
        let text = "[x2win:settings]\nversion=1\n[x2win:launcher]\nQuality=performance\nGameExe=C:\\theirs.exe\nSteamGridDbKey=theirs\nVICTORY_DUMP=D:\\x\n";
        let s = apply_launcher(&here, &parse(text).unwrap());
        assert_eq!(s.get("Quality"), "performance");
        assert_eq!(s.get("GameExe"), "E:\\GTA\\game_scarlett_master.exe");
        assert_eq!(s.get("SteamGridDbKey"), "mine");
        assert_eq!(s.get("Vendor"), "amd");
        assert_eq!(s.get("Saves_cnf"), "slot1");
        assert_eq!(s.get("RayTracing"), "", "a shared setting the file does not have is the default again");
        assert_eq!(s.get("VICTORY_DUMP"), "", "a path from someone else's PC is not taken");
    }

    #[test]
    fn other_files_are_refused_in_words() {
        assert!(parse("hello\nworld").unwrap_err().contains("not an X2Win settings file"));
        assert!(parse("").unwrap_err().contains("not an X2Win settings file"));
        assert!(parse("[x2win:settings]\nversion=9\n").unwrap_err().contains("newer X2Win"));
        assert!(parse("\u{feff}[x2win:settings]\r\nversion=1\r\n[x2win:launcher]\r\nMode=custom\r\n").is_ok(), "a BOM and CRLF are fine");
        assert!(parse("[x2win:settings]\nversion=1\n[x2win:someday]\nx=1\n").is_ok(), "a newer part is ignored");
    }

    #[test]
    fn import_writes_each_file_and_keeps_the_ones_it_replaces() {
        let dir = std::env::temp_dir().join(format!("x2win-share-test-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let ini = dir.join("launcher.ini");
        std::fs::write(&ini, "GameExe=E:\\GTA\\game.exe\nQuality=quality\n").unwrap();
        let mut paths = BTreeMap::new();
        paths.insert("ingame", dir.join("data").join("7952987A").join("settings.ini"));
        paths.insert("controls", dir.join("bindings.ini"));
        paths.insert("controls-driving", dir.join("bindings-driving.ini"));
        std::fs::write(&paths["controls"], "MoveUp = Z\n").unwrap();
        let here = settings(&[("GameExe", "E:\\GTA\\game.exe"), ("Quality", "quality")]);
        let text = "[x2win:settings]\nversion=1\n[x2win:launcher]\nQuality=performance\n\
                    [x2win:ingame]\n[picture]\nframe_generation = 4x\n[x2win:controls]\nMoveUp = W\n";
        let (s, done) = import_to(text, &here, "20261212-010000", &ini, &paths).unwrap();
        let read = |p: &Path| std::fs::read_to_string(p).unwrap();
        assert_eq!(done, vec!["launcher settings", "in-game settings (F10)", "controls"]);
        assert_eq!(s.get("Quality"), "performance");
        assert!(read(&ini).contains("Quality=performance") && read(&ini).contains("GameExe=E:\\GTA\\game.exe"));
        assert!(read(&dir.join("launcher.ini.before-import-20261212-010000")).contains("Quality=quality"));
        assert!(read(&paths["ingame"]).ends_with("[picture]\nframe_generation = 4x\n"), "a folder not there yet is made");
        assert!(read(&paths["controls"]).ends_with("MoveUp = W\n"));
        assert_eq!(read(&dir.join("bindings.ini.before-import-20261212-010000")), "MoveUp = Z\n");
        assert!(!paths["controls-driving"].exists(), "a part the file does not have is left alone");
        assert!(import_to("not settings", &here, "x", &ini, &paths).is_err());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_file_saved_as_utf16_still_reads() {
        let text = "[x2win:settings]\r\nversion=1\r\n";
        let mut bytes = vec![0xff, 0xfe];
        bytes.extend(text.encode_utf16().flat_map(u16::to_le_bytes));
        assert_eq!(file_text(&bytes), text);
        assert_eq!(file_text(text.as_bytes()), text);
    }

    #[test]
    fn paths_are_recognised() {
        for p in ["C:\\Users\\me", "d:/games", "\\\\nas\\share", "%LOCALAPPDATA%\\x2win"] {
            assert!(looks_like_path(p), "{p}");
        }
        for v in ["4x", "1080to1440", "series-s", "Mouse1", "0.9", "VICTORY_A=1"] {
            assert!(!looks_like_path(v), "{v}");
        }
    }
}
