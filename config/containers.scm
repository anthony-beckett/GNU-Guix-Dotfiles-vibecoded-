;;; config/containers.scm --- Podman, for containers
;;;
;;; Rootless Podman, the way the Guix manual documents it: the
;;; service sets up subordinate UIDs/GIDs for one named user, and
;;; an iptables service so containers can share ports.  The user
;;; also needs the "cgroup" supplementary group -- see
;;; (config users), which adds it by default.
;;;
;;; Flatpak and Distrobox are not services -- they are packages,
;;; added to the formed configs' package lists.  Flatpak also
;;; needs a remote before it is useful; that is a per-user
;;; command, run once after first login:
;;;   flatpak remote-add --user --if-not-exists flathub \
;;;     https://dl.flathub.org/repo/flathub.flatpakrepo
;;; (see DOCUMENTATION.org).  Distrobox runs on top of Podman, so
;;; it needs with-podman in the same config.
;;;
;;; Honest limits: rootless Podman needs unprivileged user
;;; namespaces, which this project deliberately does NOT disable
;;; (see the security module's header comment -- disabling them
;;; would break the Guix daemon itself).  The iptables service
;;; sits alongside the nftables firewall; it is there for
;;; Podman port forwarding.  Its default ruleset is
;;; accept-all, NOT empty (manual, iptables-configuration).
;;; Verified in Guix master gnu/services/networking.scm
;;; (2026-12-14): the two services do not conflict at the Guix
;;; service level (distinct provisions, both extend
;;; shepherd-root), and rootless-podman-service-type itself
;;; does not require iptables -- that requirement is from the
;;; manual's example.  The remaining risk is ordering:
;;; iptables-restore flushes the filter table on start/stop
;;; and nftables' stop is `nft flush ruleset`, so either can
;;; wipe the other's rules; container networking under the
;;; nftables default-drop input chain is a first-boot check,
;;; not a settled fact.  Prerequisites (dbus, elogind, a DHCP
;;; client) come from the desktop profile in every formed
;;; config here; with-podman does not provide them itself.

(define-module (config containers)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu system accounts)
  #:use-module (gnu services containers)
  #:use-module (gnu services networking)
  #:use-module (config core)
  #:use-module (config services)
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
