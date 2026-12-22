;;; config/nonguix.scm --- the non-free parts, kept separate
;;;
;;; DO NOT import this module from a config that does not need it.
;;; It imports (nongnu ...) modules, which only exist if the nonguix
;;; channel is configured (see channels.scm in this repo and
;;; DOCUMENTATION.org).  Without nonguix, any file importing this
;;; module will fail to load -- that is intentional, so a FOSS-only
;;; machine never accidentally pulls in non-free code.
;;;
;;; Why this file exists at all: FOSS as much as possible is the
;;; goal, but the hardware in this project will not do it alone.
;;;  * AMD Radeon graphics need amdgpu firmware (linux-firmware).
;;;  * NVIDIA graphics need the proprietary NVIDIA driver.
;;;  * Intel Wi-Fi on the ThinkPad needs iwlwifi firmware.
;;;  * CPU microcode updates are non-free blobs.
;;; linux-libre (Guix's default kernel) ships none of that, so on
;;; those machines 3D acceleration, Wi-Fi, or the GPU simply do
;;; not work.  The tradeoff is documented per-machine in
;;; DOCUMENTATION.org; this module is the mechanism, not the excuse.
;;;
;;; What nonguix is: an unofficial Guix channel packaging the
;;; standard Linux kernel, non-free firmware, and the NVIDIA
;;; driver -- software Guix itself cannot ship.  It has no security
;;; team of its own, and its substitutes come from substitutes.nonguix.org.

(define-module (config nonguix)
  #:use-module (gnu)
  #:use-module (gnu packages)
  #:use-module (gnu system)
  #:use-module (nongnu packages linux)
  #:use-module (nongnu packages firmware)
  #:use-module (nongnu packages nvidia)
  #:use-module (nongnu system linux-initrd)
  #:use-module (nonguix transformations)
  #:export (use-nonguix-kernel
            use-iwlwifi-firmware-only
            with-nvidia
            with-steam))

(define (use-nonguix-kernel)
  "Return a transform switching to the standard Linux kernel
(from nonguix), with microcode in the initrd and the full
linux-firmware set.  Use this on the Radeon gaming PC, the
NVIDIA machines, and any machine whose Wi-Fi / GPU needs
firmware.  Do not use it on a machine that can run linux-libre."
  (lambda (os)
    (operating-system (inherit os)
      (kernel linux)
      (initrd microcode-initrd)
      (firmware (cons linux-firmware %base-firmware)))))

(define (use-iwlwifi-firmware-only)
  "Return a transform adding only the iwlwifi firmware (Intel
Wi-Fi) to the base firmware.  WARNING, learned 2026-12-20:
this does NOT enable Intel Wi-Fi on linux-libre -- the libre
kernel is deblobbed, the iwlwifi firmware-loading path is
removed, and it will not load the firmware even with the
files present.  Intel Wi-Fi (and Intel Bluetooth firmware)
needs the non-libre kernel: use-nonguix-kernel, which the
ThinkPad now uses.  This transform is only useful paired
with a non-libre kernel as a smaller-than-linux-firmware
alternative.  Fully FOSS Wi-Fi means Ethernet, or a USB
adapter with free firmware (ath9k)."
  (lambda (os)
    (operating-system (inherit os)
      (firmware (cons* iwlwifi-firmware
                       (operating-system-firmware os))))))

(define* (with-nvidia #:key (driver nvda-580) (configure-xorg? #f))
  "Return a transform applying the proprietary NVIDIA driver to
the operating system, via nonguix's transformation.
DRIVER defaults to nvda-580, which still supports the GTX 1060
(Pascal).  If a future driver drops Pascal, switch to the last
branch that supports it (nvda-470 is the legacy branch) -- and
note that a legacy branch gets no new features and, eventually,
no security updates, so that is a real tradeoff, not a free fix.
The Alienware laptop uses the same driver branch as the GTX 1060
desktop, per Anthony, so both formed configs call this with
the same driver.

CONFIGURE-XORG? is passed through to nonguix, where it defaults
to #f -- and #f means the X server is NOT told about the NVIDIA
module.  An Xorg display manager therefore needs it set: #t
means %desktop-services (whose login manager is GDM), and a
custom display manager passes its service type instead.  Every
machine here runs SDDM and GDM is removed, so the CRT desktop
(MATE + SDDM on X11) passes sddm-service-type.  A pure-Wayland
machine (the Alienware: Plasma + SDDM on Wayland) leaves it
#f; kernel mode setting, which Wayland needs, is already
nonguix's default.

Mechanism, verified by reading nonguix's
nonguix/transformations.scm and Guix's gnu/services/xorg.scm
(2026-12-13): the transformation does not modify the display
manager's record.  It adds an extension service,
(set-xorg-configuration (xorg-configuration (modules (list
driver)) (drivers '("nvidia"))) configure-xorg?), and Guix's
handle-xorg-configuration merges that into SDDM's existing
xorg-configuration -- modules/drivers/extra-config appended,
server taken from whichever config sets a non-default one.
So the CRT modeline and the XLibre server survive it, and
the default Xorg modules stay (the extension sets modules
explicitly, so no defaults are re-added).  Still unbuilt on
Guix; the VM check in DOCUMENTATION.org §16 stands.

Ordering matters, twice over.  Apply this AFTER the desktop
profile: (use-desktop-services) replaces the service list
wholesale, so an NVIDIA service or Xorg configuration added
before it is discarded, not merged.  Apply it after the
packages too, as late in the pipeline as the X transforms
allow: the transformation grafts mesa -> nvda in what it can
see, and packages added after it are not grafted."
  (nonguix-transformation-nvidia #:driver driver
                                 #:configure-xorg? configure-xorg?))

(define* (with-steam #:key (package-name "steam"))
  "Return a transform adding Steam (from nonguix) to the global
profile.  PACKAGE-NAME is "steam" on a mesa machine; on an
NVIDIA machine pass the per-driver variant nonguix publishes
(e.g. "steam-nvidia@580"), which carries the driver support
the container needs -- plain steam there contradicts upstream
guidance.  Steam is non-free, and in nonguix it runs in a Guix
container: games install under ~/.local/share/guix-sandbox-home,
and an extra drive for a Steam library can be shared into the
container with GUIX_SANDBOX_EXTRA_SHARES=/some/other/drive.
On a Radeon machine Steam uses mesa, so no NVIDIA graft is
needed; on an NVIDIA machine, apply the NVIDIA transformation
to the steam package as well (see DOCUMENTATION.org)."
  (lambda (os)
    (operating-system (inherit os)
      (packages (cons (specification->package package-name)
                      (operating-system-packages os))))))
