;;; channels.scm --- channels for this project
;;;
;;; Copy (or symlink) this file to ~/.config/guix/channels.scm,
;;; then run `guix pull`.  Root needs it too: `doas guix system
;;; reconfigure` evaluates with root's Guix, so copy it to
;;; /root/.config/guix/channels.scm and `guix pull` as root as
;;; well, or reconfigure cannot find the (nongnu ...) modules
;;; even though the user's pull works.
;;;
;;; It is the ONLY place nonguix and guix-science-nonfree are
;;; introduced.  Every machine here currently needs nonguix
;;; (kernel/firmware/driver/Steam); the NVIDIA machines also
;;; need guix-science-nonfree for CUDA.  Keeping it in one file
;;; makes that tradeoff visible instead of buried in a config.
;;;
;;; Substitutes: neither channel's substitute server is wired
;;; into the system configs yet -- substitutes.nonguix.org and
;;; guix.bordeaux.inria.fr, with their signing keys, still need
;;; declaring via (with-peer-substitutes) in each machine file
;;; (authorize-key? defaults to #t, so a manual
;;; `guix archive --authorize` would be overwritten on
;;; reconfigure).  Until then those packages build locally.
;;; CHANGE-ME: add both URLs + keys from the channel READMEs.
;;;
;;; The xlibre channel (XLibre for the MATE machines) is
;;; Anthony's own, staged below, commented out.  It lives in
;;; its own repo (~/Projects/guix-xlibre) and packages
;;; xlibre-server and xlibre-input-libinput.  It replaced the
;;; third-party guix-xlibre channel, which could not be
;;; verified: its site served an expired certificate when
;;; checked (2026-12-10/11) and it publishes no channel
;;; introduction to authenticate against.  To switch XLibre
;;; on: uncomment the channel below (adjust the file:// path
;;; to wherever the checkout lives, or host the repo and add
;;; a signed introduction -- see that repo's README), run
;;; `guix pull`, build the packages, then uncomment
;;; (with-xlibre) in the MATE formed configs.  Note: a
;;; channel is a Git repo -- the checkout needs at least one
;;; commit before `guix pull` can clone it, and uncommitted
;;; edits are invisible to the pull.  Until then
;;; (config xlibre) cannot load, and the MATE machines
;;; run stock Xorg -- which is the safe default, not a silent
;;; fallback.
;;;
;;; nonguix is unofficial, has no security team of its own, and
;;; its substitutes come from substitutes.nonguix.org.  See
;;; DOCUMENTATION.org, "The FOSS / non-free tradeoff", before you
;;; decide a machine needs it.
;;;
;;; The introduction (commit + signing key) below was verified
;;; 2026-12-10 against the nonguix README itself
;;; (https://gitlab.com/nonguix/nonguix, Installation section).
;;; If `guix pull` ever complains about channel authentication,
;;; re-check it there before trusting any other copy.

(cons* (channel
        ;; CUDA toolkit for the NVIDIA machines (config gpu).
        ;; Introduction verified 2026-12-14 against the repo
        ;; README (codeberg.org/guix-science/guix-science-nonfree).
        ;; Substitutes: guix.bordeaux.inria.fr (authorize its
        ;; key per that README, or via with-peer-substitutes).
        (name 'guix-science-nonfree)
        (url "https://codeberg.org/guix-science/guix-science-nonfree.git")
        (introduction
         (make-channel-introduction
          "58661b110325fd5d9b40e6f0177cc486a615817e"
          (openpgp-fingerprint
           "CA4F 8CF4 37D7 478F DA05  5FD4 4213 7701 1A37 8446"))))
       (channel
        (name 'nonguix)
        (url "https://gitlab.com/nonguix/nonguix")
        (introduction
         (make-channel-introduction
          "897c1a470da759236cc11798f4e0a5f7d4d59fbc"
          (openpgp-fingerprint
           "2A39 3FFF 68F4 EF7A 3D29  12AF 6F51 20A0 22FB B2D5"))))
       ;; Staged, not live: our own xlibre channel, for XLibre
       ;; on the MATE machines.  Uncomment and adjust the path
       ;; to the checkout (see the header comment).  No
       ;; introduction while it is a local file:// checkout;
       ;; add one when the repo is hosted and commits are
       ;; signed -- the channel README walks through it.
       ;; (channel
       ;;  (name 'xlibre)
       ;;  (url "file:///home/ajbeckett/Projects/guix-xlibre"))
       %default-channels)
