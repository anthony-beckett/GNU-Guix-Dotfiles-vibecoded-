;;; config/systems/nvidia-crt.scm --- FORMED: old NVIDIA desktop + CRT monitor
;;;
;;; Old desktop, NVIDIA GTX 1060 (Pascal), MATE, and a Sony
;;; Trinitron CRT.  This is the weakest machine, and the most
;;; awkward: proprietary driver, X11 only, and a display that
;;; needs a real modeline.  Encrypted root; no swap, no zram --
;;; the CPU is too weak for compression to be a win.
;;;
;;;   guix system -L . build config/systems/nvidia-crt.scm
;;;   guix system -L . vm config/systems/nvidia-crt.scm
;;;   doas guix system -L . reconfigure config/systems/nvidia-crt.scm
;;;
;;; CHANGE-ME (disks): the disk setup is yours to fill in -- the
;;; root file system must be labelled "guix-root" and the EFI
;;; partition "EFI" as written, or change the labels in the
;;; transforms; and the LUKS UUID in (with-luks-root) must be
;;; replaced with the real one from `cryptsetup luksUUID`.  If
;;; this machine is BIOS-only, swap use-efi-bootloader for
;;; (use-bios-bootloader "/dev/sda") and drop the EFI file system.
;;;
;;; CHANGE-ME (CRT): the modeline in (with-crt-monitor) is a
;;; starting point -- 1024x768 @ 85 Hz, conservative sync ranges.
;;; It is a Trinitron, so it is multisync with broad ranges and
;;; no native resolution; the starting point is likely close,
;;; but check the manual before trusting it on real hardware.

;; Host name and user name are variables, on purpose: change
;; them here and the whole pipeline follows.  They are never
;; hardcoded anywhere else in this file.
(define %host-name "nvidia-crt")
(define %user-name "ajbeckett")

(use-modules (gnu)
             (gnu packages)
             (gnu services sddm)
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
 ;; Full hardened base, plus hardened SSH (key-only -- the key
 ;; is in (config users), wired in below).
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

 ;; --- users -------------------------------------------------------------
 (add-user (make-user %user-name))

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
 ;; see with-crt-monitor.
 (with-crt-monitor)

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
