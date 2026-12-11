//! launcher.ini: `key=value` lines, read by scripts\play.ps1 too
//! (`-SettingsFile`). `VICTORY_*` lines win over the automatic settings.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// Where the launcher's files are: the folder of the program (the repository).
pub fn root() -> PathBuf {
    std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(Path::to_path_buf))
        .unwrap_or_else(|| PathBuf::from("."))
}

pub fn ini() -> PathBuf {
    root().join("launcher.ini")
}

pub fn art(name: &str) -> PathBuf {
    root().join("launcher").join("art").join(name)
}

#[derive(Clone, Default, Debug, PartialEq)]
pub struct Settings {
    pub values: BTreeMap<String, String>,
}

impl Settings {
    pub fn load() -> Settings {
        Settings::parse(&std::fs::read_to_string(ini()).unwrap_or_default())
    }

    pub fn parse(text: &str) -> Settings {
        let mut values = BTreeMap::new();
        for line in text.lines() {
            let line = line.trim().trim_start_matches('\u{feff}');
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            if let Some((k, v)) = line.split_once('=') {
                values.insert(k.trim().to_owned(), v.trim().to_owned());
            }
        }
        Settings { values }
    }

    pub fn text(&self) -> String {
        let mut out = String::from(
            "# X2Win launcher settings (scripts\\play.ps1 -SettingsFile reads them).\n\
             # Mode=auto: play.ps1 picks the settings for this PC; VICTORY_* lines win over them.\n",
        );
        for (k, v) in &self.values {
            out.push_str(&format!("{k}={v}\n"));
        }
        out
    }

    pub fn save(&self) -> std::io::Result<()> {
        std::fs::write(ini(), self.text())
    }

    pub fn get(&self, key: &str) -> &str {
        self.values.get(key).map(String::as_str).unwrap_or("")
    }

    pub fn set(&mut self, key: &str, value: impl Into<String>) {
        let value = value.into();
        if value.is_empty() {
            self.values.remove(key);
        } else {
            self.values.insert(key.to_owned(), value);
        }
    }

    pub fn custom(&self) -> bool {
        self.get("Mode") == "custom"
    }

    /// The game's executable: saved, or victory.toml's game_dir with
    /// game_scarlett_master.exe in it.
    pub fn game_exe(&self) -> Option<PathBuf> {
        let saved = PathBuf::from(self.get("GameExe"));
        if !self.get("GameExe").is_empty() && saved.is_file() {
            return Some(saved);
        }
        let exe = Path::new(&toml_path("game_dir")?).join("game_scarlett_master.exe");
        exe.is_file().then_some(exe)
    }
}

/// Values the launcher keeps for itself in launcher.ini (what it detected,
/// the engine it last played with): the settings page leaves them alone.
pub const KEPT: [&str; 5] = ["Vendor", "AutoConsole", "LastEngine", "Intro", "Adult"];

/// A `key = 'value'` line of victory.toml here.
pub fn toml_path(key: &str) -> Option<String> {
    toml_value(&std::fs::read_to_string(root().join("victory.toml")).ok()?, key)
}

fn toml_value(text: &str, key: &str) -> Option<String> {
    for line in text.lines() {
        let line = line.trim().trim_start_matches('\u{feff}');
        let Some((k, v)) = line.split_once('=') else { continue };
        if k.trim() == key {
            return Some(v.trim().trim_matches(|c| c == '\'' || c == '"').to_owned());
        }
    }
    None
}

/// Which saves an engine plays (launcher.ini's `Saves_<key>`, by its
/// [`crate::engine::Engine::saves_key`]): empty or `shared` for the shared saves (the
/// default), else the key of the engine whose own saves it plays (its own, or another's).
pub fn saves_choice(s: &Settings, key: &str) -> String {
    let v = s.get(&format!("Saves_{key}")).trim().to_owned();
    if v.is_empty() { "shared".to_owned() } else { v }
}

/// The folder of a set of saves: [`data_dir`] for `shared`, else `data-<set>` beside it.
pub fn saves_set_dir(set: &str) -> PathBuf {
    let shared = data_dir();
    if set == "shared" {
        return shared;
    }
    let name = shared.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_else(|| "data".to_owned());
    shared.with_file_name(format!("{name}-{set}"))
}

/// Where an engine's saves (and its menu's settings) are, as [`saves_choice`] says.
pub fn saves_dir_for(s: &Settings, key: &str) -> PathBuf {
    saves_set_dir(&saves_choice(s, key))
}

/// [`saves_dir_for`] with launcher.ini read now.
pub fn saves_dir(key: &str) -> PathBuf {
    saves_dir_for(&Settings::load(), key)
}

/// Where the saves are: VICTORY_DATA_DIR, else victory.toml's data_dir, else
/// the emulator's default (%LOCALAPPDATA%\victory\data). Both engines use it.
pub fn data_dir() -> PathBuf {
    if let Some(d) = std::env::var_os("VICTORY_DATA_DIR") {
        return PathBuf::from(d);
    }
    if let Some(d) = toml_path("data_dir") {
        return PathBuf::from(d);
    }
    PathBuf::from(std::env::var_os("LOCALAPPDATA").unwrap_or_default()).join("victory").join("data")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn saves_are_shared_unless_an_engine_picks_another_set() {
        let mut s = Settings::default();
        assert_eq!(saves_choice(&s, "cnf"), "shared");
        assert_eq!(saves_dir_for(&s, "cnf"), data_dir());
        s.set("Saves_cnf", "cnf");
        s.set("Saves_darner", "cnf");
        let own = saves_dir_for(&s, "cnf");
        assert_ne!(own, data_dir());
        assert_eq!(own.parent(), data_dir().parent());
        assert!(own.file_name().unwrap().to_string_lossy().ends_with("-cnf"));
        assert_eq!(saves_dir_for(&s, "darner"), own, "one engine can play another's saves");
        s.set("Saves_cnf", "shared");
        assert_eq!(saves_dir_for(&s, "cnf"), data_dir());
    }

    #[test]
    fn reads_what_it_writes() {
        let mut s = Settings::default();
        s.set("Mode", "custom");
        s.set("VICTORY_PORT_CBV", "0");
        s.set("Empty", "");
        let back = Settings::parse(&s.text());
        assert_eq!(back, s);
        assert!(back.custom());
        assert_eq!(back.get("Empty"), "");
    }

    #[test]
    fn reads_a_toml_path() {
        let toml = "[paths]\ngame_dir = 'D:\\My Game'\ndata_dir = \"E:\\saves\"\ncache_dir_extra = 'x'\n";
        assert_eq!(toml_value(toml, "game_dir").as_deref(), Some("D:\\My Game"));
        assert_eq!(toml_value(toml, "data_dir").as_deref(), Some("E:\\saves"));
        assert_eq!(toml_value(toml, "cache_dir"), None);
    }

    #[test]
    fn ignores_comments_and_a_byte_order_mark() {
        let s = Settings::parse("\u{feff}# hi\nGameExe = C:\\a b\\x.exe \n\n");
        assert_eq!(s.get("GameExe"), "C:\\a b\\x.exe");
    }
}
