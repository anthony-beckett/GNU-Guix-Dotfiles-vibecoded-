;;; config/systems/nvidia-crt.scm --- INSTANTIATION: NVIDIA + CRT desktop
;;;
;;; Old desktop, NVIDIA GTX 1060 (Pascal), MATE, and a Sony
;;; Trinitron CRT.  This is the weakest machine, and the most
;;; awkward: proprietary driver, X11 only, and a display that
;;; needs a real modeline.  Encrypted root; no swap, no zram --
;;; the CPU is too weak for compression to be a win.  Dev-only,
;;; with CRT burn-in protection.
;;;
;;; This file is the machine: its particularities -- host name,
;;; storage, bootloader, CRT modeline -- are defined literally
;;; below as %nvidia-crt (and in the with-crt-monitor call),
;;; then passed through the pipeline of shared transforms in
;;; the same file.  Guix builds it:
;;;
;;;   guix system -L . build config/systems/nvidia-crt.scm
;;;   guix system -L . vm config/systems/nvidia-crt.scm
;;;   doas guix system -L . reconfigure config/systems/nvidia-crt.scm
;;;
;;; CHANGE-ME (disks): %luks-uuid below must be replaced with the
;;; real one from `cryptsetup luksUUID /dev/<partition>`, the
;;; EFI partition must be labelled "EFI" (or change the label
;;; below), and the volume must be formatted LUKS2 with PBKDF2
;;; (see (config storage)).  If this machine is BIOS-only,
;;; replace grub-efi-bootloader with grub-bootloader targeting
;;; the disk (e.g. "/dev/sda") and drop the EFI file system.
;;;
;;; CHANGE-ME (CRT): the modeline in the pipeline is a starting
;;; point -- 1024x768 @ 85 Hz, conservative sync ranges.  It is
;;; a Trinitron, so it is multisync with broad ranges and no
;;; native resolution; the starting point is likely close, but
;;; check the manual before trusting it on real hardware.

(use-modules (gnu)
             (gnu packages)
             (gnu services sddm)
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
;;; One LUKS2 volume, btrfs inside it.  No swap at all: the
;;; CPU is too weak for zram compression to be a win, and a
;;; desktop does not hibernate.  One passphrase, at GRUB; the
;;; master key is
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

(define %nvidia-crt
  (operating-system
    (inherit %bare-minimum-os)
    (host-name "nvidia-crt")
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
;;; %nvidia-crt, transformed by shared policy, in explicit order.
;;; The desktop profile comes first among service-adding
;;; transforms: it replaces the service list wholesale.

(form %nvidia-crt
 ;; --- hardware: non-free kernel + firmware ----------------------------
 ;; The NVIDIA driver transform itself is at the END of the
 ;; pipeline, on purpose -- see there.
 (use-nonguix-kernel)

 ;; --- desktop ---------------------------------------------------------
 ;; MATE on X11 -- a CRT cannot do Wayland, and MATE is light
 ;; enough for this machine.  The CRT modeline is added at the
 ;; end too, after the NVIDIA transform, so it inherits the
 ;; NVIDIA module instead of overwriting it.
 with-mate-desktop

 ;; --- no Wi-Fi, no Bluetooth -------------------------------------------
 ;; This desktop does not need either.  Wi-Fi: no Wi-Fi firmware
 ;; transform is applied, and there is no Wi-Fi hardware here.
 ;; Bluetooth: %desktop-services does not include it (verified
 ;; in Guix master, 2026-12-14), so nothing adds it here;
 ;; (without-bluetooth) stays as a guard if that changes.
 (without-bluetooth)

 ;; --- security ---------------------------------------------------------
 ;; Full hardened base, dev tier: as secure as is reasonable
 ;; without sacrificing usability.  SSH is included, hardened
 ;; and key-only -- the key is %ajbeckett-ssh-key in
 ;; (config users).  The firewall opens SSH and, LAN-only, the
 ;; substitute-publish port.
 (with-hardened-base #:tier 'dev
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
                     #:name "cyberia"
                     #:host-key "ssh-ed25519 CHANGE-ME-cyberia-host-key"
                     #:user %user-name
                     #:speed 4.0
                     #:parallel-builds 4)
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
                     #:parallel-builds 1))
  #:urls (list "http://cyberia:8181" "http://alienware-r15:8181" "http://thinkpad-t450s:8181")
  #:signing-keys (list
                    "CHANGE-ME-cyberia-signing-key.pub-contents"
                    "CHANGE-ME-alienware-r15-signing-key.pub-contents"
                    "CHANGE-ME-thinkpad-t450s-signing-key.pub-contents"))

 ;; --- user + containers --------------------------------------------------
 ;; The user, identical on every machine ((config users)).
 ;; Rootless Podman for that user (Distrobox runs on top of
 ;; it), plus Flatpak and Distrobox packages below.  Flatpak
 ;; still needs its remote, once, after first login:
 ;;   flatpak remote-add --user --if-not-exists flathub \
 ;;     https://dl.flathub.org/repo/flathub.flatpakrepo
 (add-user %ajbeckett)
 (with-podman #:user %user-name)

 ;; --- globally-installed packages ----------------------------------------
 ;; Librewolf (not Firefox), Emacs, LaTeX, the dev tools, and
 ;; the Arduino toolchain.  No stock git here: with-hardened-base
 ;; already installs a LibreSSL-built git, and Guix errors on two
 ;; variants of one package in the profile.
 (with-dev-tools)
 (with-latex)
 (with-arduino-tools)
 (add-packages (specification->package "emacs")
               (specification->package "librewolf")
               (libressl-instead-of-openssl
                (specification->package "flatpak"))
               (specification->package "distrobox"))

 ;; --- NVIDIA driver + CRT + XLibre, in that order ----------------------
 ;; GTX 1060 is Pascal: nvda-580 (the default in with-nvidia)
 ;; still supports it.  If a future driver drops Pascal, the
 ;; fallback is the nvda-470 legacy branch -- see
 ;; (config nonguix) for why that is a real tradeoff.
 ;;
 ;; This must come after the desktop profile and the packages:
 ;; (use-desktop-services) replaces the service list wholesale
 ;; (an NVIDIA setup added before it would be discarded), and
 ;; the transformation only grafts mesa -> nvda in packages it
 ;; can see.  #:configure-xorg? is required here and was
 ;; missing: nonguix defaults it to #f, which leaves the X
 ;; server with no NVIDIA module at all.  It takes the display
 ;; manager's service type -- SDDM, like every machine here
 ;; (#t would mean %desktop-services' GDM, which this config
 ;; removes).
 (with-cuda)
 (with-nvidia #:configure-xorg? sddm-service-type)

 ;; CRT modeline, merged into SDDM's X configuration by
 ;; Guix's extension mechanism (NVIDIA module included) --
 ;; see with-crt-monitor.  These values are this tube's
 ;; particularities, stated here, not library defaults.
 ;; CHANGE-ME: check the monitor manual (see header).
 (with-crt-monitor
  ;; CHANGE-ME: the real RandR output name (`xrandr').
  #:output "DVI-I-1"
  #:horiz-sync "30.0 - 95.0"
  #:vert-refresh "50.0 - 160.0"
  #:mode-name "1024x768_85.00"
  #:modeline "94.50 1024 1072 1168 1376 768 769 772 808 +hsync +vsync")

 ;; Burn-in protection: DPMS blank/off on idle, console
 ;; blanking, blank screensaver.  Verify DPMS really blanks
 ;; this tube (`xset dpms force off'); see (config desktop).
 (with-crt-burn-in-protection)

 ;; --- XLibre (staged, not live) ---------------------------------------
 ;; XLibre instead of Xorg, for when you use X.  Staged: it needs
 ;; our own xlibre channel uncommented in channels.scm first
 ;; (~/Projects/guix-xlibre -- see its README), then `guix pull`,
 ;; build xlibre-server and xlibre-input-libinput, add
 ;; (config xlibre) to the use-modules list, and uncomment
 ;; the line below.  Test in a VM first.  The proprietary NVIDIA
 ;; module is kept by (with-xlibre) -- XLibre supports the 580
 ;; branch without IgnoreABI -- and the CRT extra-config above
 ;; is inherited.  Until then this machine runs stock Xorg.
 ;; (with-xlibre)
 )
