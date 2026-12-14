;;; config/systems/thinkpad-t450s.scm --- FORMED: Lenovo ThinkPad T450s
;;;
;;; MATE, laptop, light.  Intel HD 5500 graphics, Intel Wi-Fi.
;;; linux-libre kernel, plus iwlwifi firmware for Wi-Fi (non-free,
;;; see the Wi-Fi note below).  Encrypted root and encrypted swap,
;;; with hibernation.
;;;
;;;   guix system -L . build config/systems/thinkpad-t450s.scm
;;;   guix system -L . vm config/systems/thinkpad-t450s.scm
;;;   doas guix system -L . reconfigure config/systems/thinkpad-t450s.scm
;;;
;;; CHANGE-ME (disks): the disk setup is yours to fill in -- the
;;; root file system must be labelled "guix-root" and the EFI
;;; partition "EFI" as written, or change the labels in the
;;; transforms; and the LUKS UUIDs in (with-luks-root) and
;;; (with-encrypted-swap) must be replaced with the real ones
;;; from `cryptsetup luksUUID`.  If this T450s is BIOS-only, swap
;;; use-efi-bootloader for (use-bios-bootloader "/dev/sda") and
;;; drop the EFI file system.

;; Host name and user name are variables, on purpose: change
;; them here and the whole pipeline follows.  They are never
;; hardcoded anywhere else in this file.
(define %host-name "thinkpad-t450s")
(define %user-name "ajbeckett")

(use-modules (gnu)
             (gnu packages)
             (config core)
             (config identity)
             (config boot)
             (config users)
             (config packages)
             (config desktop)
             (config security)
             (config storage)
             (config containers)
             (config builds)
             (config gpu)
             (config nonguix))

(form
 ;; --- identity ------------------------------------------------------
 (set-host-name %host-name)
 (set-timezone "Australia/Adelaide")
 (set-locale "en_AU.utf8")
 (set-keyboard-layout "us")

 ;; --- disk / boot ----------------------------------------------------
 ;; UEFI.  See the CHANGE-ME note at the top for BIOS.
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
 ;; reconfigure -- see (config storage) for the
 ;; install-time commands.  /gnu is separate so snapshots of @
 ;; never drag the store along.
 (with-btrfs-layout)

 ;; --- Wi-Fi -----------------------------------------------------------
 ;; The T450s Wi-Fi (Intel) needs non-free iwlwifi firmware, which
 ;; linux-libre does not ship.  Wi-Fi is wanted on this laptop, so
 ;; this is enabled: only the iwlwifi firmware is added, not the
 ;; whole linux-firmware set and not the non-free kernel -- the
 ;; kernel stays linux-libre.  That needs the nonguix channel
 ;; (channels.scm).  If you ever want this laptop fully FOSS
 ;; again, delete this line and use Ethernet, or a USB Wi-Fi
 ;; adapter with free firmware (ath9k).
 (use-iwlwifi-firmware-only)

 ;; --- desktop ---------------------------------------------------------
 ;; MATE: light, X11, good on a 2015 laptop.
 with-mate-desktop

 ;; --- XLibre (staged, not live) ---------------------------------------
 ;; XLibre instead of Xorg, for when you use X.  Staged: it needs
 ;; our own xlibre channel uncommented in channels.scm first
 ;; (~/Projects/guix-xlibre -- see its README), then `guix pull`,
 ;; build xlibre-server and xlibre-input-libinput, add
 ;; (config xlibre) to the use-modules list, and uncomment
 ;; the line below.  Test in a VM first.  Until then this machine
 ;; runs stock Xorg.
 ;; (with-xlibre)

 ;; --- Bluetooth, hardened ----------------------------------------------
 ;; Wanted on this laptop, but locked down as far as BlueZ
 ;; allows: the adapter stays off at boot, and the machine never
 ;; sits discoverable or pairable on its own.  The "lp" group
 ;; below is what lets the user reach BlueZ over D-Bus.
 (with-hardened-bluetooth)

 ;; --- swap + hibernation ------------------------------------------------
 ;; Encrypted swap (cryptswap), big enough to hibernate into --
 ;; at least as large as RAM -- plus the kernel resume= argument.
 ;; CHANGE-ME: replace the placeholder UUID in
 ;; (with-encrypted-swap) with the real `cryptsetup luksUUID`.
 ;; Test resume on the real machine before relying on it; see
 ;; (config storage) for why this is the fiddliest part
 ;; of the whole project.
 (with-encrypted-swap)
 (with-hibernate)

 ;; --- security ---------------------------------------------------------
 ;; Full hardened base, plus hardened SSH (key-only -- the key
 ;; is in (config users), wired in below).
 ;; The firewall already allows inbound SSH.
 (with-hardened-base #:tier 'dev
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
                     #:name "nvidia-crt"
                     #:host-key "ssh-ed25519 CHANGE-ME-nvidia-crt-host-key"
                     #:user %user-name
                     #:speed 1.0
                     #:parallel-builds 1))
  #:urls (list "http://cyberia:8181" "http://alienware-r15:8181" "http://nvidia-crt:8181")
  #:signing-keys (list
                    "CHANGE-ME-cyberia-signing-key.pub-contents"
                    "CHANGE-ME-alienware-r15-signing-key.pub-contents"
                    "CHANGE-ME-nvidia-crt-signing-key.pub-contents"))

 ;; --- users -------------------------------------------------------------
 (add-user (make-user %user-name
                      #:supplementary-groups
                      '("wheel" "netdev" "audio" "video"
                        "dialout" "cgroup" "lp")))

 ;; --- containers ---------------------------------------------------------
 ;; Rootless Podman (Distrobox runs on top of it), plus Flatpak
 ;; and Distrobox themselves.  Flatpak still needs its remote,
 ;; once, after first login:
 ;;   flatpak remote-add --user --if-not-exists flathub \
 ;;     https://dl.flathub.org/repo/flathub.flatpakrepo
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
               (specification->package "flatpak")
               (specification->package "distrobox")))
