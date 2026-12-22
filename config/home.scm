;;; config/home.scm --- Guix Home, the same functional way
;;;
;;; The system configs are pipelines of operating-system ->
;;; operating-system functions.  Home configs are the same idea
;;; one level down: pipelines of home-environment ->
;;; home-environment functions, formed with (form-home ...).
;;; Same rules: one transform changes as little as possible,
;;; profiles are composed transforms, a "formed" home is a
;;; pipeline plus the bare minimum.
;;;
;;;   guix home -L ~/Projects/Guix reconfigure \
;;;     ~/Projects/Guix/config/home/ajbeckett.scm
;;;
;;; Dotfiles live in files/ (plain layout: the tree is
;;; installed as-is into $HOME on `guix home reconfigure`).
;;; That directory is yours to fill -- see its README.org.  This
;;; repo lives at ~/Projects/Guix (Anthony, 2026-12-13), and
;;; the formed home passes (with-home-dotfiles) the absolute
;;; path under it, so nothing depends on the working directory.
;;;
;;; Honest limits: this is the skeleton, not a finished dotfile
;;; collection -- no dotfiles of Anthony's were available to put
;;; in it.  What it does give you is the pipeline shape, bash
;;; managed by Guix Home (so its scripts get sourced properly),
;;; and the dotfiles directory wired in, so adding a file is
;;; just dropping it in files/ and reconfiguring.

(define-module (config home)
  #:use-module (gnu home)
  #:use-module (gnu home services)
  #:use-module (gnu home services shells)
  #:use-module (gnu home services dotfiles)
  #:use-module (gnu services)
  #:use-module (srfi srfi-1)
  #:export (%bare-minimum-home
            form-home
            apply-home-transforms
            compose-home-transforms
            add-home-packages
            add-home-service
            with-home-bash
            with-home-dotfiles))

(define %bare-minimum-home
  (home-environment
   (packages '())
   (services %base-home-services)))

(define (apply-home-transforms home transforms)
  "Apply TRANSFORMS to HOME, left to right, in list order."
  (fold (lambda (transform acc)
          (transform acc))
        home
        transforms))

(define (form-home . transforms)
  "Form a home environment: the bare minimum, transformed by
each function in order.  The home equivalent of (form ...)."
  (apply-home-transforms %bare-minimum-home transforms))

(define (compose-home-transforms . transforms)
  "Bundle several home transforms into one reusable transform."
  (lambda (home)
    (apply-home-transforms home transforms)))

(define (add-home-packages . packages)
  "Return a transform adding PACKAGES to the home profile."
  (lambda (home)
    (home-environment (inherit home)
      (packages (append packages
                        (home-environment-packages home))))))

(define (add-home-service service)
  "Return a transform adding SERVICE to the home environment.
Uses home-environment-user-services, not
home-environment-services: the latter appends Guix's essential
home services, and storing that back duplicates them (the
same trap as operating-system-services; see (config
services))."
  (lambda (home)
    (home-environment (inherit home)
      (services (cons service
                      (home-environment-user-services home))))))

(define (with-home-bash)
  "Return a transform managing bash through Guix Home, with
Guix's defaults.  Manage the shell with Guix Home -- otherwise
its scripts do not get sourced reliably, and you end up
sourcing them by hand."
  (add-home-service
   (service home-bash-service-type
            (home-bash-configuration
             (guix-defaults? #t)))))

(define* (with-home-dotfiles #:key
source-directory
                              (directory "files")
                              (layout 'plain))
  "Return a transform deploying the dotfiles in DIRECTORY,
resolved relative to SOURCE-DIRECTORY ('plain layout: the
tree is installed as-is into $HOME).  SOURCE-DIRECTORY must
be set explicitly: home-dotfiles-configuration otherwise
resolves DIRECTORY relative to where the configuration form
appears -- this file, in config/ -- which is not where the
dotfiles live.  The formed home passes %dotfiles-repo.
README.org is excluded so files/README.org does not land in
$HOME; the rest of Guix's default exclusions are kept.
Drop a file in files/, run `guix home reconfigure`, and it
appears in $HOME; Guix Home backs up anything already there
that would clash."
  (unless source-directory
    (error "with-home-dotfiles: #:source-directory is required"))
  (add-home-service
   (service home-dotfiles-service-type
            (home-dotfiles-configuration
             (source-directory source-directory)
             (directories (list directory))
             (layout layout)
             (excluded '(".*~" ".*\\.swp" "/\\.git/.*"
                         "\\.gitignore" "README\\.org"))))))
