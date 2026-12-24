;;; config/systems/cyberia.scm --- INSTANTIATION: Ryzen gaming desktop
;;;
;;; AMD Ryzen 7 3700X, 32 GiB DDR4 CL17 @ 3600 MHz, Radeon GPU.
;;; KDE Plasma on Wayland, gaming.  This is the powerful desktop.
;;; Encrypted root; zram for swap; no hibernation.
;;;
;;; This file is the machine: its particularities -- host name,
;;; storage, bootloader -- are defined literally below as
;;; %cyberia, then passed through the pipeline of shared
;;; transforms in the same file.  Guix builds this file:
;;;
;;;   guix system -L . build config/systems/cyberia.scm
;;;   guix system -L . vm config/systems/cyberia.scm
;;;   doas guix system -L . reconfigure config/systems/cyberia.scm
;;;
;;; CHANGE-ME (disks): %luks-uuid below must be replaced with the
;;; real one from `cryptsetup luksUUID /dev/<partition>`, and the
;;; EFI partition must be labelled "EFI" (or change the label
;;; below).  Format the LUKS volume as LUKS2 with PBKDF2 -- see
;;; (config storage) for why Argon2 will not boot.
;;;
;;; Non-free, on purpose and in the open: this machine uses the
;;; nonguix channel and the standard (non-libre) Linux kernel
;;; (use-nonguix-kernel: kernel linux, microcode-initrd,
;;; linux-firmware).  The Radeon GPU needs amdgpu firmware, and
;;; Steam is non-free -- there is no FOSS way to get 3D
;;; acceleration out of this GPU, or Steam, on Guix.  Both are
;;; wanted here, so both are in.

(use-modules (gnu)
             (gnu packages)
             (gnu services linux)
             (gnu system file-systems)
             (gnu system mapped-devices)
             (gnu system uuid)
             (config core)
             (config users)
             (config packages)
             (config desktop)
             (config security)
             (config containers)
             (config builds)
             (config gpu)
             (config nonguix))

;; This machine's LAN, stated here because the firewall and
;; Fail2Ban rules are facts about its network, not library
;; defaults.  CHANGE-ME if the LAN is renumbered.
(define %lan-subnet "192.168.20.0/24")

;;; --- this machine, literally -------------------------------------
;;;
;;; One LUKS2 volume, btrfs inside it.  No swap partition: zram
;;; (in the pipeline below) is the swap, and a desktop does not
;;; hibernate.  One passphrase, at GRUB; the master key is
;;; passed to the initrd (Manual, "Automatic LUKS Master Key
;;; Passing"), so there is no second prompt.

;; CHANGE-ME: `cryptsetup luksUUID` on the real partition.
;; The all-zeroes placeholder fails loudly instead of silently
;; encrypting the wrong disk.
(define %luks-uuid "00000000-0000-0000-0000-000000000000")

(define %cryptroot
  (mapped-device
   (source (uuid %luks-uuid))
   (targets (list "cryptroot"))
   (type luks-device-mapping)
   ;; TRIM through to the SSD; see (config storage).
   (arguments '(#:allow-discards? #t))))

(define %cyberia
  (operating-system
    (inherit %bare-minimum-os)
    (host-name "cyberia")
    (timezone "Australia/Adelaide")
    (locale "en_AU.utf8")
    (keyboard-layout (keyboard-layout "us"))
    (bootloader (bootloader-configuration
                 (bootloader grub-efi-bootloader)
                 (targets '("/boot/efi"))))
    (mapped-devices (list %cryptroot))
    (file-systems
     (append
      (list
       ;; btrfs subvolumes on /dev/mapper/cryptroot: @ -> /,
       ;; @gnu -> /gnu (the store, separate so snapshots of @
       ;; never drag it along, and needed-for-boot? so the
       ;; initrd mounts it), @home -> /home, @var -> /var,
       ;; @snapshots -> /.snapshots.  The subvolumes must exist
       ;; before the first reconfigure -- Guix will not create
       ;; them.  At install time, after unlocking/formatting:
       ;;   mount /dev/mapper/cryptroot /mnt
       ;;   btrfs subvolume create /mnt/@
       ;;   btrfs subvolume create /mnt/@gnu
       ;;   btrfs subvolume create /mnt/@home
       ;;   btrfs subvolume create /mnt/@var
       ;;   btrfs subvolume create /mnt/@snapshots
       ;;   umount /mnt
       ;; compress=zstd in options; no-atime in flags, where
       ;; the Manual (File Systems) puts file-system-
       ;; independent mount options.  check? off: btrfs check
       ;; is an offline tool, not a boot-time fsck.
       (file-system
         (device "/dev/mapper/cryptroot")
         (mount-point "/")
         (type "btrfs")
         (options "subvol=@,compress=zstd")
         (flags '(no-atime))
         (needed-for-boot? #t)
         (create-mount-point? #t)
         (check? #f)
         (dependencies (list %cryptroot)))
       (file-system
         (device "/dev/mapper/cryptroot")
         (mount-point "/gnu")
         (type "btrfs")
         (options "subvol=@gnu,compress=zstd")
         (flags '(no-atime))
         (needed-for-boot? #t)
         (create-mount-point? #t)
         (check? #f)
         (dependencies (list %cryptroot)))
       (file-system
         (device "/dev/mapper/cryptroot")
         (mount-point "/home")
         (type "btrfs")
         (options "subvol=@home,compress=zstd")
         (flags '(no-atime))
         (create-mount-point? #t)
         (check? #f)
         (dependencies (list %cryptroot)))
       (file-system
         (device "/dev/mapper/cryptroot")
         (mount-point "/var")
         (type "btrfs")
         (options "subvol=@var,compress=zstd")
         (flags '(no-atime))
         (create-mount-point? #t)
         (check? #f)
         (dependencies (list %cryptroot)))
       (file-system
         (device "/dev/mapper/cryptroot")
         (mount-point "/.snapshots")
         (type "btrfs")
         (options "subvol=@snapshots,compress=zstd")
         (flags '(no-atime))
         (create-mount-point? #t)
         (check? #f)
         (dependencies (list %cryptroot)))
       ;; The EFI system partition stays unencrypted, as it
       ;; must: GRUB needs to read it before anything is
       ;; unlocked.
       (file-system
         (device (file-system-label "EFI"))
         (mount-point "/boot/efi")
         (type "vfat")))
      %base-file-systems))))

;;; --- the pipeline --------------------------------------------------
;;;
;;; %cyberia, transformed by shared policy, in explicit order.
;;; The desktop profile comes first among service-adding
;;; transforms: it replaces the service list wholesale.

(form %cyberia
 ;; --- hardware: non-free kernel + firmware, for the Radeon GPU ----
 (use-nonguix-kernel)

 ;; --- desktop -------------------------------------------------------
 ;; KDE Plasma, SDDM on Wayland.  X applications run through
 ;; XWayland under a Wayland session -- there is no X server to
 ;; replace with XLibre here.  XLibre is for the MATE machines.
 with-kde-desktop

 ;; --- no Wi-Fi, no Bluetooth -----------------------------------------
 ;; This desktop does not need either.  Wi-Fi: no Wi-Fi firmware
 ;; transform is applied, and there is no Wi-Fi hardware here.
 ;; Bluetooth: %desktop-services does not include it (verified
 ;; in Guix master, 2026-12-14), so nothing adds it here;
 ;; (without-bluetooth) stays as a guard if that changes.
 (without-bluetooth)

 ;; --- swap: zram -------------------------------------------------------
 ;; 16G zram (half of the 32 GiB of RAM), zstd compression.
 ;; Zram beats zswap here: no disk swap device needed, and this
 ;; machine has RAM to spare.  No hibernation on a desktop that
 ;; does not need it -- and zram cannot hibernate anyway.
 (add-service
  (service zram-device-service-type
           (zram-device-configuration
            (size "16G")
            (compression-algorithm 'zstd))))

 ;; --- security, gaming variant ----------------------------------------
 ;; Same hardened base, but the sysctl set leaves out
 ;; kernel.io_uring_disabled: games / Wine / Proton use io_uring.
 ;; SSH is included, hardened and key-only, so you can reach
 ;; this machine from the laptop.
 (with-hardened-base #:tier 'gaming
                     #:lan-subnet %lan-subnet
                     #:extra-tcp-ports (list %publish-port))
 (with-hardened-ssh
  #:authorized-keys (list (list %user-name %ajbeckett-ssh-key)))

 ;; --- build mesh: offload + publish + peer substitutes -------------
 ;; Full mesh (2026-12-14): offload builds to the other
 ;; machines, publish this machine's store, fetch peer
 ;; substitutes first.  CHANGE-ME: real SSH host keys
 ;; (/etc/ssh/ssh_host_ed25519_key.pub on each peer), real
 ;; signing keys (/etc/guix/signing-key.pub after first
 ;; boot), peer names resolving on the LAN, and the offload
 ;; identity: /root/.ssh/guix-offload here, its public half
 ;; in each peer's authorized-keys.  See (config builds).
 (with-build-mesh
  #:machines (list
                    (peer-build-machine
                     #:name "alienware-r15"
                     #:host-key "ssh-ed25519 CHANGE-ME-alienware-r15-host-key"
                     #:user %user-name
                     #:speed 2.0
                     #:parallel-builds 2)
                    (peer-build-machine
                     #:name "thinkpad-t450s"
                     #:host-key "ssh-ed25519 CHANGE-ME-thinkpad-t450s-host-key"
                     #:user %user-name
                     #:speed 1.0
                     #:parallel-builds 1)
                    (peer-build-machine
                     #:name "nvidia-crt"
                     #:host-key "ssh-ed25519 CHANGE-ME-nvidia-crt-host-key"
                     #:user %user-name
                     #:speed 1.0
                     #:parallel-builds 1))
  #:urls (list "http://alienware-r15:8181" "http://thinkpad-t450s:8181" "http://nvidia-crt:8181")
  #:signing-keys (list
                    "CHANGE-ME-alienware-r15-signing-key.pub-contents"
                    "CHANGE-ME-thinkpad-t450s-signing-key.pub-contents"
                    "CHANGE-ME-nvidia-crt-signing-key.pub-contents"))

 ;; --- user + containers --------------------------------------------------
 ;; The user, identical on every machine ((config users)).
 ;; Rootless Podman for that user (Distrobox runs on top of
 ;; it), plus Flatpak and Distrobox packages below.  Flatpak
 ;; still needs its remote, once, after first login:
 ;;   flatpak remote-add --user --if-not-exists flathub \
 ;;     https://dl.flathub.org/repo/flathub.flatpakrepo
 (add-user %ajbeckett)
 (with-podman #:user %user-name)

 ;; --- gaming ----------------------------------------------------------
 ;; Steam, from nonguix (non-free, runs in a Guix container;
 ;; games go under ~/.local/share/guix-sandbox-home -- the
 ;; normal place, nothing special done about it).
 (with-steam)

 ;; --- GPU compute: ROCm ----------------------------------------------
 ;; HIP/ROCm from Guix proper, for AI / computer vision.
 ;; Get this GPU's gfx identifier with
 ;; `guix shell rocminfo -- rocm_agent_enumerator' and build
 ;; project packages with --amd-gpu=<id> (see (config gpu)).
 (with-rocm)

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
               (libressl-instead-of-openssl
                (specification->package "flatpak"))
               (specification->package "distrobox")
               (specification->package "gamemode")
               (specification->package "vulkan-tools")
               (specification->package "mesa-utils")))
