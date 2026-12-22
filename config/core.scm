;;; config/core.scm --- the pipeline: os -> os
;;;
;;; Every shared part of a system configuration is a function
;;;     operating-system -> operating-system
;;; A machine instantiation file (config/systems/*.scm) defines
;;; that machine's particularities literally -- host name, storage,
;;; bootloader, kernel arguments -- as a base operating-system
;;; definition, then passes that definition through a pipeline of
;;; these functions, in the same file.  Guix builds that file.
;;;
;;; No modules, no inheritance soup.  Functions compose, reorder,
;;; and can be tested in isolation: give one an operating-system,
;;; check what comes back.

(define-module (config core)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (srfi srfi-1)
  #:export (%bare-minimum-os
            apply-transforms
            form
            compose-transforms))

;;; The absolute minimum operating-system definition.
;;;
;;; Only what Guix itself demands: a host name, a bootloader, a root
;;; file system, and the base services / packages / accounts.  A
;;; machine instantiation inherits this and overrides every field
;;; that is particular to that machine (host name, timezone, locale,
;;; keyboard layout, bootloader, mapped devices, file systems,
;;; swap, kernel arguments) with literal definitions in its own
;;; file.  Shared policy -- desktop, hardening, containers, the
;;; build mesh -- is added by pipeline transforms, never here.
;;; The root file system and bootloader below are placeholders a
;;; machine definition always replaces; they exist so this record
;;; is a valid operating-system on its own (the tests use it).
(define %bare-minimum-os
  (operating-system
    (host-name "guix")
    (timezone "Etc/UTC")
    (locale "en_US.utf8")
    (keyboard-layout (keyboard-layout "us"))
    (bootloader (bootloader-configuration
                 (bootloader grub-bootloader)
                 (targets '("/dev/sda"))))
    (file-systems (cons (file-system
                         (device (file-system-label "guix-root"))
                         (mount-point "/")
                         (type "ext4"))
                        %base-file-systems))
    (users %base-user-accounts)
    (packages %base-packages)
    (services %base-services)))

;;; (apply-transforms OS TRANSFORMS) -> operating-system
;;;
;;; Apply TRANSFORMS to OS, left to right, in list order.  This is
;;; the only place a pipeline is ever "run": everything else just
;;; builds the list.
(define (apply-transforms os transforms)
  (fold (lambda (transform acc)
          (transform acc))
        os
        transforms))

;;; (form BASE . TRANSFORMS) -> operating-system
;;;
;;; Form a configuration: BASE -- a machine's own definition, from
;;; its instantiation file -- transformed by each function in
;;; order.  This is the whole "formed configuration" idea in one
;;; definition.
;;;
;;;   (form %cyberia
;;;         with-kde-desktop
;;;         (with-hardened-base #:tier 'gaming
;;;                             #:lan-subnet %lan-subnet))
(define (form base . transforms)
  (apply-transforms base transforms))

;;; (compose-transforms . TRANSFORMS) -> (operating-system -> operating-system)
;;;
;;; Bundle several transforms into one transform, so a whole
;;; "profile" (e.g. a desktop, a server, a laptop) is itself a
;;; single reusable function that can be dropped into any pipeline.
;;;
;;;   (define with-kde-desktop
;;;     (compose-transforms (use-desktop-services)
;;;                         (remove-service gdm-service-type)
;;;                         (with-kde)
;;;                         (with-sddm #:display-server "wayland"
;;;                                    #:theme "breeze")))
;;;   (form %cyberia with-kde-desktop)
(define (compose-transforms . transforms)
  (lambda (os)
    (apply-transforms os transforms)))
