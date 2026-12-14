;;; config/users.scm --- user accounts as transforms
;;;
;;; The only user in this project is ajbeckett, on every machine.
;;; His SSH public key lives here as %ajbeckett-ssh-key: a public
;;; key is meant to be shared, so keeping it in the repo is fine --
;;; the private key never goes anywhere near this project.

(define-module (config users)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (guix gexp)
  #:export (%ajbeckett-ssh-key
            add-user
            make-user))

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
                                             "video" "render" "dialout" "cgroup")))
  "Build a user-account for NAME.
SSH authorized keys do not live on the user account -- Guix's
user-account record has no such field.  They go to
(with-hardened-ssh) in (config security) instead.
Supplementary groups default to the usual desktop set, plus
\"dialout\" (serial ports, for Arduino work) and \"cgroup\"
(rootless Podman needs it).  Laptops add \"lp\" on top, for
Bluetooth -- see the laptop formed configs.  wheel/netdev/
audio/video are the manual's own example set; dialout, cgroup
and lp are assumed provided by %base-groups or the relevant
services -- verify with `getent group` at first boot, because
a supplementary group that does not exist fails activation.  Pass
#:supplementary-groups '() for a plain account, or a different
list for a server user."
  (user-account
   (name name)
   (comment comment)
   (group group)
   (home-directory home-directory)
   (supplementary-groups supplementary-groups)))
