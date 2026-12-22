;;; config/xlibre.scm --- XLibre instead of Xorg, for X sessions
;;;
;;; XLibre is the X.Org fork, and it is NOT in Guix's own
;;; channel.  It comes from Anthony's own channel, guix-xlibre
;;; (~/Projects/guix-xlibre, its own repo), which packages
;;; xlibre-server and xlibre-input-libinput by inheriting
;;; Guix's xorg-server and xf86-input-libinput definitions.
;;;
;;; Why our own channel: the third-party guix-xlibre channel
;;; could not be verified -- its site served an expired
;;; certificate when checked (2026-12-10/11), and it publishes
;;; no channel introduction, so `guix pull' would have no
;;; trust anchor to authenticate against even with a working
;;; site.  The securityops channel ships XLibre with a
;;; verifiable introduction, but it is a whole personal
;;; channel (curated apps, a pinned Guix, a nonguix
;;; dependency) to pull in for one X server, with unconfirmed
;;; compatibility.  XLibre itself is free software, so
;;; packaging it ourselves was the honest route.  See the
;;; channel's README for the full reasoning and status.
;;;
;;; This module imports (xlibre) from that channel, so loading
;;; this file without the channel in channels.scm fails --
;;; that is deliberate: a config that silently fell back to
;;; Xorg would be worse than one that refuses to load.
;;;
;;; Where it applies: MATE machines only.  Their login manager
;;; is SDDM on X11 (the KDE machines run SDDM on Wayland), and
;;; they are the X11 machines.  It does NOT apply
;;; to the KDE machines: they run Wayland, X applications
;;; there go through XWayland, and there is no X server to
;;; replace.
;;;
;;; The driver rule: XLibre's module ABIs differ from Xorg's,
;;; and drivers must be built against XLibre or the server can
;;; crash.  So (with-xlibre) does not just swap the server
;;; package: it also replaces Guix's default module set
;;; (%default-xorg-modules -- vesa, fbdev, nouveau, ati,
;;; libinput, and friends, all built for the Xorg ABI) with
;;; xlibre-input-libinput from our channel.  The modesetting
;;; driver is built into the server, so Intel/AMD hardware
;;; needs no separate video driver.  Modules that are not part
;;; of Guix's default set are kept -- in particular the
;;; proprietary NVIDIA module nonguix adds on the CRT desktop,
;;; which XLibre supports (v570 and newer, so the 580 branch)
;;; without IgnoreABI since 25.0.0.16.
;;;
;;; How to switch it on: add our channel to channels.scm (the
;;; staged entry there points at the local checkout), run
;;; `guix pull`, build the packages
;;; (`guix build xlibre-server xlibre-input-libinput`), then
;;; add (config xlibre) to the MATE formed configs'
;;; imports and uncomment their (with-xlibre) lines.  Test in
;;; a VM before reconfiguring a real machine.  Until then the
;;; MATE machines run stock Xorg -- see DOCUMENTATION.org §7.2.

(define-module (config xlibre)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu services)
  #:use-module (rnrs records procedural)
  #:use-module (gnu services sddm)
  #:use-module (gnu services xorg)
  #:use-module (srfi srfi-1)
  #:use-module (xlibre)
  #:export (with-xlibre))

(define (with-xlibre)
  "Return a transform replacing Xorg with XLibre in SDDM's X
server configuration: the server package becomes
xlibre-server, and Guix's default Xorg-ABI driver modules
are replaced with xlibre-input-libinput (modules outside
Guix's default set, such as the proprietary NVIDIA module,
are kept; extra-config, such as the CRT modeline, is
inherited).  Apply after the desktop profile -- it modifies
sddm-service-type, which the desktop profiles add.

This one must modify SDDM's record in place, unlike
(with-crt-monitor): Guix's set-xorg-configuration extension
only merges (appending modules), so it cannot REMOVE the
default Xorg-ABI modules.  Reading the existing
xorg-configuration back out needs a workaround, verified
2026-12-13 against gnu/services/sddm.scm: the accessor is
named sddm-configuration-xorg and (gnu services sddm) does
not export it (only the constructor, predicate, and service
type are public).  So use the same generic record-accessor
trick Guix's own handle-xorg-configuration uses.  Extension
services added by other transforms -- NVIDIA's module and
driver, the CRT modeline -- merge into this record
afterwards and survive: the merge appends their list fields
and keeps this non-default server.  Requires our
guix-xlibre channel; see the header comment."
  (lambda (os)
    (operating-system (inherit os)
      (services
       (modify-services (operating-system-user-services os)
         (sddm-service-type config =>
           (sddm-configuration
            (inherit config)
            (xorg-configuration
             ;; record-accessor takes a field index, not a name.
             (let* ((rtd (record-type-descriptor config))
                    (index (list-index
                            (lambda (name)
                              (eq? name 'xorg-configuration))
                            (vector->list
                             (record-type-field-names rtd))))
                    (xorg ((record-accessor rtd index) config)))
               (xorg-configuration
                (inherit xorg)
                (server xlibre-server)
                (modules
                 (cons xlibre-input-libinput
                       (remove (lambda (module)
                                 (memq module
                                       %default-xorg-modules))
                               (xorg-configuration-modules
                                xorg))))))))))))))
