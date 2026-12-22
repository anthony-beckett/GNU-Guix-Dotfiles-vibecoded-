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
  "Return a transform adding the user-account ACCOUNT."
  (lambda (os)
    (operating-system (inherit os)
      (users (cons account
                   (operating-system-users os))))))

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
different list for a server user."
  (user-account
   (name name)
   (comment comment)
   (group group)
   (home-directory home-directory)
   (supplementary-groups supplementary-groups)))

;;; The user, identical on every machine.  Machine instantiations
;;; add exactly this: (add-user %ajbeckett).
(define %ajbeckett
  (make-user %user-name))
