;;; config/systems/alienware-r15.scm --- FORMED: Alienware laptop (believed r15)
;;;
;;; Alienware laptop, KDE Plasma on Wayland, NVIDIA graphics.
;;; Anthony believes this is an r15, and that it uses the same
;;; NVIDIA driver branch as the GTX 1060 desktop -- so both formed
;;; configs call (with-nvidia) with the same default driver.  If
;;; the model or GPU turns out to be different, check `lspci` on
;;; the machine and adjust the driver in (config nonguix) /
;;; this file.  Encrypted root and encrypted swap, with
;;; hibernation.
;;;
;;;   guix system -L . build config/systems/alienware-r15.scm
;;;   guix system -L . vm config/systems/alienware-r15.scm
;;;   doas guix system -L . reconfigure config/systems/alienware-r15.scm
;;;
;;; CHANGE-ME (disks): the disk setup is yours to fill in -- the
;;; root file system must be labelled "guix-root" and the EFI
;;; partition "EFI" as written, or change the labels in the
;;; transforms; and the LUKS UUIDs in (with-luks-root) and
;;; (with-encrypted-swap) must be replaced with the real ones
;;; from `cryptsetup luksUUID`.
;;;
;;; Non-free, in the open: NVIDIA GPU + laptop Wi-Fi need the
;;; nonguix kernel, firmware, and proprietary driver.

;; Host name and user name are variables, on purpose: change
;; them here and the whole pipeline follows.  They are never
;; hardcoded anywhere else in this file.
(define %host-name "alienware-r15")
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
 (with-hardened-base #:tier 'gaming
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
               (specification->package "distrobox"))

 ;; --- gaming + GPU compute ---------------------------------------------
 ;; Steam (non-free, nonguix container) and the CUDA toolkit
 ;; (guix-science-nonfree channel).  Both before (with-nvidia)
 ;; so its mesa->nvda graft sees them.  See (config gpu) for
 ;; driver/toolkit version pairing.
 (with-steam)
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
