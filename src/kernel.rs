use crate::distro::{setup_cachyos_repo, Distro};
use crate::util::{command_exists, info, ok, run, sudo_write, warn};
use anyhow::{bail, Context, Result};
use std::fs;
use std::path::{Path, PathBuf};

// ── Which kernels we offer ──────────────────────────────────────────────────────

/// The kernels `dotctl kernel` will install, most-conventional first. Distro-
/// aware: the `linux-cachyos*` packages resolve only where the `[cachyos]` repo
/// is configured, so offering them on stock Arch would just hand the user
/// `error: target not found`. Every other distro arm keeps the four official
/// Arch kernels — the no-regression rule the rest of dotctl follows.
pub(crate) fn available_kernels(distro: Distro) -> Vec<&'static str> {
    let mut v = vec!["linux", "linux-lts", "linux-zen", "linux-hardened"];
    if distro == Distro::CachyOs {
        v.extend(["linux-cachyos", "linux-cachyos-lts"]);
    }
    v
}

pub(crate) fn is_valid_kernel(distro: Distro, name: &str) -> bool {
    available_kernels(distro).contains(&name)
}

/// The two pacman targets a kernel needs: the image itself and its headers.
/// The headers are not optional for this desktop — DKMS and every out-of-tree
/// module (the NVIDIA stack, VirtualBox, ZFS, …) refuse to build without the
/// matching `<kernel>-headers`. Every Arch/CachyOS kernel follows the
/// `<name>` / `<name>-headers` convention, so one rule covers them all.
pub(crate) fn kernel_packages(name: &str) -> [String; 2] {
    [name.to_string(), format!("{name}-headers")]
}

// ── Wiring the boot menu ────────────────────────────────────────────────────────

/// What installing a kernel means for the boot menu. The initramfs itself is
/// never our job — the kernel package ships an `/etc/mkinitcpio.d/<name>.preset`
/// and mkinitcpio's own pacman hook builds it on install. Only the boot-menu
/// *entry* differs by bootloader, and that is what this decides.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum BootPlan {
    /// GRUB. Its `grub.cfg` is a generated static file that nothing rewrites on
    /// a kernel install, so we re-run `grub-mkconfig` — idempotent, and the one
    /// case we can finish automatically.
    RegenGrub,
    /// systemd-boot. It does *not* auto-create loader entries for a new kernel,
    /// so we author one by *cloning* an existing, working entry — keeping its
    /// `options` cmdline (root=, rootflags, microcode initrd) verbatim and only
    /// repointing the title/kernel/initramfs at the new kernel. Where that can't
    /// be done safely we fall back to telling the user what to add.
    SystemdBoot,
    /// limine. On CachyOS (where limine is the default) a pacman hook rewrites
    /// the limine entries on kernel install, so this usually needs nothing —
    /// but we say so and ask the user to verify rather than claim it blindly.
    LimineHook,
    /// Nothing we recognise under the ESP. Install, then hand the boot wiring
    /// back to the user — a silent no-op here is how someone ends up unbootable.
    Manual,
}

/// Pure decision from "which bootloader configs exist". Precedence is chosen for
/// safety, not prevalence: these are effectively mutually exclusive on a real
/// box, but if detection is ever ambiguous we would rather run the safe,
/// idempotent GRUB regen or surface the systemd-boot "you must act" message than
/// wrongly claim limine handled it.
pub(crate) fn boot_plan(grub: bool, systemd_boot: bool, limine: bool) -> BootPlan {
    if grub {
        BootPlan::RegenGrub
    } else if systemd_boot {
        BootPlan::SystemdBoot
    } else if limine {
        BootPlan::LimineHook
    } else {
        BootPlan::Manual
    }
}

/// [`boot_plan`] over the real filesystem. The ESP is mounted at `/boot`, `/efi`
/// or `/boot/efi` depending on the install, so each bootloader is probed at all
/// three before giving up.
fn detect_boot_plan() -> BootPlan {
    let esps = ["/boot", "/efi", "/boot/efi"];
    let any = |rel: &str| esps.iter().any(|e| Path::new(e).join(rel).exists());

    let grub = Path::new("/boot/grub").is_dir() || any("grub/grub.cfg");
    let systemd_boot = any("loader/loader.conf") || any("loader/entries");
    let limine = any("limine.conf") || any("limine.cfg") || any("EFI/limine");
    boot_plan(grub, systemd_boot, limine)
}

/// Act on the plan. Only [`BootPlan::RegenGrub`] runs a command (and so can
/// fail); the rest print the precise follow-up for that bootloader.
fn wire_boot(plan: BootPlan, name: &str) -> Result<()> {
    match plan {
        BootPlan::RegenGrub => {
            info("Updating the GRUB menu (grub-mkconfig) ...");
            run("sudo", &["grub-mkconfig", "-o", "/boot/grub/grub.cfg"])?;
            ok(&format!("GRUB updated — {name} is now in the boot menu."));
        }
        BootPlan::SystemdBoot => wire_systemd_boot(name)?,
        BootPlan::LimineHook => {
            ok(&format!(
                "limine detected: its pacman hook regenerates the boot entries on kernel \
                 install, so {name} should appear automatically — verify it in the limine \
                 menu (or /boot/limine.conf) on next boot."
            ));
        }
        BootPlan::Manual => {
            warn(&format!(
                "No GRUB, systemd-boot or limine config found under /boot, /efi or \
                 /boot/efi. {name} and its initramfs are installed; add it to your \
                 bootloader by hand before rebooting."
            ));
        }
    }
    Ok(())
}

// ── systemd-boot: clone a working loader entry ──────────────────────────────────

/// Does `content` look like a standard type-#1 entry we can safely clone? It
/// must name a kernel image, a real initramfs (not just microcode), and an
/// `options` cmdline — the three lines a bootable entry can't do without. A UKI
/// entry, a stub, or a half-written file fails this and routes to the manual
/// fallback instead of becoming a broken clone.
fn entry_qualifies(content: &str) -> bool {
    let (mut linux, mut initramfs, mut options) = (false, false, false);
    for line in content.lines() {
        let Some((k, v)) = line.trim_start().split_once(char::is_whitespace) else {
            continue;
        };
        match k.to_ascii_lowercase().as_str() {
            "linux" => linux = true,
            "initrd" if v.contains("initramfs") => initramfs = true,
            "options" => options = true,
            _ => {}
        }
    }
    linux && initramfs && options
}

/// Clone a working loader entry for `kernel`. Everything is kept verbatim —
/// most importantly the `options` line (the root=/rootflags/etc. cmdline, which
/// we must never fabricate) and any microcode `initrd` — and only three things
/// are repointed: the `title` (so the menu names it), the `linux` image, and the
/// real `initramfs` initrd. The microcode initrd is untouched because it does
/// not contain "initramfs".
fn systemd_boot_entry(template: &str, kernel: &str) -> String {
    let mut out = String::new();
    for line in template.lines() {
        let trimmed = line.trim_start();
        if trimmed.is_empty() || trimmed.starts_with('#') {
            out.push_str(line);
            out.push('\n');
            continue;
        }
        let (key, value) = match trimmed.split_once(char::is_whitespace) {
            Some((k, v)) => (k, v.trim()),
            None => (trimmed, ""),
        };
        match key.to_ascii_lowercase().as_str() {
            "title" if value.is_empty() => out.push_str(&format!("title  {kernel}\n")),
            "title" => out.push_str(&format!("title  {value} ({kernel})\n")),
            "linux" => out.push_str(&format!("linux  /vmlinuz-{kernel}\n")),
            "initrd" if value.contains("initramfs") => {
                out.push_str(&format!("initrd  /initramfs-{kernel}.img\n"));
            }
            // microcode initrd, options, sort-key, version, anything else: as-is.
            _ => {
                out.push_str(line);
                out.push('\n');
            }
        }
    }
    out
}

/// The ESP directory that holds `loader/entries` — `/boot`, `/efi` or
/// `/boot/efi`, whichever a systemd-boot install put it under.
fn find_systemd_boot_esp() -> Option<PathBuf> {
    ["/boot", "/efi", "/boot/efi"]
        .iter()
        .map(PathBuf::from)
        .find(|p| p.join("loader/entries").is_dir())
}

/// Pick an existing entry in `entries` to clone, skipping the one we're about to
/// write. Prefers the stock `linux` entry and a non-`fallback` one — but any
/// entry that [`entry_qualifies`] yields a correct clone, so the preference is
/// only about a tidy title.
fn pick_template_entry(entries: &Path, kernel: &str) -> Result<Option<String>> {
    let dest = format!("{kernel}.conf");
    let mut best: Option<(i32, String)> = None;
    for ent in fs::read_dir(entries)? {
        let path = ent?.path();
        if path.extension().and_then(|e| e.to_str()) != Some("conf") {
            continue;
        }
        if path.file_name().and_then(|n| n.to_str()) == Some(dest.as_str()) {
            continue;
        }
        let Ok(content) = fs::read_to_string(&path) else {
            continue;
        };
        if !entry_qualifies(&content) {
            continue;
        }
        let mut score = 0;
        // the exact stock image, not a -zen/-lts whose name also starts "linux"
        if content.contains("/vmlinuz-linux\n") {
            score += 2;
        }
        if !content.contains("fallback") {
            score += 1;
        }
        if best.as_ref().is_none_or(|(s, _)| score > *s) {
            best = Some((score, content));
        }
    }
    Ok(best.map(|(_, c)| c))
}

/// Outcome of trying to author a systemd-boot entry, so the caller phrases the
/// one honest message for what actually happened.
enum SdOutcome {
    Created(String),
    Present(String),
    /// Couldn't do it safely; the string says why, for the manual fallback.
    Fallback(String),
}

fn try_systemd_boot_entry(kernel: &str) -> Result<SdOutcome> {
    let Some(esp) = find_systemd_boot_esp() else {
        return Ok(SdOutcome::Fallback(
            "no ESP with loader/entries under /boot, /efi or /boot/efi".into(),
        ));
    };
    // A type-#1 entry's `/vmlinuz-*` and `/initramfs-*.img` resolve against the
    // volume the entry lives on. If the freshly-installed image — or the
    // initramfs mkinitcpio's hook should have built — isn't on that volume (a
    // separate /boot that isn't the ESP, or a hook that failed while pacman
    // still exited 0), a cloned entry would point at nothing. Check both, and
    // fall back rather than write an entry that boots to a dead stop.
    if !esp.join(format!("vmlinuz-{kernel}")).exists() {
        return Ok(SdOutcome::Fallback(format!(
            "vmlinuz-{kernel} is not on the ESP ({})",
            esp.display()
        )));
    }
    if !esp.join(format!("initramfs-{kernel}.img")).exists() {
        return Ok(SdOutcome::Fallback(format!(
            "initramfs-{kernel}.img is not on the ESP ({}) — the mkinitcpio hook may not have built it",
            esp.display()
        )));
    }
    let entries = esp.join("loader/entries");
    let dest = entries.join(format!("{kernel}.conf"));
    if dest.exists() {
        return Ok(SdOutcome::Present(dest.display().to_string()));
    }
    let Some(template) = pick_template_entry(&entries, kernel)? else {
        return Ok(SdOutcome::Fallback(
            "no existing loader entry to clone".into(),
        ));
    };
    let body = systemd_boot_entry(&template, kernel);
    let dest_str = dest.to_str().context("loader entry path is not utf-8")?;
    sudo_write(dest_str, &body)?;
    Ok(SdOutcome::Created(dest.display().to_string()))
}

/// Author a loader entry for `name`, or explain why it was left to the user. The
/// new entry is an *addition* — `loader.conf`'s `default` is untouched, so the
/// box still boots its current kernel until the user picks the new one.
fn wire_systemd_boot(name: &str) -> Result<()> {
    match try_systemd_boot_entry(name)? {
        SdOutcome::Created(path) => ok(&format!(
            "systemd-boot: wrote {path}, cloned from your current entry (same cmdline). It's an \
             extra menu choice — your default kernel is unchanged; pick {name} at boot to try it."
        )),
        SdOutcome::Present(path) => ok(&format!(
            "systemd-boot: {path} already exists — left as-is."
        )),
        SdOutcome::Fallback(why) => warn(&format!(
            "systemd-boot: couldn't auto-create a loader entry ({why}). {name} and its initramfs \
             are installed; copy an existing entry in <esp>/loader/entries/ and point its \
             `linux`/`initrd` at vmlinuz-{name} / initramfs-{name}.img before rebooting."
        )),
    }
    Ok(())
}

// ── Orchestrator ────────────────────────────────────────────────────────────────

/// Install `name` (+ its headers) and wire it into the boot menu. Validates the
/// name against [`available_kernels`] first so a typo fails loudly with the list
/// rather than reaching pacman as a bad target.
pub(crate) fn install_kernel(distro: Distro, name: &str) -> Result<()> {
    if !is_valid_kernel(distro, name) {
        bail!(
            "unknown kernel `{name}`. On {} choose one of: {}",
            distro.label(),
            available_kernels(distro).join(", ")
        );
    }
    if !command_exists("pacman") {
        bail!("pacman not found — dotctl installs kernels on an Arch/CachyOS base.");
    }
    // A linux-cachyos* kernel resolves only from the [cachyos] repo. On a stock
    // Arch box set up as CachyOS the repo may not be configured yet (the
    // installer applies the kernel pick before `dotctl all` runs its own repo
    // step), so add it here first — idempotent, a no-op on a real CachyOS box.
    // Otherwise pacman would fail with "target not found".
    if name.starts_with("linux-cachyos") {
        if let Err(e) = setup_cachyos_repo() {
            warn(&format!(
                "CachyOS repo setup failed: {e} — {name} may not resolve from pacman"
            ));
        }
    }
    let pkgs = kernel_packages(name);
    info(&format!("Installing kernel {name} (+ headers) ..."));
    run(
        "sudo",
        &[
            "pacman",
            "-S",
            "--needed",
            "--noconfirm",
            &pkgs[0],
            &pkgs[1],
        ],
    )?;
    ok(&format!("{name} installed"));
    wire_boot(detect_boot_plan(), name)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cachyos_offers_its_own_kernels_on_top_of_the_arch_four() {
        let arch = available_kernels(Distro::Arch);
        assert_eq!(arch, ["linux", "linux-lts", "linux-zen", "linux-hardened"]);
        // Every Arch-family arm keeps exactly the four official kernels: a
        // linux-cachyos offered on stock Arch is `target not found`.
        for d in [Distro::Arch, Distro::ArchDerivative, Distro::Unknown] {
            assert_eq!(available_kernels(d), arch, "{d:?} must stay the Arch four");
        }
        let cachy = available_kernels(Distro::CachyOs);
        assert!(cachy.contains(&"linux-cachyos"));
        assert!(cachy.contains(&"linux-cachyos-lts"));
        // and it is a superset, not a replacement
        for k in &arch {
            assert!(cachy.contains(k), "{k} should still be offered on CachyOS");
        }
    }

    #[test]
    fn validity_tracks_the_offered_set_per_distro() {
        assert!(is_valid_kernel(Distro::Arch, "linux-zen"));
        assert!(!is_valid_kernel(Distro::Arch, "linux-cachyos"));
        assert!(is_valid_kernel(Distro::CachyOs, "linux-cachyos"));
        // not a kernel, or an injection attempt, is never valid
        assert!(!is_valid_kernel(Distro::CachyOs, "linux-zen; rm -rf /"));
        assert!(!is_valid_kernel(Distro::Arch, ""));
        assert!(!is_valid_kernel(Distro::Arch, "firefox"));
    }

    #[test]
    fn packages_are_the_kernel_and_its_headers() {
        assert_eq!(
            kernel_packages("linux-zen"),
            ["linux-zen".to_string(), "linux-zen-headers".to_string()]
        );
        assert_eq!(
            kernel_packages("linux-cachyos"),
            [
                "linux-cachyos".to_string(),
                "linux-cachyos-headers".to_string()
            ]
        );
    }

    #[test]
    fn grub_wins_and_is_the_only_automatic_plan() {
        assert_eq!(boot_plan(true, false, false), BootPlan::RegenGrub);
        // GRUB regen is safe and idempotent, so it takes precedence even if
        // another loader's files also linger.
        assert_eq!(boot_plan(true, true, true), BootPlan::RegenGrub);
    }

    #[test]
    fn systemd_boot_is_surfaced_over_limine_when_ambiguous() {
        assert_eq!(boot_plan(false, true, false), BootPlan::SystemdBoot);
        // The unsafe-to-ignore case must win over the "handled automatically"
        // one: better to tell the user to add an entry they didn't need than to
        // claim limine wired a kernel systemd-boot can't see.
        assert_eq!(boot_plan(false, true, true), BootPlan::SystemdBoot);
    }

    #[test]
    fn limine_alone_is_the_hook_plan_and_nothing_is_manual() {
        assert_eq!(boot_plan(false, false, true), BootPlan::LimineHook);
        assert_eq!(boot_plan(false, false, false), BootPlan::Manual);
    }

    // ── systemd-boot entry cloning ───────────────────────────────────────

    const STOCK_ENTRY: &str = "\
title   Arch Linux
sort-key arch
linux   /vmlinuz-linux
initrd  /amd-ucode.img
initrd  /initramfs-linux.img
options root=UUID=1111-2222 rw rootflags=subvol=@ quiet
";

    #[test]
    fn a_cloned_entry_repoints_the_kernel_but_keeps_the_cmdline_and_microcode() {
        let out = systemd_boot_entry(STOCK_ENTRY, "linux-zen");
        // repointed
        assert!(out.contains("linux  /vmlinuz-linux-zen\n"), "{out}");
        assert!(out.contains("initrd  /initramfs-linux-zen.img\n"), "{out}");
        assert!(out.contains("title  Arch Linux (linux-zen)\n"), "{out}");
        // preserved verbatim — the cmdline we must never fabricate, and the
        // microcode initrd that has no "initramfs" in it
        assert!(
            out.contains("options root=UUID=1111-2222 rw rootflags=subvol=@ quiet\n"),
            "the working cmdline must survive the clone unchanged: {out}"
        );
        assert!(out.contains("initrd  /amd-ucode.img\n"), "{out}");
        assert!(
            out.contains("sort-key arch\n"),
            "unknown keys are kept: {out}"
        );
        // the stock kernel's own image/initramfs must be gone — no bleed-through
        assert!(!out.contains("/vmlinuz-linux\n"), "{out}");
        assert!(!out.contains("/initramfs-linux.img\n"), "{out}");
    }

    #[test]
    fn only_a_complete_entry_qualifies_as_a_clone_template() {
        assert!(entry_qualifies(STOCK_ENTRY));
        // missing the real initramfs (microcode-only initrd) — not bootable, so
        // not a template
        assert!(!entry_qualifies(
            "title x\nlinux /vmlinuz-linux\ninitrd /amd-ucode.img\noptions root=UUID=1 rw\n"
        ));
        // no options line — we refuse to invent a cmdline
        assert!(!entry_qualifies(
            "title x\nlinux /vmlinuz-linux\ninitrd /initramfs-linux.img\n"
        ));
        // a UKI-style entry (efi, no linux/initrd) is not something we clone
        assert!(!entry_qualifies("title x\nefi /EFI/Linux/arch.efi\n"));
    }

    // ── pick_template_entry: which working entry we clone ────────────────
    //
    // The riskiest selection in the module: clone the wrong template and the
    // new kernel inherits a broken cmdline. It takes a real directory, so it
    // is pinned over a tempdir of loader entries rather than left to runtime.

    const ZEN_ENTRY: &str = "\
title Arch Zen
linux /vmlinuz-linux-zen
initrd /initramfs-linux-zen.img
options root=UUID=9999 rw
";

    const LTS_ENTRY: &str = "\
title Arch LTS
linux /vmlinuz-linux-lts
initrd /initramfs-linux-lts.img
options root=UUID=8888 rw
";

    fn entries_dir(files: &[(&str, &str)]) -> tempfile::TempDir {
        let dir = tempfile::TempDir::new().unwrap();
        for (name, body) in files {
            fs::write(dir.path().join(name), body).unwrap();
        }
        dir
    }

    #[test]
    fn pick_prefers_the_stock_linux_entry_over_a_variant() {
        // ZEN scores +1 (non-fallback); STOCK scores +3 (exact /vmlinuz-linux
        // plus non-fallback), so the stock entry wins regardless of read order.
        let dir = entries_dir(&[("zen.conf", ZEN_ENTRY), ("arch.conf", STOCK_ENTRY)]);
        let chosen = pick_template_entry(dir.path(), "linux-hardened")
            .unwrap()
            .expect("a qualifying template exists");
        assert!(
            chosen.contains("/vmlinuz-linux\n"),
            "the exact stock image must win: {chosen}"
        );
    }

    #[test]
    fn pick_prefers_a_non_fallback_entry() {
        // Both name the stock image (+2); only the non-fallback also gets +1.
        let fallback = STOCK_ENTRY
            .replace("Arch Linux", "Arch Linux fallback")
            .replace("initramfs-linux.img", "initramfs-linux-fallback.img");
        let dir = entries_dir(&[("fallback.conf", &fallback), ("arch.conf", STOCK_ENTRY)]);
        let chosen = pick_template_entry(dir.path(), "linux-zen")
            .unwrap()
            .expect("a qualifying template exists");
        assert!(
            !chosen.contains("fallback"),
            "a fallback entry must lose to its non-fallback twin: {chosen}"
        );
    }

    #[test]
    fn pick_never_clones_the_entry_it_is_about_to_write() {
        // The only .conf present is the dest itself — nothing else to clone, so
        // the kernel must not become a self-clone.
        let dir = entries_dir(&[("linux-zen.conf", STOCK_ENTRY)]);
        assert!(
            pick_template_entry(dir.path(), "linux-zen")
                .unwrap()
                .is_none(),
            "{dir:?}: must skip the {{kernel}}.conf it would write"
        );
    }

    #[test]
    fn pick_ignores_non_qualifying_entries_and_non_conf_files() {
        let uki = "title x\nefi /EFI/Linux/arch.efi\n"; // qualifies? no
        let dir = entries_dir(&[("uki.conf", uki), ("arch.txt", STOCK_ENTRY)]);
        assert!(
            pick_template_entry(dir.path(), "linux-zen")
                .unwrap()
                .is_none(),
            "a UKI entry and a non-.conf file leave nothing to clone"
        );
    }

    #[test]
    fn pick_accepts_any_qualifying_entry_when_the_stock_one_is_absent() {
        // An -lts entry scores 0 on the stock-image check but is still a valid,
        // bootable template, so it is used rather than routing to the fallback.
        let dir = entries_dir(&[("lts.conf", LTS_ENTRY)]);
        let chosen = pick_template_entry(dir.path(), "linux-zen")
            .unwrap()
            .expect("a qualifying template exists");
        assert!(
            chosen.contains("/vmlinuz-linux-lts"),
            "any qualifying entry is a usable template: {chosen}"
        );
    }
}
