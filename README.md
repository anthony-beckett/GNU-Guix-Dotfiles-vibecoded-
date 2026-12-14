# Functional GNU Guix system configuration

Every part of a system configuration is a function:

```
operating-system -> operating-system
```

There are no configuration modules. A **formed configuration** — the
thing you actually point Guix at, tailored to a particular system —
is a pipeline combining those functions, plus the absolute minimum
operating-system definition.

```scheme
(form
  (set-host-name %host-name)   ; "cyberia" -- a variable, per config
  (set-timezone "Australia/Adelaide")
  (use-nonguix-kernel)
  with-kde-desktop
  (with-hardened-base #:gaming? #t)
  (with-hardened-ssh
   #:authorized-keys (list (list %user-name %ajbeckett-ssh-key)))
  (add-user (make-user %user-name)))   ; "ajbeckett"
```

`form` starts from `%bare-minimum-os` (host name, bootloader, a root
file system, base services/packages/accounts — nothing else) and
applies each transform left to right.

Full documentation is in [DOCUMENTATION.md](DOCUMENTATION.md):
the design rules, the four machines, the security model, and the
FOSS / non-free tradeoff, with an honest list of what is still
unverified.

This repo lives at `~/Projects/Guix` on every machine.

## The four machines

| Machine | Formed config | Desktop | Notes |
|---|---|---|---|
| Lenovo ThinkPad T450s | `config/systems/thinkpad-t450s.scm` | MATE | Wi-Fi, LUKS + hibernate, hardened Bluetooth |
| Ryzen 3700X gaming desktop, 32 GiB DDR4 | `config/systems/ryzen-gaming.scm` | KDE Plasma, Wayland | Host `cyberia`. LUKS + zram, Steam |
| Old desktop, NVIDIA GTX 1060, Sony Trinitron CRT | `config/systems/nvidia-crt.scm` | MATE | X11 only, LUKS, no swap |
| Alienware laptop (believed r15), NVIDIA | `config/systems/alienware-r15.scm` | KDE Plasma, Wayland | Wi-Fi, LUKS + hibernate, hardened Bluetooth |

No GNOME anywhere. KDE Plasma for the powerful machines, MATE
for the other two. Every machine runs hardened SSH (key-only),
encrypted root, Podman / Distrobox / Flatpak, and the same
package set: Librewolf, Emacs, LaTeX, dev tools, Arduino tools.
Guix Home is in `config/home/` — see below.

## Layout

```
channels.scm                 guix + nonguix channels
config/                      top-level module path: (config ...)
  core.scm      %bare-minimum-os, form, apply-transforms, compose-transforms
  identity.scm  set-host-name, set-timezone, set-locale, set-keyboard-layout
  boot.scm      use-bios/efi-bootloader, set-root-file-system, add-file-system
  services.scm  add-service, add-services, remove-service
  users.scm     %ajbeckett-ssh-key, add-user, make-user
  packages.scm  add-packages, add-package, with-dev-tools,
                with-latex, with-arduino-tools
  desktop.scm   use-desktop-services, with-kde, with-mate, with-sddm,
                with-ssh, with-dhcp, with-crt-monitor,
                without-bluetooth, with-hardened-bluetooth,
                with-kde-desktop, with-mate-desktop
  security.scm  opendoas, no-sudo, hardened kernel args, hardened
                sysctl, nftables firewall, hardened SSH, LibreSSL tools
  storage.scm   with-luks-root, with-encrypted-swap,
                with-hibernate, with-zram, with-btrfs-layout
  containers.scm  with-podman (rootless Podman)
  builds.scm    build mesh: offload + publish + peer substitutes
  gpu.scm       with-rocm (AMD), with-cuda (NVIDIA)
  xlibre.scm    with-xlibre — staged, needs our xlibre channel
                (~/Projects/guix-xlibre, its own repo)
  home.scm      %bare-minimum-home, form-home, with-home-bash,
                with-home-dotfiles
  nonguix.scm   use-nonguix-kernel, use-iwlwifi-firmware-only,
                with-nvidia — NON-FREE, see DOCUMENTATION.md §6
  systems/      the four formed operating-system configs (above)
  services/     custom system-level services (none yet)
  packages/     custom package definitions (none yet)
  home/
    ajbeckett.scm   FORMED: ajbeckett's Guix Home
    services/       custom home services (none yet)
files/          dotfiles deployed as-is into $HOME
tests/
  transforms-test.scm   pipeline checks, run on Guix (see below)
```

## Writing a new transform

One field, one function, nothing else moves:

```scheme
(define (set-timezone timezone)
  (lambda (os)
    (operating-system (inherit os)
      (timezone timezone))))
```

A **profile** is several transforms composed into one, so it is
itself a single reusable function:

```scheme
(define with-kde-desktop
  (compose-transforms (use-desktop-services)
                      (remove-service gdm-service-type)
                      (with-kde)
                      (with-sddm #:display-server "wayland"
                                 #:theme "breeze")))
```

## Writing a new formed config

Copy the closest `config/systems/*.scm`, change the pipeline, done. The
file must evaluate to an `<operating-system>` — `form` already
returns one, so the file is just the `(form ...)` call. No module
header, no `(operating-system ...)` literal.

## Using it

Run from the repo root, so `-L .` puts `(config ...)` on
Guix's load path:

```sh
# Check a config builds (no changes to the machine):
guix system -L . build config/systems/ryzen-gaming.scm

# Try it in a VM first — do this before reconfiguring:
guix system -L . vm config/systems/ryzen-gaming.scm

# Apply it for real:
doas guix system -L . reconfigure config/systems/ryzen-gaming.scm

# Set up the home environment the same way:
make home
```

Before reconfiguring, change the CHANGE-ME items in that
machine's file: disk labels and LUKS UUIDs. Find the real
labels with `lsblk -f` on the target machine, and the LUKS
UUIDs with `cryptsetup luksUUID /dev/...` after creating the
volumes. Host names and the user name are variables
(`%host-name`, `%user-name`) at the top of each formed config.

## Guix Home

This repo lives at `~/Projects/Guix` on every machine.
`config/home/ajbeckett.scm` is the home environment for every
machine, built the same functional way (`form-home` over
`%bare-minimum-home`): bash managed by Guix Home, and
dotfiles from `~/Projects/Guix/files/` deployed
as-is into `$HOME` (the path is the `%dotfiles-repo`
variable in `config/home/ajbeckett.scm` — change it there if the
checkout ever moves). Drop your dotfiles in there and run
`make home`. See
DOCUMENTATION.md §11 — including §11.1, on why per-user
encrypted home directories that grow as needed are a bigger
project, not a transform.

## Tests

```sh
make check
```

That runs `tests/transforms-test.scm` under Guile on Guix. It checks
that the pipeline applies transforms in order, that `form` starts
from the bare minimum, that a composed profile is a single transform,
and that adding a service/user/package actually lands in the formed
OS, plus that the KDE/MATE profiles land correctly. It does not
build a system image — `guix system build` above does that.

## What this is not

- Not a channel, not a package set. (Guix Home *is* in here now,
  in `config/home/` — the same functional idea, one level down.)
- Not a service-manager abstraction. If a service needs Shepherd,
  that is Guix's business, expressed as an ordinary service in the
  pipeline — same as any other transform.
- The bare minimum is deliberately boring. If you find yourself
  adding a choice to `%bare-minimum-os`, that choice is a transform
  and belongs in the pipeline instead.
