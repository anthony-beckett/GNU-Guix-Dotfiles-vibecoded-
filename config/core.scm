;;; config/core.scm --- the pipeline: os -> os
;;;
;;; Every part of a system configuration is a function
;;;     operating-system -> operating-system
;;; A "formed" configuration is just a pipeline of those functions
;;; applied to the absolute minimum operating-system definition.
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
;;; file system, and the base services / packages / accounts.  Every
;;; real choice -- timezone, locale, desktop, users, extra services --
;;; is made by a transform, never here.  The root file system is a
;;; placeholder labelled "guix-root": a formed config replaces it
;;; with its own disk, via (set-root-file-system ...) in
;;; (config boot).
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

;;; (form . TRANSFORMS) -> operating-system
;;;
;;; Form a configuration: the bare minimum, transformed by each
;;; function in order.  This is the whole "formed configuration"
;;; idea in one definition.
;;;
;;;   (form (set-host-name "desktop")
;;;         (set-timezone "Australia/Adelaide")
;;;         with-kde-desktop)
(define (form . transforms)
  (apply-transforms %bare-minimum-os transforms))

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
;;;   (form with-kde-desktop (set-host-name "desktop"))
(define (compose-transforms . transforms)
  (lambda (os)
    (apply-transforms os transforms)))
