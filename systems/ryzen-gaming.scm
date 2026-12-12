;;; systems/ryzen-gaming.scm --- FORMED: Ryzen 3700X gaming desktop
;;;
;;; AMD Ryzen 7 3700X, 32 GiB DDR4 CL17 @ 3600 MHz, Radeon GPU.
;;; KDE Plasma on Wayland, gaming.  This is the powerful desktop.
;;; Encrypted root; zram for swap.
;;;
;;;   guix system -L . build systems/ryzen-gaming.scm
;;;   guix system -L . vm systems/ryzen-gaming.scm
;;;   guix system -L . reconfigure systems/ryzen-gaming.scm
;;;
;;; CHANGE-ME (disks): the disk setup is yours to fill in -- the
;;; root file system must be labelled "guix-root" and the EFI
;;; partition "EFI" as written, or change the labels in the
;;; transforms; and the LUKS UUID in (with-luks-root) must be
;;; replaced with the real one from `cryptsetup luksUUID`.
;;;
;;; Non-free, on purpose and in the open: this machine uses the
;;; nonguix channel and the standard (non-libre) Linux kernel
;;; (use-nonguix-kernel: kernel linux, microcode-initrd,
;;; linux-firmware).  The Radeon GPU needs amdgpu firmware, and
;;; Steam is non-free -- there is no FOSS way to get 3D
;;; acceleration out of this GPU, or Steam, on Guix.  Both are
;;; wanted here, so both are in.

;; Host name and user name are variables, on purpose: change
;; them here and the whole pipeline follows.  They are never
;; hardcoded anywhere else in this file.
(define %host-name "cyberia")
(define %user-name "ajbeckett")

(use-modules (gnu)
             (gnu packages)
             (functional-os core)
             (functional-os identity)
             (functional-os boot)
             (functional-os users)
             (functional-os packages)
             (functional-os desktop)
             (functional-os security)
             (functional-os storage)
             (functional-os containers)
             (functional-os nonguix))

(form
 ;; --- identity ------------------------------------------------------
 (set-host-name %host-name)
 (set-timezone "Australia/Adelaide")
 (set-locale "en_AU.utf8")
 (set-keyboard-layout "us")

 ;; --- disk / boot ----------------------------------------------------
 (use-efi-bootloader "/boot/efi")
 (set-root-file-system (file-system-label "guix-root"))
 (add-file-system (file-system
                   (device (file-system-label "EFI"))
                   (mount-point "/boot/efi")
                   (type "vfat")))

 ;; --- encryption ------------------------------------------------------
 ;; Root in LUKS (cryptroot).  The label above is the btrfs pool
 ;; inside the LUKS volume; the LUKS partition itself is found
 ;; by UUID -- CHANGE-ME: replace the placeholder with the real
 ;; `cryptsetup luksUUID` output.  Must come after
 ;; (set-root-file-system ...).
 (with-luks-root)

 ;; --- btrfs layout ------------------------------------------------------
 ;; Root is btrfs, split into subvolumes: @ -> /, @gnu -> /gnu,
 ;; @home -> /home, @var -> /var, @snapshots -> /.snapshots.
 ;; The subvolumes must exist on the disk before the first
 ;; reconfigure -- see (functional-os storage) for the
 ;; install-time commands.  /gnu is separate so snapshots of @
 ;; never drag the store along.
 (with-btrfs-layout)

 ;; --- hardware: non-free kernel + firmware, for the Radeon GPU --------
 (use-nonguix-kernel)

 ;; --- desktop ---------------------------------------------------------
 ;; KDE Plasma, SDDM on Wayland.  X applications run through
 ;; XWayland under a Wayland session -- there is no X server to
 ;; replace with XLibre here.  XLibre is for the MATE machines.
 with-kde-desktop

 ;; --- no Wi-Fi, no Bluetooth -------------------------------------------
 ;; This desktop does not need either.  Wi-Fi: no Wi-Fi firmware
 ;; transform is applied, and there is no Wi-Fi hardware here.
 ;; Bluetooth: %desktop-services includes it, so it is removed
 ;; explicitly -- not adding it is not enough.
 (without-bluetooth)

 ;; --- swap: zram ---------------------------------------------------------
 ;; 16G zram (half of the 32 GiB of RAM), zstd compression.
 ;; Zram beats zswap here: no disk swap device needed, and this
 ;; machine has RAM to spare.  No hibernation on a desktop that
 ;; does not need it -- and zram cannot hibernate anyway.
 (with-zram #:size "16G" #:algorithm 'zstd)

 ;; --- security, gaming variant ----------------------------------------
 ;; Same hardened base, but the sysctl set leaves out
 ;; kernel.io_uring_disabled: games / Wine / Proton use io_uring.
 ;; SSH is included, hardened and key-only, so you can reach
 ;; this machine from the laptop.
 (with-hardened-base #:gaming? #t)
 (with-hardened-ssh)

 ;; --- users -------------------------------------------------------------
 (add-user (make-user %user-name
                      #:authorized-keys (list %ajbeckett-ssh-key)))

 ;; --- containers ---------------------------------------------------------
 ;; Rootless Podman (Distrobox runs on top of it), plus Flatpak
 ;; and Distrobox themselves.  Flatpak still needs its remote,
 ;; once, after first login:
 ;;   flatpak remote-add --user --if-not-exists flathub \
 ;;     https://dl.flathub.org/repo/flathub.flatpakrepo
 (with-podman #:user %user-name)

 ;; --- gaming ----------------------------------------------------------
 ;; Steam, from nonguix (non-free, runs in a Guix container;
 ;; games go under ~/.local/share/guix-sandbox-home -- the
 ;; normal place, nothing special done about it).
 (with-steam)

 ;; --- globally-installed packages ----------------------------------------
 ;; Librewolf (not Firefox), Emacs, LaTeX, the dev tools, the
 ;; Arduino toolchain, and FOSS gaming tools alongside Steam.
 ;; No stock git here: with-hardened-base already installs a
 ;; LibreSSL-built git, and Guix errors on two variants of one
 ;; package in the profile.
 (with-dev-tools)
 (with-latex)
 (with-arduino-tools)
 (add-packages (specification->package "emacs")
               (specification->package "librewolf")
               (specification->package "nss-certs")
               (specification->package "flatpak")
               (specification->package "distrobox")
               (specification->package "gamemode")
               (specification->package "vulkan-tools")
               (specification->package "mesa-utils")))
