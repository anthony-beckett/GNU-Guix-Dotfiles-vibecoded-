;;; homes/ajbeckett.scm --- FORMED: ajbeckett's Guix Home
;;;
;;; The home environment for every machine in this project:
;;; bash managed by Guix Home, and dotfiles from homes/dotfiles/
;;; (plain layout -- the tree is installed as-is into $HOME).
;;;
;;; This repo -- the dotfiles -- lives at ~/Projects/Guix on
;;; every machine (Anthony, 2026-12-13).  The dotfiles directory
;;; below is therefore an absolute path under %dotfiles-repo,
;;; so `guix home` does not depend on the working directory:
;;;
;;;   guix home -L ~/Projects/Guix reconfigure \
;;;     ~/Projects/Guix/homes/ajbeckett.scm
;;;
;;; or, from the repo root, `make home`.  System packages
;;; (Emacs, Librewolf, the dev tools, LaTeX, Arduino) live in
;;; the system configs, not here -- the home profile is for
;;; things that belong to the user, not the machine.  Add
;;; home-only packages with (add-home-packages ...) in the
;;; pipeline below.

(use-modules (functional-os home))

;;; Where this repo is checked out.  One variable, changed here
;;; only -- never hardcode the path in the pipeline.
(define %dotfiles-repo "/home/ajbeckett/Projects/Guix")

(form-home
 ;; --- shell ---------------------------------------------------------
 ;; Bash, with Guix's defaults.  Guix Home makes sure its
 ;; scripts get sourced; managing the shell anywhere else is
 ;; how you end up sourcing things by hand.
 (with-home-bash)

 ;; --- dotfiles --------------------------------------------------------
 ;; ~/Projects/Guix/homes/dotfiles/ is deployed as-is into
 ;; $HOME.  It is empty except for its README right now -- drop
 ;; your files in there (see homes/dotfiles/README.md) and
 ;; reconfigure.
 (with-home-dotfiles
  #:directory (string-append %dotfiles-repo "/homes/dotfiles")))
