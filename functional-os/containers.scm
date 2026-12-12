;;; functional-os/containers.scm --- Podman, for containers
;;;
;;; Rootless Podman, the way the Guix manual documents it: the
;;; service sets up subordinate UIDs/GIDs for one named user, and
;;; an iptables service so containers can share ports.  The user
;;; also needs the "cgroup" supplementary group -- see
;;; (functional-os users), which adds it by default.
;;;
;;; Flatpak and Distrobox are not services -- they are packages,
;;; added to the formed configs' package lists.  Flatpak also
;;; needs a remote before it is useful; that is a per-user
;;; command, run once after first login:
;;;   flatpak remote-add --user --if-not-exists flathub \
;;;     https://dl.flathub.org/repo/flathub.flatpakrepo
;;; (see DOCUMENTATION.md).  Distrobox runs on top of Podman, so
;;; it needs with-podman in the same config.
;;;
;;; Honest limits: rootless Podman needs unprivileged user
;;; namespaces, which this project deliberately does NOT disable
;;; (see the security module's header comment -- disabling them
;;; would break the Guix daemon itself).  The iptables service
;;; sits alongside the nftables firewall; it is there for
;;; Podman port forwarding, with a default (empty) ruleset.

(define-module (functional-os containers)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu system accounts)
  #:use-module (gnu services containers)
  #:use-module (gnu services networking)
  #:use-module (functional-os core)
  #:use-module (functional-os services)
  #:export (with-podman))

(define* (with-podman #:key (user "ajbeckett"))
  "Return a transform adding rootless Podman for USER: the
podman service with subordinate UIDs/GIDs for that user, plus
the iptables service Podman needs to share container ports.
USER must be the same name the formed config gives to
(make-user ...), or Podman will have subuids for a user that
does not exist."
  (compose-transforms
   (add-service (service iptables-service-type))
   (add-service
    (service rootless-podman-service-type
             (rootless-podman-configuration
              (subuids (list (subid-range (name user))))
              (subgids (list (subid-range (name user)))))))))
