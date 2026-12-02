use crate::util::{command_exists, info, ok, run as exec, warn};
use anyhow::{anyhow, bail, Result};
use std::path::{Path, PathBuf};

/// The noctalia SDDM theme dir whose `theme.conf` + `Assets/background.png` are
/// the login screen — the same files `login.rs` manages and grogu's `sddm`
/// target writes.
const GREETER_DIR: &str = "/usr/share/sddm/themes/noctalia";

/// The reaper wallpaper variants a login can be pinned to; each maps to
/// `thanatos-reaper-<variant>-4k.png` in the wallpaper set.
const VARIANTS: [&str; 4] = ["crimson", "cyber-blue", "toxic-green", "void-purple"];

fn pin_marker(home: &Path) -> PathBuf {
    home.join(".config/noctalia/greeter-pinned")
}

fn seed_marker(home: &Path) -> PathBuf {
    home.join(".config/noctalia/greeter-seeded")
}

fn variant_wallpaper(variant: &str) -> String {
    format!("thanatos-reaper-{variant}-4k.png")
}

/// What `dotctl greeter <what>` asks for. Pure, so the parse is unit-tested
/// without touching the system.
#[derive(Debug, PartialEq, Eq)]
enum Action {
    Pin(String),
    Track,
    Status,
}

fn parse_action(what: &str) -> Result<Action> {
    match what {
        "status" => Ok(Action::Status),
        "track" => Ok(Action::Track),
        v if VARIANTS.contains(&v) => Ok(Action::Pin(v.to_string())),
        other => bail!(
            "unknown greeter target `{other}` — use one of: {}, track, status",
            VARIANTS.join(", ")
        ),
    }
}

pub(crate) fn run(home: &Path, repo: &Path, what: &str) -> Result<()> {
    match parse_action(what)? {
        Action::Status => status(home, repo),
        Action::Track => track(home),
        Action::Pin(v) => pin(home, repo, &v),
    }
}

/// The variant wallpaper on disk: the deployed copy under ~/Pictures/Wallpapers
/// first, then the repo's wallpapers clone. `None` for anyone without the
/// (owner-only) wallpaper set.
fn resolve_wallpaper(home: &Path, repo: &Path, variant: &str) -> Option<PathBuf> {
    let name = variant_wallpaper(variant);
    [
        home.join("Pictures/Wallpapers").join(&name),
        repo.join("wallpapers").join(&name),
    ]
    .into_iter()
    .find(|p| p.is_file())
}

/// Pin the login to a reaper variant: open the greeter files, let grogu retint
/// *only* the login from that wallpaper (`--only sddm`), then relock it.
fn pin(home: &Path, repo: &Path, variant: &str) -> Result<()> {
    let greeter = Path::new(GREETER_DIR);
    if !greeter.is_dir() {
        bail!("the noctalia SDDM theme isn't installed ({GREETER_DIR} missing) — run `dotctl install` first");
    }
    if !command_exists("grogu") {
        bail!("grogu not found — it is what themes the login; run `dotctl install` first");
    }
    let wallpaper = resolve_wallpaper(home, repo, variant).ok_or_else(|| {
        anyhow!(
            "{} not found in ~/Pictures/Wallpapers or the wallpapers clone — can't theme the login without it",
            variant_wallpaper(variant)
        )
    })?;

    let conf = greeter.join("theme.conf");
    let bg = greeter.join("Assets/background.png");

    // Open the files so grogu (run as the user) can rewrite them, then let it
    // retint only the login — the rest of the desktop is left as-is.
    unlock(&conf, &bg);
    info(&format!(
        "Theming the login from {} ...",
        wallpaper.display()
    ));
    let wp = wallpaper.to_string_lossy().into_owned();
    if let Err(e) = exec("grogu", &["apply", "--only", "sddm", "--extract", &wp]) {
        // grogu failed after unlock() opened the files — relock them so a
        // failed theming never leaves the login world-writable, then report.
        let _ = lock(&conf, &bg);
        return Err(e);
    }

    // Record the pin — and that the greeter is now user-managed, so deploy's
    // one-time crimson seed won't clobber this — then relock it read-only.
    mark(home, true);
    if lock(&conf, &bg) {
        ok(&format!(
            "login pinned to the {variant} reaper (relocked read-only) — `dotctl greeter track` to resume wallpaper-tracking"
        ));
    } else {
        warn(&format!(
            "login pinned to the {variant} reaper, but relocking failed (see above) — the greeter files may be writable; re-run `dotctl greeter {variant}`"
        ));
    }
    Ok(())
}

/// Hand the login back to grogu's wallpaper-tracking: drop the pin and reopen
/// the files so the next wallpaper change retints it.
fn track(home: &Path) -> Result<()> {
    mark(home, false);
    let greeter = Path::new(GREETER_DIR);
    if greeter.is_dir() {
        unlock(
            &greeter.join("theme.conf"),
            &greeter.join("Assets/background.png"),
        );
    }
    ok("login now tracks the desktop wallpaper — grogu retints it on the next change (or run `grogu apply --only sddm --extract`)");
    Ok(())
}

fn status(home: &Path, repo: &Path) -> Result<()> {
    let pinned = pin_marker(home).exists();
    println!(
        "pinned:  {}",
        if pinned {
            "yes — fixed login"
        } else {
            "no — tracks the desktop wallpaper"
        }
    );

    let greeter = Path::new(GREETER_DIR);
    if greeter.is_dir() {
        let bg = greeter.join("Assets/background.png");
        match current_variant(home, repo, &bg) {
            Some(v) => println!("variant: {v} reaper"),
            None => println!("variant: custom / not a known reaper"),
        }
    } else {
        println!("variant: noctalia SDDM theme not installed");
    }

    match active_dm() {
        Some(dm) if dm == "sddm.service" => println!("dm:      sddm (active)"),
        Some(other) => println!("dm:      {other} (not sddm — the noctalia greeter is inactive)"),
        None => println!("dm:      none enabled"),
    }
    Ok(())
}

/// Which variant the live greeter background is, by byte-equality against the
/// known reaper wallpapers; `None` for a custom image or one not on disk.
fn current_variant(home: &Path, repo: &Path, bg: &Path) -> Option<String> {
    let bg_bytes = std::fs::read(bg).ok()?;
    VARIANTS.iter().find_map(|v| {
        let wp = resolve_wallpaper(home, repo, v)?;
        (std::fs::read(&wp).ok()? == bg_bytes).then(|| v.to_string())
    })
}

/// Basename of the unit `display-manager.service` points at, or `None`.
fn active_dm() -> Option<String> {
    std::fs::read_link("/etc/systemd/system/display-manager.service")
        .ok()?
        .file_name()?
        .to_str()
        .map(str::to_string)
}

/// Record greeter state: `pinned` sets or clears the pin marker, and either way
/// the seed marker is written so deploy's one-time crimson seed treats the
/// greeter as user-managed and leaves it alone.
fn mark(home: &Path, pinned: bool) {
    let pin = pin_marker(home);
    if let Some(parent) = pin.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    if pinned {
        if let Err(e) = std::fs::write(&pin, "") {
            warn(&format!(
                "couldn't write the pin marker {}: {e}",
                pin.display()
            ));
        }
    } else {
        let _ = std::fs::remove_file(&pin);
    }
    if let Err(e) = std::fs::write(seed_marker(home), "") {
        warn(&format!(
            "couldn't record greeter-seeded ({e}) — a later deploy may re-seed the crimson default"
        ));
    }
}

/// Make the greeter files user-writable so grogu can rewrite them: theme.conf
/// world-writable (grogu patches it in place), background.png user-owned (grogu
/// overwrites it) — the same perms `login.rs`'s tracking branch sets.
fn unlock(conf: &Path, bg: &Path) {
    if conf.is_file() {
        let p = conf.to_string_lossy().into_owned();
        let _ = exec("sudo", &["chmod", "666", &p]);
    }
    if bg.is_file() {
        let p = bg.to_string_lossy().into_owned();
        let user = std::env::var("USER").unwrap_or_default();
        if user.is_empty() {
            let _ = exec("sudo", &["chmod", "666", &p]);
        } else {
            let _ = exec("sudo", &["chown", &user, &p])
                .and_then(|()| exec("sudo", &["chmod", "644", &p]));
        }
    }
}

/// Lock the greeter files root-owned and read-only, so a wallpaper change can't
/// retint a pinned login. Returns whether every present file was locked.
fn lock(conf: &Path, bg: &Path) -> bool {
    let mut locked = true;
    for f in [conf, bg] {
        if f.is_file() {
            let p = f.to_string_lossy().into_owned();
            if let Err(e) = exec("sudo", &["chown", "root:root", &p])
                .and_then(|()| exec("sudo", &["chmod", "644", &p]))
            {
                warn(&format!("couldn't lock greeter file {p}: {e}"));
                locked = false;
            }
        }
    }
    locked
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parse_action_maps_variants_track_and_status() {
        assert_eq!(
            parse_action("crimson").unwrap(),
            Action::Pin("crimson".into())
        );
        assert_eq!(
            parse_action("cyber-blue").unwrap(),
            Action::Pin("cyber-blue".into())
        );
        assert_eq!(parse_action("track").unwrap(), Action::Track);
        assert_eq!(parse_action("status").unwrap(), Action::Status);
    }

    #[test]
    fn parse_action_rejects_unknown_and_names_the_choices() {
        let err = parse_action("mauve").unwrap_err().to_string();
        assert!(err.contains("crimson"), "{err}");
        assert!(err.contains("track"), "{err}");
        assert!(err.contains("status"), "{err}");
    }

    #[test]
    fn variant_wallpaper_names_the_reaper_file() {
        assert_eq!(
            variant_wallpaper("toxic-green"),
            "thanatos-reaper-toxic-green-4k.png"
        );
    }

    #[test]
    fn every_variant_maps_to_a_distinct_wallpaper() {
        let names: std::collections::HashSet<_> =
            VARIANTS.iter().map(|v| variant_wallpaper(v)).collect();
        assert_eq!(
            names.len(),
            VARIANTS.len(),
            "variant wallpapers must be distinct"
        );
    }
}
