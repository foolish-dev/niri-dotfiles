use crate::distro::Distro;
use crate::util::{command_exists, info, ok, run, warn};
use anyhow::{bail, Result};
use std::path::Path;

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
    /// systemd-boot. It does *not* auto-create loader entries for a new kernel;
    /// the initramfs exists but the menu entry must be authored. We install and
    /// then tell the user exactly what to add, rather than leave a kernel that
    /// looks installed but won't boot.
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
        BootPlan::SystemdBoot => {
            warn(&format!(
                "systemd-boot detected: {name} and its initramfs are installed, but \
                 systemd-boot does not create loader entries automatically. Copy an \
                 existing entry in <esp>/loader/entries/ and point its `linux`/`initrd` \
                 lines at {name} (vmlinuz-{name} / initramfs-{name}.img) before rebooting."
            ));
        }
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
}
