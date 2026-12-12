;;; functional-os/users.scm --- user accounts as transforms
;;;
;;; The only user in this project is ajbeckett, on every machine.
;;; His SSH public key lives here as %ajbeckett-ssh-key: a public
;;; key is meant to be shared, so keeping it in the repo is fine --
;;; the private key never goes anywhere near this project.

(define-module (functional-os users)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (guix gexp)
  #:export (%ajbeckett-ssh-key
            add-user
            make-user))

(define %ajbeckett-ssh-key
  (plain-file "id_ed25519.pub"
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO+K/38MrQkVsrOGNdtNukPfdtLEeUeyBlNahkacarDz"))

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
                     (authorized-keys '())
                     (supplementary-groups '("wheel" "netdev" "audio"
                                             "video" "dialout" "cgroup")))
  "Build a user-account for NAME.
AUTHORIZED-KEYS is a list of file-like objects holding SSH
public keys -- pass (list %ajbeckett-ssh-key) for ajbeckett.
Supplementary groups default to the usual desktop set, plus
\"dialout\" (serial ports, for Arduino work) and \"cgroup\"
(rootless Podman needs it).  Laptops add \"lp\" on top, for
Bluetooth -- see the laptop formed configs.  Pass
#:supplementary-groups '() for a plain account, or a different
list for a server user."
  (user-account
   (name name)
   (comment comment)
   (group group)
   (home-directory home-directory)
   (authorized-keys authorized-keys)
   (supplementary-groups supplementary-groups)))
