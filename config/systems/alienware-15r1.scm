;;; config/systems/alienware-15r1.scm --- INSTANTIATION: Alienware 15 R1
;;;
;;; Alienware 15 R1 laptop (confirmed by Anthony 2026-12-20),
;;; KDE Plasma on Wayland, NVIDIA graphics (GTX 970M/980M-class
;;; Maxwell GPU; exact GPU still to confirm with `lspci`).  It
;;; uses the same NVIDIA driver branch as the GTX 1060 desktop
;;; -- nvda-580 is the last branch supporting Maxwell and
;;; Pascal -- so both instantiations call (with-nvidia) with
;;; the same default driver.  Encrypted root and swap under
;;; one passphrase, hibernation, Steam.
;;;
;;; This file is the machine: its particularities -- host name,
;;; storage, bootloader, resume device -- are defined literally
;;; below as %alienware-15r1, then passed through the pipeline
;;; of shared transforms in the same file.  Guix builds it:
;;;
;;;   guix system -L . build config/systems/alienware-15r1.scm
;;;   guix system -L . vm config/systems/alienware-15r1.scm
;;;   doas guix system -L . reconfigure config/systems/alienware-15r1.scm
;;;
;;; CHANGE-ME (disks): %luks-uuid below must be replaced with the
;;; real one from `cryptsetup luksUUID /dev/<partition>`, the
;;; EFI partition must be labelled "EFI" (or change the label
;;; below), and the volume must be formatted LUKS2 with PBKDF2
;;; (see (config storage)).  CHANGE-ME (host name): still
;;; "alienware-r15" below and in the other machines' peer
;;; lists; rename in all four files together if wanted.
;;;
;;; Non-free, in the open: NVIDIA GPU + laptop Wi-Fi need the
;;; nonguix kernel, firmware, and proprietary driver.

(use-modules (gnu)
             (gnu packages)
             (gnu system file-systems)
             (config core)
             (config users)
             (config packages)
             (config desktop)
             (config security)
             (config storage)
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
;;; One LUKS2 volume with LVM inside it: root and swap are
;;; logical volumes, so one passphrase unlocks both (see
;;; (config storage) for the mechanism and the LUKS2/PBKDF2
;;; format command).  Swap is at least RAM-sized, for
;;; hibernation; resume= below names the swap logical volume.
;;; Test resume on the real machine before relying on it.

;; CHANGE-ME: `cryptsetup luksUUID` on the real partition.
;; The all-zeroes placeholder fails loudly instead of silently
;; encrypting the wrong disk.
(define %luks-uuid "00000000-0000-0000-0000-000000000000")

(define %mapped-devices
  (single-password-luks-lvm #:luks-uuid %luks-uuid))

(define %alienware-15r1
  (operating-system
    (inherit %bare-minimum-os)
    (host-name "alienware-r15")
    (timezone "Australia/Adelaide")
    (locale "en_AU.utf8")
    (keyboard-layout (keyboard-layout "us"))
    (bootloader (bootloader-configuration
                 (bootloader grub-efi-bootloader)
                 (targets '("/boot/efi"))))
    (kernel-arguments
     (cons "resume=/dev/mapper/vg0-swap"
           %default-kernel-arguments))
    (mapped-devices %mapped-devices)
    (swap-devices
     (list (swap-space
            (target "/dev/mapper/vg0-swap")
            (dependencies %mapped-devices))))
    (file-systems
     (append
      (list
       ;; btrfs subvolumes on /dev/mapper/vg0-root: @ -> /,
       ;; @gnu -> /gnu (the store, separate so snapshots of @
       ;; never drag it along, and needed-for-boot? so the
       ;; initrd mounts it), @home -> /home, @var -> /var,
       ;; @snapshots -> /.snapshots.  The subvolumes must exist
       ;; before the first reconfigure -- Guix will not create
       ;; them.  At install time, after unlocking/formatting:
       ;;   mount /dev/mapper/vg0-root /mnt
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
         (device "/dev/mapper/vg0-root")
         (mount-point "/")
         (type "btrfs")
         (options "subvol=@,compress=zstd")
         (flags '(no-atime))
         (needed-for-boot? #t)
         (create-mount-point? #t)
         (check? #f)
         (dependencies %mapped-devices))
       (file-system
         (device "/dev/mapper/vg0-root")
         (mount-point "/gnu")
         (type "btrfs")
         (options "subvol=@gnu,compress=zstd")
         (flags '(no-atime))
         (needed-for-boot? #t)
         (create-mount-point? #t)
         (check? #f)
         (dependencies %mapped-devices))
       (file-system
         (device "/dev/mapper/vg0-root")
         (mount-point "/home")
         (type "btrfs")
         (options "subvol=@home,compress=zstd")
         (flags '(no-atime))
         (needed-for-boot? #f)
         (create-mount-point? #t)
         (check? #f)
         (dependencies %mapped-devices))
       (file-system
         (device "/dev/mapper/vg0-root")
         (mount-point "/var")
         (type "btrfs")
         (options "subvol=@var,compress=zstd")
         (flags '(no-atime))
         (needed-for-boot? #f)
         (create-mount-point? #t)
         (check? #f)
         (dependencies %mapped-devices))
       (file-system
         (device "/dev/mapper/vg0-root")
         (mount-point "/.snapshots")
         (type "btrfs")
         (options "subvol=@snapshots,compress=zstd")
         (flags '(no-atime))
         (needed-for-boot? #f)
         (create-mount-point? #t)
         (check? #f)
         (dependencies %mapped-devices))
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
;;; %alienware-15r1, transformed by shared policy, in explicit order.
;;; The desktop profile comes first among service-adding
;;; transforms: it replaces the service list wholesale.

(form %alienware-15r1
 ;; --- hardware: non-free kernel + firmware ----------------------------
 ;; Wi-Fi firmware comes with the full linux-firmware set here,
 ;; so no separate Wi-Fi transform is needed.  The NVIDIA driver
 ;; transform itself is at the END of the pipeline, on purpose
 ;; -- see there.
 (use-nonguix-kernel)

 ;; --- desktop ---------------------------------------------------------
 ;; KDE Plasma, SDDM on Wayland.  X applications run through
 ;; XWayland under a Wayland session -- there is no X server to
 ;; replace with XLibre here.  XLibre is for the MATE machines.
 with-kde-desktop

 ;; --- Bluetooth, hardened ----------------------------------------------
 ;; Wanted on this laptop, but locked down as far as BlueZ
 ;; allows: the adapter stays off at boot, and the machine never
 ;; sits discoverable or pairable on its own.  The user's "lp"
 ;; group ((config users)) is what lets it reach BlueZ over
 ;; D-Bus.
 (with-hardened-bluetooth)

 ;; --- security ---------------------------------------------------------
 ;; Hardened base (gaming tier).  Secure enough,
 ;; performance first; io_uring left enabled for games.
 ;; SSH is included, hardened and key-only -- the key is
 ;; %ajbeckett-ssh-key in (config users).  The firewall opens
 ;; SSH and, LAN-only, the substitute-publish port.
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
                     #:name "cyberia"
                     #:host-key "ssh-ed25519 CHANGE-ME-cyberia-host-key"
                     #:user %user-name
                     #:speed 4.0
                     #:parallel-builds 4)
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
  #:urls (list "http://cyberia:8181" "http://thinkpad-t450s:8181" "http://nvidia-crt:8181")
  #:signing-keys (list
                    "CHANGE-ME-cyberia-signing-key.pub-contents"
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

 ;; --- gaming + GPU compute ---------------------------------------------
 ;; Steam (non-free, nonguix container) and the CUDA toolkit
 ;; (guix-science-nonfree channel).  Both before (with-nvidia)
 ;; so its mesa->nvda graft sees them.  See (config gpu) for
 ;; driver/toolkit version pairing.
 (with-steam #:package-name "steam-nvidia@580")
 (with-cuda)

 ;; --- NVIDIA driver, last ----------------------------------------------
 ;; After the desktop profile and the packages, on purpose:
 ;; (use-desktop-services) replaces the service list wholesale
 ;; (an NVIDIA setup added before it would be discarded), and
 ;; the transformation only grafts mesa -> nvda in packages it
 ;; can see.  No #:configure-xorg? here: this machine is pure
 ;; Wayland (Plasma + SDDM), and kernel mode setting -- which
 ;; Wayland needs -- is already nonguix's default.  If this
 ;; machine ever gets an Xorg display manager, it needs
 ;; #:configure-xorg? with that manager's service type, like
 ;; the CRT desktop's sddm-service-type.
 (with-nvidia))
