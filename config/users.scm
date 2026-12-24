;;; config/users.scm --- the user, defined once
;;;
;;; The user is identical on every machine in this project, so the
;;; user is shared library code, defined here once -- name, groups,
;;; shell defaults, SSH key -- and every machine instantiation adds
;;; the same %ajbeckett account.  Machine particularities live in
;;; the instantiation files; the user is not one.
;;;
;;; The SSH public key lives here as %ajbeckett-ssh-key: a public
;;; key is meant to be shared, so keeping it in the repo is fine --
;;; the private key never goes anywhere near this project.  Note
;;; the key does NOT live on the user account: Guix's user-account
;;; record has no authorized-keys field (Manual, "User Accounts").
;;; Keys go to (with-hardened-ssh) in (config security).
;;;
;;; First boot: user-account's password defaults to #f, a locked
;;; password (Manual, User Accounts), and nothing here sets one
;;; -- a password in the repo would be a credential in git.
;;; SSH key login works immediately; graphical/TTY login and
;;; doas (password required) need a password set once, as root:
;;;   passwd ajbeckett
;;; (root's own password comes from the installer.)

(define-module (config users)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu packages)
  #:use-module (guix gexp)
  #:export (%user-name
            %ajbeckett
            %ajbeckett-ssh-key
            add-user
            make-user))

;;; The one user name, used by the account below, the SSH
;;; authorized-keys list, rootless Podman's subuids, and the
;;; build-mesh offload login -- one definition, so they cannot
;;; drift apart.
(define %user-name "ajbeckett")

(define %ajbeckett-ssh-key
  (plain-file "id_ed25519.pub"
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO+K/38MrQkVsrOGNdtNukPfdtLEeUeyBlNahkacarDz\n"))

(define (add-user account)
  "Return a transform adding the user-account ACCOUNT, and
declaring the supplementary group Guix does not: render is
not in %base-groups (gnu/system/shadow.scm), and an
undeclared supplementary group fails the system build
(2026-12-24, make vm).  Declaring them here, with the user,
keeps every machine identical."
  (lambda (os)
    (operating-system (inherit os)
      (users (cons account
                   (operating-system-users os)))
      ;; render only: rootless-podman-service-type declares
      ;; cgroup itself (duplicate warning, 2026-12-24).
      (groups (cons (user-group (name "render") (system? #t))
                    (operating-system-groups os))))))

(define* (make-user name
                     #:key
                     (comment name)
                     (group "users")
                     (home-directory (string-append "/home/" name))
                     (supplementary-groups '("wheel" "netdev" "audio"
                                             "video" "render" "dialout"
                                             "cgroup" "lp")))
  "Build a user-account for NAME.
Supplementary groups default to the set this project's user
needs everywhere: wheel/netdev/audio/video (the manual's own
example set), render (GPU compute, /dev/dri/renderD*), dialout
(serial ports, for Arduino work), cgroup (rootless Podman needs
it) and lp (Bluetooth over D-Bus on the laptops; harmless on
the desktops, and the user is identical on every machine, so
it is not conditional).  dialout and lp are in %base-groups;
cgroup is the group rootless-podman-service-type expects.
Verify with `getent group` at first boot, because a
supplementary group that does not exist fails activation.
Pass #:supplementary-groups '() for a plain account, or a
different list for a server user.  The #:home-directory
value is rebound to HOME-DIR before the record is built:
user-account's home-directory field is thunked (gnu/system/
accounts.scm), and a parameter named after a thunked field
resolved to the field's own value on Anthony's Guix -- the
add-services failure, 2026-12-22.  Here the defaults coincide
(/home/NAME either way), so the trap was invisible; an
explicit #:home-directory would have been dropped.  Hence
the let below: the keyword keeps its name for callers, the
record field is fed HOME-DIR."
  (let ((home-dir home-directory))
    (user-account
     (name name)
     (shell (file-append (specification->package "zsh")
                         "/bin/zsh"))
     (comment comment)
     (group group)
     (home-directory home-dir)
     (supplementary-groups supplementary-groups))))

;;; The user, identical on every machine.  Machine instantiations
;;; add exactly this: (add-user %ajbeckett).
(define %ajbeckett
  (make-user %user-name))
