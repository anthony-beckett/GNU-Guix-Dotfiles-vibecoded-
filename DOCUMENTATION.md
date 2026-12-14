# Functional GNU Guix System Configuration — Documentation

## 1. The idea, in one paragraph

Every part of a system configuration is a function:

```
operating-system -> operating-system
```

There are no configuration modules. A **formed configuration** — the
thing you actually point Guix at, tailored to a particular system —
is a pipeline combining those functions, plus the absolute minimum
operating-system definition:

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

`form` starts from `%bare-minimum-os` and applies each transform
left to right. That is the whole system. Everything else in this
repo is either a transform, a composed transform (a "profile"), or
a formed config that is just a pipeline.

## 2. Why functions, not modules

Guix's usual style is one big `(operating-system ...)` literal, or
a module that inherits from another OS and overrides fields. That
works for one machine and gets painful at four: the shared parts
are copied, the differences are buried, and you cannot test a
piece without building a whole system.

Functions fix the specific pains:

- **Reuse.** `with-kde-desktop` is one value, used by two machines.
  Change it once, both change.
- **Order is explicit.** The pipeline lists, in order, what happens
  to the machine. There is no hidden inheritance chain to trace.
- **Testable in isolation.** Give a transform an OS, check the OS
  that comes back. `tests/transforms-test.scm` does exactly that —
  no system image, no VM, just the combinators.
- **No main config.** There is no "the" config that the others
  inherit from. The bare minimum is deliberately boring, and every
  real choice is a transform in a pipeline. If you find yourself
  adding a choice to `%bare-minimum-os`, that choice is a transform
  and belongs in the pipeline instead.

### 2.1 The rules

1. A transform takes an operating-system and returns an
   operating-system. Nothing else. No side effects, no files
   written, no Guix commands run.
2. A transform changes as little as possible — ideally one field.
   `set-host-name` changes the host name; it does not also add
   packages.
3. A profile is a composed transform, not a module. It is built
   with `compose-transforms` from small transforms, so it is
   itself a single function you can drop into any pipeline.
4. A formed config is a pipeline, not a module. The file must
   evaluate to an `<operating-system>` — `form` already returns
   one, so the file is just the `(form ...)` call.
5. Non-free code lives in exactly one module,
   `(config nonguix)`, and is imported only by configs
   that need it. A FOSS-only machine never loads it. (XLibre
   is the same shape, one module removed: it lives in
   `(config xlibre)` and comes from Anthony's own
   xlibre channel, a separate repo -- see §7.2 and §13.1.)

## 3. Layout

```
channels.scm                 guix + nonguix channels (nonguix only)
config/                      top-level module path: (config ...)
  core.scm                   %bare-minimum-os, form, apply-transforms,
                             compose-transforms
  identity.scm               set-host-name, set-timezone, set-locale,
                             set-keyboard-layout
  boot.scm                   use-bios/efi-bootloader, set-root-file-system,
                             add-file-system
  services.scm               add-service, add-services, remove-service
  users.scm                  %ajbeckett-ssh-key, add-user, make-user
  packages.scm               add-packages, add-package, with-dev-tools,
                             with-latex, with-arduino-tools
  desktop.scm                use-desktop-services, with-kde, with-mate,
                             with-sddm, with-ssh, with-dhcp,
                             with-crt-monitor, without-bluetooth,
                             with-hardened-bluetooth,
                             with-kde-desktop, with-mate-desktop
  security.scm               opendoas, no-sudo, hardened kernel args,
                             hardened sysctl, nftables firewall,
                             hardened SSH, LibreSSL tools,
                             with-hardened-base
  storage.scm                with-luks-root, with-encrypted-swap,
                             with-hibernate, with-zram
  containers.scm             with-podman (rootless Podman)
  builds.scm                 build mesh: offload + publish + peers
  gpu.scm                    with-rocm (AMD), with-cuda (NVIDIA)
  xlibre.scm                 with-xlibre — needs our xlibre channel
                             (separate repo), see §7.2 and §13.1
  home.scm                   %bare-minimum-home, form-home,
                             add-home-packages, with-home-bash,
                             with-home-dotfiles
  nonguix.scm                use-nonguix-kernel, use-iwlwifi-firmware-only,
                             with-nvidia, with-steam — NON-FREE, see §6
  systems/
    thinkpad-t450s.scm       FORMED: ThinkPad T450s, MATE
    ryzen-gaming.scm         FORMED: cyberia (Ryzen 3700X gaming), KDE
    nvidia-crt.scm           FORMED: old NVIDIA desktop + CRT, MATE
    alienware-r15.scm        FORMED: Alienware laptop, KDE, NVIDIA
  services/                  custom system-level services (none yet)
  packages/                  custom package definitions (none yet)
  home/
    ajbeckett.scm            FORMED: ajbeckett's Guix Home
    services/                custom home services (none yet)
files/                       dotfiles deployed as-is into $HOME
tests/
  transforms-test.scm        pipeline checks (make check)
Makefile                     check / build / vm / home targets
README.md                    quick start
DOCUMENTATION.md             this file
```

## 4. The four machines

| Machine | Formed config | Desktop | Kernel | Graphics | Notes |
|---|---|---|---|---|---|
| Lenovo ThinkPad T450s | `config/systems/thinkpad-t450s.scm` | MATE | linux-libre | Intel HD 5500 | Laptop, light. Wi-Fi on, LUKS + hibernate, see §4.1 |
| Ryzen 3700X desktop, 32 GiB DDR4 CL17 @ 3600 MHz | `config/systems/ryzen-gaming.scm` | KDE Plasma, Wayland | nonguix `linux` | Radeon | Gaming PC, host `cyberia`. No Wi-Fi, no Bluetooth. LUKS + zram |
| Old desktop, NVIDIA GTX 1060 | `config/systems/nvidia-crt.scm` | MATE | nonguix `linux` | NVIDIA proprietary, nvda-580 | Sony Trinitron CRT, X11 only. No Wi-Fi, no Bluetooth. LUKS, no swap |
| Alienware laptop (believed r15) | `config/systems/alienware-r15.scm` | KDE Plasma, Wayland | nonguix `linux` | NVIDIA proprietary, nvda-580 | Same driver branch as the GTX 1060 desktop. Wi-Fi on, LUKS + hibernate |

All four share: Adelaide timezone, `en_AU.utf8`, `us` keyboard,
user `ajbeckett`, the hardened security base (§5), hardened SSH
on every machine (§5.4), encrypted root on btrfs subvolumes
(§8), rootless Podman / Distrobox / Flatpak (§9), and the same
package set — Librewolf, Emacs, LaTeX, dev tools, Arduino
tools (§10). All four differ only in the pipeline — that is
the point.

Host names and the user name are variables in each formed
config (`%host-name`, `%user-name` at the top of the file),
never hardcoded in the pipeline itself. The Ryzen machine is
`cyberia`; the other three keep their descriptive names until
Anthony sets them himself.

### 4.1 ThinkPad T450s — MATE, linux-libre, Wi-Fi on

The T450s is a 2015 laptop: Intel graphics, Intel Wi-Fi, and not
much RAM to waste on a heavy desktop. MATE fits it. It runs the
default linux-libre kernel, which is the FOSS position — except
for Wi-Fi.

Wi-Fi is wanted on this laptop, so it is enabled:
`(use-iwlwifi-firmware-only)` adds only the iwlwifi firmware —
not the whole linux-firmware set, and not the non-free kernel.
That needs the nonguix channel (channels.scm). If you ever want
this laptop fully FOSS again, delete that one line and use
Ethernet, or a USB Wi-Fi adapter with free firmware (ath9k-based
adapters are the usual choice).

SSH is on here too, hardened and key-only (§5.4) — every
machine in this project runs it. Bluetooth is on as well,
hardened as far as BlueZ allows (§7.1). Swap is encrypted
and hibernation is enabled (§8). XLibre is staged, not live
(§7.2).

### 4.2 Ryzen gaming desktop — KDE Plasma, Radeon, gaming

Ryzen 7 3700X, 32 GiB DDR4 CL17 @ 3600 MHz, Radeon GPU. This is
the powerful desktop, and the gaming PC, so it gets KDE Plasma —
the heavy desktop, on the machine that can carry it.

The Radeon GPU needs amdgpu firmware, so this machine uses the
nonguix channel and the standard (non-libre) Linux kernel
(`use-nonguix-kernel`: kernel `linux`, `microcode-initrd`,
`linux-firmware`). There is no FOSS way to get 3D acceleration
out of this GPU on Guix; see §6.

Steam is included, via `(with-steam)` from
`(config nonguix)`. Steam is non-free, and in nonguix it
runs in a Guix container: games install under
`~/.local/share/guix-sandbox-home`, and an extra drive for a
Steam library can be shared in with
`GUIX_SANDBOX_EXTRA_SHARES=/some/other/drive`. It pulls in a
large non-free closure — that is accepted here, on this machine
only. Alongside it, the FOSS gaming tools `gamemode`,
`vulkan-tools`, and `mesa-utils` are installed globally.

Security on this machine uses the gaming sysctl set
(`#:gaming? #t`): identical to the hardened set except
`kernel.io_uring_disabled` is left out, because games, Wine and
Proton use io_uring. Everything else in the hardened base is
the same as on the other machines.

Plasma 6 defaults to Wayland, and this config follows it:
SDDM runs with `display-server "wayland"` (the KDE profile in
`(config desktop)`), like the Alienware. That path is
unverified on this GPU until the VM / first-boot test — if the
login screen is blank or the session unstable, X11 is the
fallback (§16).

No Wi-Fi and no Bluetooth on this desktop. No Wi-Fi firmware
transform is applied and there is no Wi-Fi hardware here, and
Bluetooth is removed explicitly with `(without-bluetooth)` —
`%desktop-services` does not include it (verified in Guix
master `gnu/services/desktop.scm`, 2026-12-14), so the removal
is a guard, not a necessity (§7.1).
NetworkManager stays, for wired Ethernet. Root is encrypted
(§8); swap is 16G zram (§8.3) — zram beats zswap here, no disk
swap device needed, and there is no hibernation to support.
SSH is on, hardened and key-only (§5.4).

### 4.3 Old NVIDIA desktop + CRT — MATE, X11, a real modeline

GTX 1060 (Pascal), MATE, and a CRT monitor. The weakest machine,
and the most awkward, so it gets the lightest desktop and the
most explicit display config.

- **Driver:** proprietary NVIDIA, branch nvda-580, via
  `(with-nvidia #:configure-xorg? sddm-service-type)` at the
  end of the pipeline. The flag is not optional decoration:
  nonguix defaults `#:configure-xorg?` to `#f`, which leaves
  an Xorg display manager (this machine's SDDM) with no NVIDIA
  module at all — and it was missing until 2026-12-12, as was the
  ordering: `(with-nvidia)` used to run before the desktop
  profile, whose `(use-desktop-services)` replaces the service
  list wholesale and would have discarded the NVIDIA setup.
  The Alienware had the same ordering bug (its Wayland setup
  needs no Xorg flag) and is fixed the same way. nvda-580
  still supports Pascal. If a future
  driver drops Pascal, the fallback is the nvda-470 legacy
  branch — and that is a real tradeoff, not a free fix: a legacy
  branch gets no new features and, eventually, no security
  updates.
- **Display:** X11 only. A CRT cannot do Wayland. MATE is X11
  anyway, which is part of why it is the right desktop here.
- **Modeline:** `(with-crt-monitor)` sets 1024x768 @ 85 Hz with
  conservative sync ranges (HorizSync 30–95 kHz, VertRefresh
  50–160 Hz). That is a **starting point, not a measured value**
  for your tube. Check your monitor's manual for its real ranges
  and preferred resolution and adjust the modeline before
  trusting it on real hardware. Wrong sync ranges can stop X
  starting, and guessing at them on a very old tube is not
  something to do casually.
- **No Wi-Fi, no Bluetooth:** same as the gaming desktop —
  no Wi-Fi firmware transform, no Wi-Fi hardware, Bluetooth
  removed with `(without-bluetooth)`. NetworkManager stays for
  wired Ethernet.
- **No swap, no zram:** the CPU is too weak for compression to
  be a win, and this desktop's swap needs do not matter enough
  to spend a disk partition on. Root is encrypted (§8); SSH is
  on, hardened and key-only (§5.4). XLibre is staged, not live
  (§7.2).

### 4.4 Alienware laptop (believed r15) — KDE Plasma, NVIDIA

KDE Plasma on the second powerful machine, with the same NVIDIA
driver branch as the GTX 1060 desktop, per Anthony. The model is
recorded as "believed r15" because it is not confirmed — if
`lspci` on the machine shows a different GPU, check which driver
branch supports it and adjust `(with-nvidia)` accordingly; do
not assume the GTX 1060 branch is right for a different card.

Same non-free position as the other NVIDIA machine: nonguix
kernel, firmware, and proprietary driver. Wi-Fi is on here too:
the full `linux-firmware` set from `use-nonguix-kernel` already
includes the laptop's Wi-Fi firmware, and NetworkManager in
`%desktop-services` manages it — no extra transform was needed.
SSH is on, hardened and key-only (§5.4). Bluetooth is on,
hardened as far as BlueZ allows (§7.1). Swap is encrypted and
hibernation is enabled (§8).

## 5. Security

Two tiers (2026-12-14). **Dev** machines (ThinkPad, CRT
desktop): as secure as is reasonable without sacrificing
usability. **Gaming** machines (Ryzen, Alienware): secure
enough, performance first. `(with-hardened-base #:tier
'dev|'gaming)`; today the tier changes only the sysctl set
(io_uring allowed on gaming). Firewall, Fail2Ban, key-only
SSH, OpenDoas, LibreSSL tools are identical on both —
a tier that dropped them would be a hole with a name.

Pentest-driven additions (2026-12-14, from scanning the
running Tumbleweed install and the router): SSH key-only
was already here; **Fail2Ban** sshd jail added
(`(with-fail2ban)`, Manual "Fail2Ban service": 5 failures
/ 10 min → 1 h ban, LAN exempt); **firewall drop logging**
(rate-limited `nft-drop:` kernel log) so scans are visible
afterwards; publish port LAN-only (above). Router side,
not config: remote admin off, UPnP off, WPS off.

Goal: good security without sacrificing too much performance.
Every measure below is small, cheap, and reversible. There is no
custom kernel and no lockdown that breaks ordinary use. The
baseline is one function, `with-hardened-base`, applied to every
machine; the gaming PC passes `#:gaming? #t` for the sysctl set
only.

### 5.1 What the baseline does

| Measure | Mechanism | Cost |
|---|---|---|
| OpenDoas instead of sudo | Our own `with-opendoas` (no opendoas service exists in Guix 1.5.0): `/etc/doas.conf` via `etc-service-type`, setuid `doas` privileged program, rule `permit :wheel`, password required, no nopass rules | None. doas is ~400 lines; sudo is ~200,000 |
| sudo disabled | `without-sudo` removes sudo/sudoedit from setuid privileged programs, so sudo cannot run | None |
| Hardened kernel args | `slab_nomerge`, `randomize_kstack_offset=on`, `page_alloc.shuffle=1`, `init_on_alloc=1`, `init_on_free=1`, `vsyscall=none`, on top of `%default-kernel-arguments` | `init_on_alloc=1` is the only one with a measurable cost, and it is small |
| Hardened sysctl | dmesg/kptr restriction, Yama ptrace scope 1, unprivileged BPF disabled, BPF JIT hardening, io_uring disabled (non-gaming only), reverse-path filtering, TCP syncookies, no IP forwarding, protected hardlinks/symlinks, `fs.suid_dumpable=0`, `perf_event_paranoid=3` | Negligible, except where noted |
| Firewall | nftables, default-deny inbound; loopback, established/related, ICMP allowed; SSH (22) the only inbound port | None |
| Hardened SSH | Key-only: no password authentication, no root login at all, no empty passwords, no X11/agent/TCP forwarding | None, but you must have a key set up first |
| LibreSSL tools | git, curl, wget rebuilt against LibreSSL; `libressl` package in the profile | Rebuilds of three tools, once |

### 5.2 OpenDoas

`doas` is OpenBSD's minimal replacement for sudo: same job,
a fraction of the code, and a config file you can read in full.
The rule in this project is the whole policy:

```
permit :wheel
```

Members of `wheel` may run anything, with a password. Nothing
else. There are deliberately no `nopass` rules anywhere — not
even for `halt` / `reboot`.

**No official service.** The Guix 1.5.0 manual contains no
opendoas service at all — zero matches for "doas" (checked
2026-12-13; an earlier version of this document wrongly claimed
one existed in `(gnu services admin)`). So `with-opendoas` is
ours, built from documented pieces: `/etc/doas.conf` via
`etc-service-type`, the `opendoas` package in the profile, and
a setuid `privileged-program` for the doas binary. The binary
path `/bin/doas` is conventional but unverified against the
package; check `which doas` after the first reconfigure. If a
future Guix ships an official service, prefer it.

**sudo is not fully gone.** `without-sudo` removes sudo from
the setuid programs, so it cannot run, but Guix still puts the
`sudo` package in `%base-packages`. Removing it from the profile
too means rebuilding the package list from
`(delq sudo %base-packages)` instead of `%base-packages` — a
bigger change, deliberately not done here. If that bothers you,
that is the next step, and it belongs in `core.scm` where the
package list is defined.

### 5.3 LibreSSL — honestly, per-package only

LibreSSL is preferred over OpenSSL, but a system-wide replacement
is not feasible on Guix, and this project does not pretend
otherwise:

- OpenSSL is deep in Guix's own graph. `guix-daemon`, curl, and
  half the system link it.
- LibreSSL lacks some OpenSSL 3 APIs. A global rewrite would
  rebuild the world and break packages that need those APIs.
- The Guix manual's own example for this is
  `package-input-rewriting`, applied to **one package at a time**
  — and that is what this project does.

`libressl-instead-of-openssl` is that rewriting procedure, and
`with-libressl-tools` applies it to git, curl, and wget — the
user-facing tools where the TLS library is your choice, not the
system's. If a tool fails to build against LibreSSL, drop it
from that list; do not escalate to a global rewrite to "fix" it.

Do not also add the stock git, curl, or wget to a formed
config: the profile would then hold two variants of the same
package, and Guix reports that as a profile-collision error
("profile contains conflicting entries"). The formed configs
therefore list no stock git — git is already there, LibreSSL-built.
One stock copy needed no adding to be a problem: `%base-packages`
already contains wget (Guix's `gnu/system.scm`,
`%base-packages-networking`, verified 2026-12-13), so
`with-libressl-tools` now filters stock git/curl/wget out of the
existing package list before adding the LibreSSL-built ones,
instead of merely appending them. A test asserts exactly one of
each tool survives the transform.

### 5.4 SSH

SSH is on every machine, hardened and key-only: no password
authentication, no root login with a password, no empty
passwords, no X11 forwarding. The public key lives in the
repo, in `(config users)` as `%ajbeckett-ssh-key`, and
each formed config wires it into the SSH service with
`(with-hardened-ssh #:authorized-keys (list (list
%user-name %ajbeckett-ssh-key)))` — authorized keys belong
to `openssh-configuration`, not to the user account (Guix's
`user-account` record has no such field; that was a bug here
until 2026-12-13). A public key is meant to be shared, so
keeping it in the repo is fine — the private key never goes
anywhere near this project. With password authentication off
there is no fallback login, so the key must be in place before
the first reconfigure that enables SSH — and it is, on all
four machines. The firewall allows inbound SSH on all four
for the same reason.

### 5.5 What this does not do

- **No automatic updates.** Guix does not reconfigure itself.
  `guix pull && guix system reconfigure` is the update, and it
  is yours to run. There is an `unattended-upgrade-service-type`
  in Guix if you want it; it is not enabled here, because an
  unattended reconfigure on a gaming / laptop machine is a
  decision, not a default.
  (Full-disk encryption is no longer in this list — every
  machine is encrypted now, see §8.)
- **No kernel lockdown / module signing.** Deliberately not.
  It would break the out-of-tree NVIDIA driver, which two of
  these machines need.
- **No disabling of unprivileged user namespaces.** That would
  break Guix's unprivileged daemon.

## 6. The FOSS / non-free tradeoff

FOSS as much as possible is the goal. It is not achievable in
full on this hardware, and this document says so plainly rather
than hiding the non-free parts.

| Machine | Non-free parts | Why | Alternative |
|---|---|---|---|
| ThinkPad T450s | iwlwifi firmware only | linux-libre, Intel graphics; Wi-Fi wanted on this laptop | Fully FOSS would mean no Wi-Fi (§4.1) |
| Ryzen gaming | Linux kernel, linux-firmware, microcode, Steam | Radeon GPU needs amdgpu firmware; CPU microcode; Steam is wanted on this machine | No 3D acceleration on linux-libre; no Steam at all |
| NVIDIA CRT desktop | Linux kernel, linux-firmware, microcode, NVIDIA driver nvda-580 | GTX 1060 needs the proprietary driver | Nouveau (free) — slower, no CUDA, worse on a 1060 for games |
| Alienware r15 | Linux kernel, linux-firmware, microcode, NVIDIA driver nvda-580 | NVIDIA GPU + laptop Wi-Fi | Same as above |

The mechanism is kept separate on purpose: everything non-free
comes from the nonguix channel, introduced in exactly one file
(`channels.scm`), and used through exactly one module
(`(config nonguix)`). A FOSS-only machine never loads
that module. nonguix is unofficial, has no security team of its
own, and its substitutes come from `substitutes.nonguix.org` —
that is part of the tradeoff, not a footnote to skip.

XLibre is a second, separate case of the same shape — not in
Guix at all, used through exactly one module
(`(config xlibre)`) — but with a different ending:
rather than trusting a third-party channel that could not be
verified, Anthony packages it himself. XLibre is free
software, so our own channel (`~/Projects/guix-xlibre`, its
own repo) inherits Guix's `xorg-server` definition and swaps
the source. It is staged, not live — see §7.2 — because the
packages have not been built on Guix yet, not because the
source is untrusted.

If you later replace a machine with FOSS-friendly hardware
(Radeon with free firmware does not exist; an Intel / AMD
integrated-graphics machine, or a USB Wi-Fi adapter with free
firmware), the change is one transform: drop
`(use-nonguix-kernel)` / `(with-nvidia)` from that machine's
pipeline. Nothing else in the config needs to move.

## 7. Desktops: KDE Plasma for the powerful, MATE for the rest

- **KDE Plasma** — Ryzen gaming desktop, Alienware laptop. The
  heavy desktop, on the machines that can carry it. Plasma 6
  runs on Wayland here, under SDDM (`display-server "wayland"`
  in `with-sddm`). X applications under a Wayland session run
  through XWayland — there is no X server to replace with
  XLibre on these machines. XLibre is for the MATE machines.
- **MATE** — ThinkPad T450s, old NVIDIA desktop. Light, X11,
  and a good fit for a 2015 laptop and an old desktop.
- **No GNOME.** There is no GNOME anywhere in this project, on
  purpose. The earlier skeleton's GNOME example
  (`config/systems/desktop.scm`) has been deleted, not kept as an
  alternative.

SDDM is the login manager on **every** machine (Anthony,
2026-12-12): Wayland greeter with the Breeze theme on the KDE
machines, X11 greeter with the maldives theme (one of SDDM's
own, so no KDE theme files needed) on the MATE machines. The
sddm package is set explicitly to the Qt6 build everywhere
(§16). `%desktop-services` ships GDM, so both desktop
profiles remove it (`remove-service gdm-service-type`) and add
SDDM explicitly — `with-kde-desktop` and `with-mate-desktop`
each do that as one composed transform. One login manager
everywhere also sidesteps nonguix's warning about GDM with the
proprietary NVIDIA driver on the CRT desktop, and
`sddm-configuration` carries an `xorg-configuration` field, so
the X transforms (`with-crt-monitor`, `with-xlibre`) compose
on it exactly as they would have on GDM's.

### 7.1 Bluetooth: on the laptops, hardened; off the desktops

Bluetooth is wanted on the laptops, "regrettably, but secured
as much as possible" — so it is not just left on. The laptops
apply `(with-hardened-bluetooth)`, which removes any BlueZ
service the desktop profile brought and adds a hardened one
(remove-then-add, because `%desktop-services` does not include
Bluetooth — verified in Guix master `gnu/services/desktop.scm`,
2026-12-14 — and a `modify-services` clause for an absent
service would silently do nothing):

- the adapter is **not** powered on at boot (`auto-enable? #f`)
  — turn it on only when you are about to pair something;
- `discoverable-timeout 0` and `pairable-timeout 0` — the
  machine never sits discoverable or pairable on its own;
- `always-pairable? #f` — pairing only with an agent running;
- `privacy 'network/on` — only accept advertising from peers
  using private addresses.

The user also needs the `lp` group to reach BlueZ over D-Bus;
the laptop formed configs add it to the user's supplementary
groups. The desktops apply `(without-bluetooth)` as a guard;
since `%desktop-services` does not include Bluetooth, nothing
adds it there in the first place.

### 7.2 XLibre: our own channel, staged until it builds

When you do use X — the MATE machines, which are X11 — the X
server should be XLibre, not Xorg. XLibre is not in Guix, so
Anthony packages it himself: a separate channel repo,
`~/Projects/guix-xlibre`, with two packages in its
`(xlibre)` module — `xlibre-server` (25.1.12) and
`xlibre-input-libinput` (25.0.1) — each inheriting Guix's
own `xorg-server` / `xf86-input-libinput` definition and
replacing only the source (and, for the driver, the server
it compiles against). No dependencies beyond Guix itself.

Why not a third-party channel: the `guix-xlibre` channel
could not be verified — its site served an expired
certificate when checked (2026-12-10/11), and it publishes
no channel introduction, so `guix pull` would have no trust
anchor to authenticate against even with a working site. The
`securityops` channel ships XLibre with a verifiable
introduction, but it is a whole personal channel (curated
apps, a pinned Guix, a nonguix dependency) to pull in for
one X server, with unconfirmed compatibility. XLibre itself
is free software, so packaging it ourselves was the honest
route — and now the trust anchor is Anthony's own signing
key, whenever he hosts the repo and adds an introduction.
The channel README walks through both the local `file://`
use and the hosted, signed setup.

The driver rule matters here: XLibre's module ABIs differ
from Xorg's, and upstream is blunt that drivers must be
recompiled against XLibre or the server can crash. So
`(with-xlibre)` does not just swap the server package in
SDDM's `xorg-configuration` — it also replaces Guix's default
module set (`%default-xorg-modules`: vesa, fbdev, nouveau,
ati, libinput, and friends, all built for the Xorg ABI) with
`xlibre-input-libinput` from our channel. The modesetting
driver is built into the server, so the ThinkPad's Intel GPU
needs no separate video driver. Modules outside Guix's
default set are kept — in particular the proprietary NVIDIA
module nonguix adds on the CRT desktop, which XLibre
supports (NVIDIA v570 and newer, so the 580 branch) without
`IgnoreABI` since 25.0.0.16. Legacy NVIDIA branches would
need a build option this channel does not enable; neither
MATE machine needs them.

What is ready: the channel repo, `(config xlibre)`
defining `(with-xlibre)`, and `channels.scm` carrying our
channel entry, commented out. What is not done: the packages
have never been built — there is no Guix on the machine they
were written on. The source hashes are real (the server
tarball's SHA-256 cross-checked against the FreeBSD port of
the same release; the driver hash computed from its tarball
with no independent cross-check). To switch it on: make sure the
channel checkout is a Git repo with at least one commit
(`guix pull` clones it; as delivered it was not yet a repo),
uncomment the channel in `channels.scm` (adjusting the
`file://` path), run `guix pull`, `guix build xlibre-server
xlibre-input-libinput`, fix whatever the inherited build
flags trip over, test a MATE config in a VM, then add
`(config xlibre)` to the MATE formed configs' imports
and uncomment their `(with-xlibre)` lines. Until then the
MATE machines run stock Xorg. That is a deliberate, visible
staging — not a silent fallback.

CRT burn-in (CRT desktop, dev-only): phosphor wear from a
static bright image is permanent; blanking beats animation.
`(with-crt-burn-in-protection)` sets Xorg ServerFlags
BlankTime 5 min, DPMS standby/suspend/off by 10 min
(same `set-xorg-configuration` extension route as the
modeline), `consoleblank=` for the TTY, and xscreensaver
(blank mode) as visible proof the idle path works. Verify
on the tube: `xset q`, and `xset dpms force off` must
visibly blank it. Moderate brightness/contrast is real
prevention; panel autohide (per-user, Guix Home) stops a
panel stripe. No software undoes existing wear.

## 8. Storage: encryption, swap, hibernation, zram

### 8.1 Encryption: LUKS everywhere

Every machine's root file system lives in a LUKS volume
(`(with-luks-root)` in `(config storage)`). The EFI
partition stays unencrypted, as it must — GRUB needs to read
it before anything is unlocked.

The disk setup is Anthony's to fill in: the LUKS partition's
UUID goes in the transform's `#:source`, from
`cryptsetup luksUUID /dev/...` on the real disk. The files
carry obviously-fake placeholder UUIDs (all zeroes for root,
all ones for swap) so a config that still has them fails
loudly instead of silently encrypting the wrong disk. The
label in `(set-root-file-system ...)` is the file system
*inside* the LUKS volume; the LUKS partition itself is found
by UUID. `(with-luks-root)` must come after
`(set-root-file-system ...)` in the pipeline — it replaces
the `/` entry's device with `/dev/mapper/cryptroot`.

### 8.2 Swap and hibernation: laptops only

The laptops get encrypted swap (`(with-encrypted-swap)`, a
second LUKS volume mapped to `/dev/mapper/cryptswap`) plus
`(with-hibernate)`, which adds the kernel `resume=` argument
pointing at it. Swap must be at least as large as RAM — the
Guix manual notes hibernation uses at most half the RAM in
the configured swap space, so size generously.

Resume from an encrypted swap is the fiddliest part of this
whole project: the initrd must unlock the swap volume before
the kernel can resume from it. Test it on the real laptop
(suspend to disk, reboot, check it comes back) before relying
on it. Zram cannot hibernate — it is RAM, not disk — which is
why the laptops get disk swap and not zram.

### 8.3 Zram: Ryzen only

The Ryzen desktop gets 16G of zram (half its 32 GiB of RAM),
zstd compression, via `(with-zram)` — Guix's
`zram-device-service-type`. Zram beats zswap here: it needs
no disk swap device at all, and this machine has RAM to spare.
There is no hibernation on a desktop that does not need it,
and zram could not hibernate anyway.

The CRT desktop gets neither zram nor zswap nor disk swap:
its CPU is too weak for compression to be a win, and its swap
needs do not matter enough to spend a disk partition on.

### 8.4 Btrfs: root in subvolumes, /gnu on its own

Root is btrfs on every machine, on the LUKS volume, in a
flat openSUSE-style layout (`(with-btrfs-layout)` in
`(config storage)`):

```
top level (btrfs pool, labelled "guix-root", on /dev/mapper/cryptroot)
├── @          -> /              the system itself
├── @gnu       -> /gnu           the store, and everything under it
├── @home      -> /home
├── @var       -> /var           logs, spool, daemon state
└── @snapshots -> /.snapshots    where snapshots of @ live
```

All of them mount with `compress=zstd` in options and
`no-atime` in flags (the manual puts file-system-independent
mount options in flags, not options). The reasons:

- **/gnu is its own subvolume** because the store is huge
  and churns on every pull and reconfigure. Inside `@`, every
  snapshot of the system would drag the store along, and
  rolling the system back would drag the store back too.
  Separate, it is untouched by snapshots of `@` — and Guix's
  own generations are the rollback mechanism anyway, so the
  snapshots are a safety net, not the plan.
- **/var is its own subvolume** because logs and daemon state
  change constantly; keeping them out of `@` keeps snapshots
  of the system small and clean.
- **@snapshots** is where snapshots of `@` go, so they live
  somewhere that is not itself snapshotted.

The subvolumes must exist before the first reconfigure —
Guix will not create them. At install time, after unlocking
and formatting (`mkfs.btrfs -L guix-root
/dev/mapper/cryptroot`):

```
mount /dev/mapper/cryptroot /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@gnu
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@var
btrfs subvolume create /mnt/@snapshots
umount /mnt
```

The btrfs top level is not mounted anywhere in normal use.
To take a snapshot, mount it on demand and snapshot `@`
into `@snapshots`:

```
mount -o subvol=/ /dev/mapper/cryptroot /mnt/btrfs
btrfs subvolume snapshot /mnt/btrfs/@ /mnt/btrfs/@snapshots/@-2026-12-10
```

One bootloader detail, from the Guix manual: GRUB only
mounts a btrfs partition at its top level during early boot,
so it needs to know which subvolume the store lives on. Guix
extracts that from the operating-system configuration itself
(the file-system entry for `/gnu`) and prepends it to the
kernel and initrd paths in `grub.cfg`. That is documented
behaviour, not a hope — but booting from a subvolume layout
is still on the unverified list (§16) until a VM build has
actually booted it.

## 9. Containers: Podman, Distrobox, Flatpak

Every machine gets rootless Podman (`(with-podman)` in
`(config containers)`), following the Guix manual:
subordinate UIDs/GIDs for `ajbeckett`, plus the iptables
service Podman needs to share container ports. The user also
needs the `cgroup` supplementary group, which
`(config users)` adds by default. Rootless Podman
needs unprivileged user namespaces — this project
deliberately does not disable them (§5.5), partly because
disabling them would break the Guix daemon itself.

Distrobox and Flatpak are packages, not services, so they
are in the formed configs' package lists — Distrobox runs on
top of Podman, so it needs `(with-podman)` in the same
config. Flatpak still needs its remote, once, after first
login:

```
flatpak remote-add --user --if-not-exists flathub \
  https://dl.flathub.org/repo/flathub.flatpakrepo
```

There is no `flatpak-service-type` in Guix; the package plus
the D-Bus service `%desktop-services` already provides is
the whole setup.

## 10. Packages: the software-engineer set

One package set on all four machines, as three transforms
in `(config packages)` plus the per-config list:

- **Browser:** Librewolf, not Firefox — Guix 1.5 ships
  Librewolf 140, and it is the one Anthony asked for.
- **Dev tools** (`(with-dev-tools)`): a C toolchain
  (`gcc-toolchain`, `make`, `gdb`, `pkg-config`), Python,
  Guile.
- **LaTeX** (`(with-latex)`): the modular TeX Live — the
  basic scheme plus the recommended LaTeX and font
  collections and `rubber`. Not the monolithic `texlive`
  package, which is 4+ GiB. If a document fails on a missing
  `.sty`, add the matching `texlive-*` package (`guix search
  texlive <name>`) rather than switching to the monolith.
- **Arduino** (`(with-arduino-tools)`): the AVR
  cross-compiler (`gcc-cross-avr-toolchain`) and `avrdude`
  for flashing. The Arduino IDE itself is **not** in Guix's
  own channel, and neither is `arduino-cli` — if you want
  either, run it in a Distrobox container, or add a
  third-party channel that ships it. Serial-port access
  needs the `dialout` group, which the user gets by default.
- **Emacs**. `nss-certs` is already in `%base-packages`,
  so it is deliberately not added again: a second copy via
  `specification->package` can pick a different version and
  clash with the base one, breaking certificates (Guix
  bug #70926). Git, curl, and wget come
  LibreSSL-built from the hardened base (§5.3) — never add
  the stock ones, or the profile collides.

## 11. Guix Home: dotfiles, functional too

The home environment is the same functional idea one level
down: pipelines of `home-environment -> home-environment`
functions, in `(config home)`, formed with
`(form-home ...)`. Same rules — one transform changes as
little as possible, profiles are composed transforms, a
formed home is a pipeline plus the bare minimum
(`%bare-minimum-home`).

This repo — the dotfiles — lives at `~/Projects/Guix` on
every machine (Anthony, 2026-12-13); the formed home holds
that as the `%dotfiles-repo` variable and passes the
dotfiles directory as an absolute path under it, so
`guix home` does not depend on the working directory.

`config/home/ajbeckett.scm` is the formed home for every machine:
bash managed by Guix Home (so its scripts get sourced
properly — managing the shell anywhere else is how you end
up sourcing things by hand), and dotfiles from
`~/Projects/Guix/files/` in `plain` layout, meaning
the tree is installed as-is into `$HOME` on reconfigure:

```
make home          # guix home -L . reconfigure config/home/ajbeckett.scm
make home-build    # build without installing
```

`files/` is empty except for its README right now —
no dotfiles of Anthony's were available to put in it. Drop
files in there, mirroring `$HOME`, and reconfigure; Guix
Home backs up anything already there that would clash.

### 11.1 The bigger project: per-user encrypted homes

Super-ideally, each home user would have a separate
encrypted home directory that takes up space as needed.
That is a real project, not a transform, and it is not in
this repo — honestly, because Guix has no built-in
equivalent of systemd-homed, and the realistic paths all
need work that belongs outside a system config.

**How systemd-homed does it** (the reference design, since
it is the thing that actually solved this problem):

- It collapses identity and home into **one object, the
  "home area"**: a signed JSON user record (name, UID,
  groups, shell, SSH keys, password hash) stored inside the
  home itself as `~/.identity`, plus a storage backend
  holding the data. The user does not appear in
  `/etc/passwd` at all — accounts are synthesized by NSS at
  runtime.
- The flagship backend is **LUKS**: a LUKS2-encrypted
  loopback file, `/home/<user>.home`, with a filesystem
  inside it (btrfs by default). The file is created **sparse**
  at a stated size (`homectl create alice --storage=luks
  --disk-size=20G`) — that is the "takes up space as needed"
  part: the file's apparent size is the cap, but it only
  consumes disk blocks as data is actually written. It can
  also live on a real partition or a USB stick instead of a
  file, which is what makes a home portable between machines.
- The **login password is the LUKS passphrase**: homed
  derives the volume key from the password via a KDF, and
  `pam_systemd_home` hooks the PAM stack so that logging in
  both authenticates the user and unlocks and mounts their
  home at `/home/<user>` in the same step. Logging out
  unmounts it and re-locks it. Changing the password
  re-wraps the LUKS keyslot rather than re-encrypting the
  data. Other backends exist — `fscrypt` (directory
  encryption, weaker: most filesystem metadata is
  unprotected), `subvolume` (btrfs, quota but no
  encryption), plain `directory`, CIFS — but LUKS is the
  one the whole pitch is about.
- **Resizing is explicit, not automatic**: `homectl resize
  alice 40G` grows the LUKS container and the filesystem
  inside it online, while the user is logged in. Nothing
  grows it by itself; the sparse file just means unused
  space inside the cap costs nothing on disk.
- The sharp edge, and the one that matters for this
  project: **key-only SSH cannot unlock a homed home**.
  There is no password at a key login for PAM to derive
  the volume key from, so the home stays locked until it
  is unlocked some other way (`homectl activate`, or a
  FIDO2 token). Every machine here runs key-only SSH, so a
  straight homed clone would lock you out of your own home
  over SSH. Any Guix version of this has to solve that —
  for example, unlocking with a key file held by the SSH
  session, or accepting that SSH sessions start with the
  home locked.

What a Guix version would need, then: the LUKS loopback
file per user (expressible today with the storage
transforms in §8, plus a service to set the loop device
up at login), a PAM hook to unlock it at login (Guix has
no `pam_systemd_home` and no systemd to run it under —
that hook is the part that has to be written), and an
answer to the SSH question above. The other two paths are
still on the table — **fscrypt** (grows as needed, no
preallocated volume, but needs the fscrypt tooling and PAM
integration packaged for Guix) and **per-user LUKS on LVM
thin volumes** (grows as needed through thin provisioning,
but needs an LVM thin setup and a login-time unlock step)
— and the fixed-size version, a separate LUKS home
partition per user, is easy and already expressible with
§8, but it is not "as needed": the size is chosen at
install time.

Whole-disk LUKS (§8.1) already protects the home
directories at rest in the meantime. If any of these
becomes the goal, it starts with the PAM/login hook, and
it should be its own project, not a line in these configs.


## 12. The build mesh: offload, publish, peer substitutes

Every machine does all three (full mesh). Abstractly: with
several machines, builds should run where the CPU is, and
results should travel to the rest. Guix has both halves;
most single-machine setups use neither.

**Offload** (Manual §2.2.2). The daemon sends derivations
to peer machines over SSH. Declared declaratively:
`guix-configuration`'s `build-machines` field holds gexps
evaluating to `build-machine` records (name, systems,
host-key, user, speed, parallel-builds, private-key);
Guix writes `/etc/guix/machines.scm`. Here:
`(peer-build-machine ...)` + `(with-build-offloading)`,
in `(config builds)`. Speed is relative — the scheduler
prefers faster peers, so weight honestly. The daemon
connects as root with a passphrase-free key at
`/root/.ssh/guix-offload`; its public half goes in each
peer's SSH `authorized-keys`. That is root-originated SSH
as your user on every peer: mesh only machines you own.
Peers need `guix` on PATH for the SSH user
(`ssh peer guix repl --version` checks it). Test:
`guix offload test`, `guix offload status`.

**Publish** (Manual §9.11, §11.10.1).
`guix-publish-service-type` serves the local store as
substitutes, signed with `/etc/guix/signing-key.{pub,sec}`
(generated on first boot; `generate-substitute-key?`
defaults to `#t`; missing pair = service refuses to
start). Here: `(with-substitute-publishing)`, port 8181,
all interfaces — the firewall is the restriction:
`(with-firewall #:extra-tcp-ports (list %publish-port))`
accepts it from the LAN subnet only. Never publish to the
internet by accident; a public address plus an open
publish port serves your store to the world.

**Fetch** (Manual §5.3, §5.3.3). Peers first, official
servers fallback: `substitute-urls` and `authorized-keys`
on `guix-configuration`, defaults appended. Here:
`(with-peer-substitutes)`. `authorize-key?` defaults to
`#t`, so `/etc/guix/acl` is managed from the config —
declare peer signing keys in the formed config, not with
`guix archive --authorize` by hand (reconfigure overwrites
it). Trust, plainly: an authorized peer can serve you
malicious substitutes for anything it builds. Own machines
only.

Why it matters here specifically: LibreSSL variants,
XLibre, tuned/ROCm packages — anything built locally
exists on no official server. Without publishing, every
machine rebuilds them; without offloading, the weak
machines rebuild them slowly. `(with-build-mesh)` composes
the three; the pieces stay separate for a consume-only or
serve-only machine. Placeholders in each formed config
(host keys, signing keys, peer names) are CHANGE-ME and
fail loudly at first use, not silently.

## 13. GPU compute: ROCm on Ryzen, CUDA on NVIDIA

**ROCm** is free and in Guix proper: the HIP/ROCm stack
(40+ packages, 7.1.1) came from Guix-HPC, with a
`--amd-gpu` transformation to target a GPU architecture
(Manual §9.1). `(with-rocm)` in `(config gpu)` installs
rocminfo, the HIP toolchain, MIOpen, rocBLAS/rocFFT/
rocRAND, hipBLAS. Kernel side is amdgpu + firmware via
`(use-nonguix-kernel)`. Get the card's identifier:
`guix shell rocminfo -- rocm_agent_enumerator`, then build
project packages with `--amd-gpu=<gfx-id>`; Guix's default
target set may not include a consumer Radeon, which is
the first suspect if a program sees no device.
`HSA_OVERRIDE_GFX_VERSION` is a diagnostic workaround,
not configuration. User needs the `render` group
(`/dev/dri/renderD*`); `(config users)` adds it.

**CUDA** is proprietary, in neither Guix nor nonguix.
`cuda-toolkit` is in the **guix-science-nonfree** channel
(channels.scm; introduction verified against that repo's
README, 2026-12-14; substitutes from
guix.bordeaux.inria.fr). `(with-cuda)` resolves it by
specification, so a config without the channel fails at
evaluation instead of silently lacking CUDA. Apply before
`(with-nvidia)` so the mesa→nvda graft sees it. Driver
side is nonguix's nvda; `libcuda.so` comes from the
driver, and Guix CUDA programs commonly need `LD_PRELOAD`
pointing at it (Guix-HPC tutorials) — nonguix sets search
paths up, but verify with the first real program.
Toolkit must not require a newer driver than nvda-580:
compare `nvidia-smi` (max CUDA) with `nvcc --version`.

**AI / computer-vision userland** (OpenCV, PyTorch, ONNX)
is not in the system profile: it churns faster than the
OS. Per-project `guix shell`/manifests (Cookbook ch. 7–8)
against these toolchains. Whether Guix's pytorch/opencv
variants are ROCm/CUDA-enabled at the pinned commits is
unverified — check before planning around them; fallback
is Distrobox/Podman with vendor wheels and GPU passthrough
(§9), which is also the pragmatic route for CUDA Python.

## 14. How to add a machine

1. Copy the closest `config/systems/*.scm` file.
2. Change the pipeline: host name, disk, desktop, hardware
   transforms, security variant. Do not edit a shared module
   to fit one machine — if it is machine-specific, it is a
   transform in that machine's pipeline, or a new transform in
   the right module.
3. If the machine needs a new capability (a new desktop, a new
   piece of hardware), add **one transform** for it in the
   matching module, then use it in the pipeline. Do not inline
   an `(operating-system (inherit os) ...)` literal in a formed
   config — that is how the pipeline rots back into a monolith.
4. Test it in a VM first: `guix system -L . vm config/systems/<name>.scm`.
5. Add a row to the table in §4 and a short section, so the next
   person (you, in six months) knows why that machine is the
   way it is.

## 15. How to use it

From the repo root, so `-L .` puts `(config ...)` on
Guix's load path:

```sh
# Check a config builds (no changes to the machine):
guix system -L . build config/systems/ryzen-gaming.scm

# Try it in a VM first — do this before reconfiguring:
guix system -L . vm config/systems/ryzen-gaming.scm

# Apply it for real:
doas guix system -L . reconfigure config/systems/ryzen-gaming.scm
# (doas, once OpenDoas is the way you elevate: see §5.2)

# Set up the home environment the same way:
make home
# (guix home -L . reconfigure config/home/ajbeckett.scm)

# Run the pipeline tests:
make check
```

Before reconfiguring any machine, change its CHANGE-ME items:
disk labels and LUKS UUIDs. Find the real labels with `lsblk
-f` on the target machine, and the LUKS UUIDs with
`cryptsetup luksUUID /dev/...` after creating the volumes.
Host names and the user name are variables in each formed
config (`%host-name`, `%user-name`); change them there, not
in the pipeline.

### 13.1 Channels

Copy `channels.scm` to `~/.config/guix/channels.scm` and run
`guix pull`. The introduction (commit + signing key) in the
file was verified 2026-12-10 against the nonguix README itself
(https://gitlab.com/nonguix/nonguix, Installation section):
commit `897c1a470da759236cc11798f4e0a5f7d4d59fbc`, fingerprint
`2A39 3FFF 68F4 EF7A 3D29  12AF 6F51 20A0 22FB B2D5`. (An earlier
draft had a truncated 39-character commit here; that would
have made `guix pull` fail channel authentication, and it is
now fixed.) If `guix pull` ever complains about channel
authentication, re-check the README before trusting any other
copy. Machines that never import `(config nonguix)` do
not need nonguix at all, but the channel file is shared, so
they will pull it anyway — that is a known wart, and the fix
is per-machine channel files, not a reason to hide the
dependency.

Our own xlibre channel is staged in the same file, commented
out — see §7.2. It is a local `file://` checkout for now, so
it has no introduction; when the repo is hosted and commits
are signed, the introduction goes in that entry and
`.guix-authorizations` in the channel repo gets Anthony's
key fingerprint (it ships as a placeholder template).

## 16. What is still not verified

Honest list, not a disclaimer to skip:

- **First evaluation found real bugs; a full manual audit
  followed (2026-12-13).** Nothing here was built on Guix
  before Anthony first evaluated it, and that surfaced, in
  order: `mapped-device`'s singular `target` field rejected
  (the 1.5.0 manual still documents it), and an invented
  `authorized-keys` field on `user-account`. The whole config
  was then audited module by module against the 1.5.0 manual,
  which additionally found: no opendoas service exists in
  1.5.0 (now implemented from documented pieces), the setuid
  API used by `without-sudo` did not exist (rewritten as
  privileged-program filtering), `specification->package`
  used without importing `(gnu packages)`, the `/gnu`
  subvolume not marked `needed-for-boot?`, `noatime` in
  `options` instead of `flags`, dotfiles resolved relative to
  the wrong directory, and Bluetooth hardening that could
  silently no-op. All fixed; parenthesis balance re-checked.
  Narrowed since by reading Guix master source (2026-12-14,
  Codeberg; not diffed against the 1.5.0 tag): `opendoas`,
  `dialout`/`lp`/`cgroup`, `librewolf`, the LaTeX set and
  `gcc-cross-avr-toolchain` exist; `%desktop-services` does
  not contain Bluetooth; the SDDM service adds its package to
  the system profile (so maldives resolves) and `plasma`
  propagates `plasma-desktop` plus the packages Guix comments
  as required by the SDDM Breeze theme, so `breeze` should
  resolve in the default themes directory; iptables and
  nftables services do not conflict at the Guix service level
  (distinct provisions, both extend shepherd-root), though
  iptables-restore / `nft flush ruleset` on stop can wipe
  each other's rules depending on ordering, so container
  networking under the nftables firewall is still a first-boot
  check. That source read also found a real bug:
  `privileged-program`/`privileged-program-program` are only
  exported by `(gnu system privilege)`, which
  `config/security.scm` did not import — fixed and pushed
  in commit f006d90. Still unverified until run on Guix: the
  `opendoas` binary path, the exact
  `share/sddm/themes/breeze` install path in the built
  profile, and everything below. The real test is
  `guix system -L . vm` on each of the four configs, on Guix.
- **OpenDoas.** There is no official service to be version-
  sensitive about (§5.2): `with-opendoas` is ours, built from
  documented pieces, so it does not depend on a Guix version
  shipping one. What remains unverified is the `opendoas`
  package's binary path (`/bin/doas` assumed; check
  `which doas` after the first reconfigure).
- **NVIDIA driver branch.** nvda-580 is recorded as supporting
  the GTX 1060 (Pascal) and as the branch for the Alienware.
  Verify with the nonguix driver table at the time you build,
  and with `lspci` on the Alienware — its model is "believed
  r15", not confirmed.
- **NVIDIA + CRT + XLibre composition.** The mechanism is now
  verified from source (2026-12-13: nonguix's
  `nonguix/transformations.scm` read directly; Guix's
  `gnu/services/xorg.scm` and `gnu/services/sddm.scm` read
  via a mirror of the Guix repo, Codeberg itself being
  unreadable from here). nonguix does not modify SDDM's
  record: `#:configure-xorg? sddm-service-type` adds a
  `set-xorg-configuration` extension carrying just the NVIDIA
  module and driver, and Guix's `handle-xorg-configuration`
  merges extensions into SDDM's `xorg-configuration` —
  modules/drivers/extra-config appended, server taken from
  whichever config sets a non-default one. `(with-crt-monitor)`
  uses the same extension route for its modeline, with
  `modules`/`fonts` explicitly `'()` so the merge cannot
  re-add the default Xorg-ABI modules `(with-xlibre)` removes;
  `(with-xlibre)` itself modifies SDDM's record in place,
  reading it via generic `record-accessor` because Guix does
  not export the accessor (and the name an earlier version
  used, `sddm-configuration-xorg-configuration`, does not
  exist — that would have failed the first build). None of
  this has run on Guix yet. At the first VM build, check the
  resulting X configuration actually contains all three: the
  NVIDIA module/driver, the CRT Monitor/Screen sections, and
  — once enabled — the XLibre server with
  `xlibre-input-libinput` and no default Xorg-ABI modules.
  (SDDM everywhere, decided 2026-12-12, also removes the
  GDM-with-proprietary-NVIDIA question nonguix warns about.)
- **CRT modeline.** 1024x768 @ 85 Hz is a starting point. Verify
  against the monitor's manual (§4.3). It is a Sony Trinitron,
  multisync with broad ranges and no native resolution, so the
  starting point is likely close — but "likely" is not a
  measurement.
- **Disk labels, boot mode, and LUKS UUIDs.** Every formed
  config assumes UEFI, root labelled `guix-root`, EFI labelled
  `EFI`, and carries placeholder LUKS UUIDs. Check with `lsblk
  -f` on each machine; the T450s and the old desktop may be
  BIOS. The disk setup is Anthony's to fill in, and the
  placeholders are designed to fail loudly until he does.
- **Host names.** The Ryzen machine is `cyberia`; the other
  three keep descriptive names (`thinkpad-t450s`, `nvidia-crt`,
  `alienware-r15`) until Anthony sets them. They are variables
  (`%host-name`) at the top of each formed config.
- **SDDM on Wayland.** The KDE machines run SDDM with
  `display-server "wayland"`. That is the Plasma 6 default
  path, but it has not been run on these GPUs — the VM test is
  the check, and X11 is the fallback if the login screen is
  blank or the session unstable. Related, verified 2026-12-13:
  Guix's `sddm-configuration` has defaulted to the Qt5 build
  (`sddm-qt5`) since 2026-03, which cannot load the Qt6
  Breeze theme, so `with-sddm` sets `(sddm sddm)` (Qt6)
  explicitly on every machine — the same fix nonguix's
  transformation docstring recommends. The MATE machines'
  maldives theme under Qt6 SDDM is part of the same VM check.
- **Hibernation resume.** Encrypted swap plus `resume=` is
  the documented Guix approach, but resume from an encrypted
  swap has not been tested on these laptops. Suspend to disk
  and reboot on the real machine before relying on it.
- **XLibre packages.** Our own channel now (§7.2), so the
  trust question is settled — but `xlibre-server` and
  `xlibre-input-libinput` have never been built. Inherited
  meson flags or build phases from Guix's `xorg-server` may
  trip over things the fork renamed or removed, Guix's own
  patches to `xorg-server` are not applied, and SDDM + MATE on
  XLibre is untested. `guix build` both packages, then a VM
  build of a MATE config, before any real machine.
- **Podman, Flatpak, Guix Home.** The service and package
  wiring follows the Guix manual, but none of it has been
  run: `podman run hello-world`, a Flatpak install from
  Flathub, and `make home` are all still to be tried on a
  real machine.
- **Btrfs subvolume boot.** The layout follows the Guix
  manual's documented subvolume behaviour (Guix extracts the
  store's subvolume from the config for GRUB), but no VM has
  booted it yet. `guix system -L . vm` on any of the four
  configs is the check — and the subvolumes have to exist on
  the disk first (§8.4).

- **2026-12-14 additions, unverified on Guix:** build mesh
  (`config/builds.scm`), Fail2Ban, firewall drop logging +
  LAN-only publish port, security tiers, CRT burn-in
  protection, Steam on Alienware, ROCm package set,
  CUDA via guix-science-nonfree. APIs checked against the
  provided devel manual (edition c486ea4): `build-machines`,
  `guix-publish-configuration`, `fail2ban-configuration`/
  `fail2ban-jail-configuration`, `--amd-gpu`. Not checked:
  ROCm package names beyond rocminfo/rocm-toolchain
  (miopen/rocblas/rocfft/rocrand/hipblas from the ROCm
  7.1.1 stack listing), `xscreensaver` package name,
  `cuda-toolkit` resolution and driver pairing, DPMS on
  the actual CRT, mesh placeholders (host/signing keys are
  CHANGE-ME by design).
