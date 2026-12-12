//! Updates from X2Win's GitHub repository, without a browser or a console:
//! the launcher asks Git (quietly, with no sign-in) whether the repository has
//! new commits; if you accept, scripts\update.ps1 pulls them and rebuilds what
//! they changed while the launcher shows its progress, then the launcher
//! restarts into its new build when it was one of the things rebuilt.

use crate::detect::NO_WINDOW;
use crate::settings;
use std::io::{BufRead, BufReader};
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::mpsc::Sender;

/// New commits on the repository that this copy can take.
#[derive(Clone, Debug)]
pub struct Available {
    pub behind: usize,
    /// The newest change titles, newest first (at most 6).
    pub titles: Vec<String>,
    /// The commit being offered, so LATER is not asked again for it.
    pub head: String,
}

/// Git with no prompt of any kind: no terminal question, no sign-in window,
/// no credential helper (the repository is public).
fn git(root: &Path) -> Command {
    let mut c = Command::new("git");
    c.arg("-C")
        .arg(root)
        .args(["-c", "credential.helper=", "-c", "credential.interactive=never"])
        .env("GIT_TERMINAL_PROMPT", "0")
        .env("GCM_INTERACTIVE", "never")
        .stdin(Stdio::null())
        .creation_flags(NO_WINDOW);
    c
}

fn output(cmd: &mut Command) -> Option<String> {
    let out = cmd.stderr(Stdio::null()).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).trim().to_owned())
}

/// Asks the repository for news. None when up to date, offline, not a Git
/// download, or when this copy has commits of its own (it can't fast-forward).
pub fn check() -> Option<Available> {
    let root = settings::root();
    if !root.join(".git").exists() {
        return None;
    }
    output(git(&root).args(["fetch", "--quiet", "origin"]))?;
    let counts = output(git(&root).args(["rev-list", "--left-right", "--count", "HEAD...@{u}"]))?;
    let mut n = counts.split_whitespace().map(|v| v.parse::<usize>().unwrap_or(0));
    let (ahead, behind) = (n.next()?, n.next()?);
    if behind == 0 || ahead > 0 {
        return None;
    }
    let head = output(git(&root).args(["rev-parse", "@{u}"]))?;
    let log = output(git(&root).args(["log", "--format=%s", "-n", "6", "HEAD..@{u}"])).unwrap_or_default();
    Some(Available { behind, titles: log.lines().map(str::to_owned).collect(), head })
}

/// What scripts\update.ps1 says as it goes.
#[derive(Debug)]
pub enum Event {
    Step(String),
    Note(String),
    /// Build output, shown dimmed.
    Line(String),
    Restart,
    Done(String),
    Fail(String),
    /// extras.ps1's "@state <id> <state>".
    State(String),
}

fn parse(line: &str) -> Event {
    let line = line.trim_end();
    let (tag, rest) = line.split_once(' ').unwrap_or((line, ""));
    let rest = rest.to_owned();
    match tag {
        "@step" => Event::Step(rest),
        "@note" => Event::Note(rest),
        "@restart" => Event::Restart,
        "@done" => Event::Done(rest),
        "@fail" => Event::Fail(rest),
        "@state" => Event::State(rest),
        _ => Event::Line(line.to_owned()),
    }
}

/// Runs scripts\update.ps1 hidden, sending what it says. The whole output is
/// kept in the logs folder as update.log. Ends with Done or Fail.
pub fn run(tx: Sender<Event>, wake: impl Fn() + Send + Clone + 'static) {
    run_script("update.ps1", &[], "update.log", tx, wake);
}

/// Runs a script of scripts\ hidden with `args`, sending what it says in the
/// same "@step"/"@done" lines; its whole output goes to `log` in the logs folder.
pub fn run_script(script: &str, args: &[&str], log_name: &str, tx: Sender<Event>, wake: impl Fn() + Send + Clone + 'static) {
    let root = settings::root();
    let log_path = crate::game::logs().join(log_name);
    let _ = std::fs::create_dir_all(crate::game::logs());
    let child = Command::new("powershell.exe")
        .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(root.join("scripts").join(script))
        .args(args)
        .current_dir(&root)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .creation_flags(NO_WINDOW)
        .spawn();
    let mut child = match child {
        Ok(c) => c,
        Err(e) => {
            let _ = tx.send(Event::Fail(format!("Could not start {script}: {e}")));
            wake();
            return;
        }
    };
    let log = std::sync::Arc::new(std::sync::Mutex::new(std::fs::File::create(&log_path).ok()));
    let finished = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    let mut readers = Vec::new();
    let pipes: [Box<dyn std::io::Read + Send>; 2] =
        [Box::new(child.stdout.take().unwrap()), Box::new(child.stderr.take().unwrap())];
    for pipe in pipes {
        let (tx, log, wake, finished) = (tx.clone(), log.clone(), wake.clone(), finished.clone());
        readers.push(std::thread::spawn(move || {
            for line in BufReader::new(pipe).split(b'\n').map_while(Result::ok) {
                let line = String::from_utf8_lossy(&line).trim_end().to_owned();
                if let Ok(mut f) = log.lock() {
                    if let Some(f) = f.as_mut() {
                        use std::io::Write;
                        let _ = writeln!(f, "{line}");
                    }
                }
                if line.is_empty() {
                    continue;
                }
                let event = parse(&line);
                if matches!(event, Event::Done(_) | Event::Fail(_)) {
                    finished.store(true, std::sync::atomic::Ordering::SeqCst);
                }
                let _ = tx.send(event);
                wake();
            }
        }));
    }
    for r in readers {
        let _ = r.join();
    }
    let code = child.wait().ok();
    if !finished.load(std::sync::atomic::Ordering::SeqCst) {
        let _ = tx.send(Event::Fail(format!(
            "It stopped unexpectedly ({}). See {log_name} in the logs.",
            code.map(|c| c.to_string()).unwrap_or_default()
        )));
        wake();
    }
}

/// Removes the launcher an update replaced (renamed while it was running).
/// The old one may still be closing, so it tries for a little while.
pub fn tidy() {
    // "<name>.old", or "<name>.old2" and on where an older one was still open (build-launcher.ps1).
    let olds = std::fs::read_dir(settings::root())
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| path.file_name().and_then(|n| n.to_str()).is_some_and(replaced_launcher));
    for old in olds {
        std::thread::spawn(move || {
            // Play GTA VI.exe.old may be the game's own starter, running until the game ends.
            for _ in 0..120 {
                if std::fs::remove_file(&old).is_ok() || !old.exists() {
                    return;
                }
                std::thread::sleep(std::time::Duration::from_millis(500));
            }
        });
    }
}

/// A launcher program an update renamed: `X2Win Launcher.exe.old`, `Play GTA VI.exe.old2`, ...
fn replaced_launcher(name: &str) -> bool {
    ["X2Win Launcher.exe.old", "Play GTA VI.exe.old"]
        .iter()
        .any(|base| name.strip_prefix(base).is_some_and(|rest| rest.chars().all(|c| c.is_ascii_digit())))
}

#[cfg(test)]
mod tidy_tests {
    #[test]
    fn only_the_renamed_launchers_are_tidied() {
        for name in ["X2Win Launcher.exe.old", "X2Win Launcher.exe.old2", "Play GTA VI.exe.old", "Play GTA VI.exe.old13"] {
            assert!(super::replaced_launcher(name), "{name}");
        }
        for name in ["X2Win Launcher.exe", "X2Win Launcher.exe.old.bak", "X2Win Launcher.exe.before-share-20261212", "launcher.ini.old"] {
            assert!(!super::replaced_launcher(name), "{name}");
        }
    }
}

/// Starts the launcher's new build; the caller then closes this one.
pub fn restart() -> Result<(), String> {
    let exe = settings::root().join("X2Win Launcher.exe");
    Command::new(&exe)
        .arg("--after-update")
        .current_dir(settings::root())
        .spawn()
        .map(|_| ())
        .map_err(|e| format!("Could not start the new launcher: {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_scripts_lines() {
        assert!(matches!(parse("@step Building the launcher"), Event::Step(s) if s == "Building the launcher"));
        assert!(matches!(parse("@restart The launcher restarts"), Event::Restart));
        assert!(matches!(parse("@done Updated.\r"), Event::Done(s) if s == "Updated."));
        assert!(matches!(parse("@fail The game is running"), Event::Fail(_)));
        assert!(matches!(parse("   Compiling egui v0.33"), Event::Line(_)));
        assert!(matches!(parse("@restart"), Event::Restart));
    }
}
