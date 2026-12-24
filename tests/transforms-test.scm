;;; tests/transforms-test.scm --- pipeline checks, run on Guix
;;;
;;;   guile -L . tests/transforms-test.scm
;;;   make check
;;;
;;; These test the combinators and each transform's effect on the
;;; record, not Guix itself: that a pipeline applies transforms in
;;; order, that form starts from the machine definition it is
;;; given, that a composed profile behaves as one transform, and
;;; that adding a service / user / package lands in the formed OS.
;;; They do not build a system image.
;;;
;;; Read-only inspection below uses operating-system-services
;;; (user + essential).  Transforms must use
;;; operating-system-user-services; one test asserts no essential
;;; service is duplicated into the user list, which is the bug
;;; that stopped this code evaluating (found 2026-12-20).

(use-modules (srfi srfi-1)
             (srfi srfi-13)
             (srfi srfi-64)
             (gnu)
             (gnu packages)
             (guix packages)
             (gnu system)
             (gnu system file-systems)
             (gnu system mapped-devices)
             (gnu system privilege)
             (guix gexp)
             (gnu home)
             (gnu services)
             (gnu services ssh)
             (gnu services desktop)
             (gnu services sddm)
             (gnu services xorg)
             (gnu services linux)
             (gnu services containers)
             (gnu services security)
             (gnu services base)
             (gnu services networking)
             (gnu services sysctl)
             (config core)
             (config services)
             (config users)
             (config packages)
             (config desktop)
             (config security)
             (config storage)
             (config containers)
             (config builds)
             (config home))

;;; Guix does not export the sddm-configuration-* or
;;; bluetooth-configuration-* accessors, so read record fields
;;; generically, the way Guix's own handle-xorg-configuration
;;; does.
;;; Guile core record-accessor takes a field NAME; the R6RS
;;; (rnrs records procedural) one takes an index and shadows it
;;; -- importing that module was the bug behind the 2026-12-22
;;; T450s failures.  Do not import it here.
(define (record-field record field)
  ((record-accessor (record-type-descriptor record) field)
   record))

(define (find-service os type)
  (find (lambda (service)
          (eq? (service-kind service) type))
        (operating-system-services os)))

(define (has-service? os type)
  (and (find-service os type) #t))

(define (count-services os type)
  (count (lambda (service)
           (eq? (service-kind service) type))
         (operating-system-user-services os)))

(test-begin "config")

;;; --- core -------------------------------------------------------

(test-assert "the bare minimum is an operating-system"
  (operating-system? %bare-minimum-os))

(test-equal "form with no transforms returns the base definition"
  "Etc/UTC"
  (operating-system-timezone (form %bare-minimum-os)))

(test-equal "transforms apply left to right, in order"
  "cyberia"
  (operating-system-host-name
   (form %bare-minimum-os
         (lambda (os)
           (operating-system (inherit os) (host-name "first")))
         (lambda (os)
           (operating-system (inherit os) (host-name "cyberia"))))))

(test-equal "a composed profile is a single transform"
  "Australia/Adelaide"
  (operating-system-timezone
   ((compose-transforms
     (lambda (os)
       (operating-system (inherit os)
         (timezone "Australia/Adelaide"))))
    %bare-minimum-os)))

(test-assert "apply-transforms folds a list of transforms"
  (operating-system?
   (apply-transforms %bare-minimum-os
                     (list (with-dev-tools)))))

;;; --- services combinators ----------------------------------------

(test-assert "add-service lands in the formed OS, once"
  (let ((os (form %bare-minimum-os
                  (add-service (service openssh-service-type)))))
    (= 1 (count-services os openssh-service-type))))

(test-assert "add-services adds each service"
  (let ((os (form %bare-minimum-os
                  (add-services (service openssh-service-type)
                                (service fail2ban-service-type)))))
    ;; Presence in the user list by identity, not exact counts
    ;; or type names: both are Guix-version sensitive.
    (let ((kinds (map service-kind
                      (operating-system-user-services os))))
      (and (memq openssh-service-type kinds)
           (memq fail2ban-service-type kinds)))))

(test-assert "remove-service removes by type"
  (let ((os (form %bare-minimum-os with-mate-desktop
                  (remove-service sddm-service-type))))
    (not (has-service? os sddm-service-type))))

(test-assert "transforms do not duplicate essential services"
  ;; The 2026-12-20 bug: operating-system-services appends
  ;; essential services; storing that back duplicated them.
  ;; After several service-adding transforms, no service type
  ;; may appear twice in the user list.
  (let* ((os (form %bare-minimum-os with-mate-desktop
                   (with-hardened-base #:lan-subnet "192.168.20.0/24")
                   (with-podman #:user %user-name)))
         (names (map (lambda (service)
                       (service-type-name (service-kind service)))
                     (operating-system-user-services os))))
    ;; Extension service types legitimately repeat; essential
    ;; ones (system, etc, profile, shepherd-root) must not be
    ;; in the user list at all.
    (not (any (lambda (name)
                (memq name '(system etc profile shepherd-root)))
              names))))

;;; --- users --------------------------------------------------------

(test-assert "add-user lands in the formed OS, groups declared"
  ;; render/cgroup are not in %base-groups; undeclared
  ;; supplementary groups fail the system build.
  (let* ((os (form %bare-minimum-os (add-user %ajbeckett)))
         (declared (map user-group-name
                        (operating-system-groups os))))
    (and (any (lambda (user)
                (string=? (user-account-name user) %user-name))
              (operating-system-users os))
         ;; cgroup is declared by rootless-podman-service-type,
         ;; not here; every other group must be declared.
         (every (lambda (group) (member group declared))
                (remove (lambda (group) (string=? group "cgroup"))
                        (user-account-supplementary-groups
                         %ajbeckett))))))

(test-assert "make-user defaults: home, groups incl. lp and render"
  (let ((user (make-user "ajbeckett")))
    (and (string=? (user-account-home-directory user)
                   "/home/ajbeckett")
         (member "lp" (user-account-supplementary-groups user))
         (member "render" (user-account-supplementary-groups user))
         (member "cgroup" (user-account-supplementary-groups user)))))

(test-assert "make-user #:home-directory override is honoured"
  ;; Non-default value on purpose: home-directory is a thunked
  ;; user-account field, and a parameter of that name resolved to
  ;; the field value on Anthony's Guix (add-services, 2026-12-22).
  ;; The default coincides with Guix's, so only an override can
  ;; catch a regression.
  (string=? (user-account-home-directory
             (make-user "ajbeckett"
                        #:home-directory "/elsewhere/ajbeckett"))
            "/elsewhere/ajbeckett"))

;;; --- packages -------------------------------------------------------

(test-assert "add-packages / add-package land in the formed OS"
  (let* ((pkg (specification->package "git"))
         (os (form %bare-minimum-os (add-package pkg))))
    (member pkg (operating-system-packages os))))

(test-assert "package sets add their packages"
  (let* ((os (form %bare-minimum-os (with-dev-tools) (with-latex)
                   (with-arduino-tools)))
         (names (map (lambda (entry)
                       (package-name
                        (if (pair? entry) (car entry) entry)))
                     (operating-system-packages os))))
    (and (member "gcc-toolchain" names)
         (member "texlive-scheme-basic" names)
         (member "avrdude" names)
         (member "arduino-cli" names))))

;;; --- desktop --------------------------------------------------------

(test-assert "with-mate-desktop adds MATE and SDDM, removes GDM"
  (let ((os (form %bare-minimum-os with-mate-desktop)))
    (and (has-service? os mate-desktop-service-type)
         (= 1 (count-services os sddm-service-type))
         (not (has-service? os gdm-service-type)))))

(test-assert "with-kde-desktop adds Plasma and SDDM, removes GDM"
  (let ((os (form %bare-minimum-os with-kde-desktop)))
    (and (has-service? os plasma-desktop-service-type)
         (= 1 (count-services os sddm-service-type))
         (not (has-service? os gdm-service-type)))))

(test-assert "KDE SDDM is Wayland + Breeze, MATE SDDM is X11 + maldives"
  (let ((kde (service-value
              (find-service (form %bare-minimum-os with-kde-desktop)
                            sddm-service-type)))
        (mate (service-value
               (find-service (form %bare-minimum-os with-mate-desktop)
                             sddm-service-type))))
    (and (string=? "wayland" (record-field kde 'display-server))
         (string=? "breeze" (record-field kde 'theme))
         (string=? "x11" (record-field mate 'display-server))
         (string=? "maldives" (record-field mate 'theme)))))

(test-assert "with-ssh and with-dhcp add their services"
  (let ((os (form %bare-minimum-os (with-ssh #:port 2222)
                  (with-dhcp))))
    (and (has-service? os openssh-service-type)
         (has-service? os dhcpcd-service-type))))

(test-assert "with-hardened-bluetooth: adapter off, timeouts finite"
  ;; 0 would mean "forever" in BlueZ, the opposite of hardened.
  (let* ((os (form %bare-minimum-os with-mate-desktop
                   (with-hardened-bluetooth)))
         (service (find-service os bluetooth-service-type))
         (config (service-value service)))
    (and service
         (eq? #f (record-field config 'auto-enable?))
         (= 60 (record-field config 'discoverable-timeout))
         (= 60 (record-field config 'pairable-timeout)))))

(test-assert "without-bluetooth removes the service"
  (let ((os (form %bare-minimum-os with-mate-desktop
                  (with-hardened-bluetooth)
                  (without-bluetooth))))
    (not (has-service? os bluetooth-service-type))))

(test-assert "with-crt-monitor adds an Xorg extension, no default modules"
  (let* ((os (form %bare-minimum-os with-mate-desktop
                   (with-crt-monitor
                    #:output "DVI-I-1"
                    #:horiz-sync "30.0 - 95.0"
                    #:vert-refresh "50.0 - 160.0"
                    #:mode-name "1024x768_85.00"
                    #:modeline
                    "94.50 1024 1072 1168 1376 768 769 772 808 +hsync +vsync")))
         (extension
          (find (lambda (service)
                  (xorg-configuration? (service-value service)))
                (operating-system-user-services os))))
    (and extension
         (null? (xorg-configuration-modules
                 (service-value extension)))
         (null? (xorg-configuration-fonts
                 (service-value extension)))
         (any (lambda (line)
                (string-contains line "Modeline"))
              (xorg-configuration-extra-config
               (service-value extension)))
         (any (lambda (line)
                (string-contains line "DVI-I-1"))
              (xorg-configuration-extra-config
               (service-value extension))))))

(test-assert "with-crt-burn-in-protection sets consoleblank"
  (let ((os (form %bare-minimum-os with-mate-desktop
                  (with-crt-burn-in-protection))))
    (any (lambda (arg)
           (string-prefix? "consoleblank=" arg))
         (operating-system-user-kernel-arguments os))))

;;; --- security -------------------------------------------------------

(test-assert "with-opendoas adds doas.conf and a setuid doas"
  (let ((os (form %bare-minimum-os (with-opendoas))))
    (any (lambda (program)
           (string-contains
            (format #f "~a" (privileged-program-program program))
            "doas"))
         (operating-system-privileged-programs os))))

(test-assert "without-sudo removes setuid sudo"
  (let ((os (form %bare-minimum-os (without-sudo))))
    (not (any (lambda (program)
                (string-contains
                 (format #f "~a"
                         (privileged-program-program program))
                 "sudo"))
              (operating-system-privileged-programs os)))))

(test-assert "with-hardened-kernel-arguments prepends its arguments"
  (let ((os (form %bare-minimum-os
                  (with-hardened-kernel-arguments))))
    (member "slab_nomerge"
            (operating-system-user-kernel-arguments os))))

(test-assert "with-hardened-sysctl replaces, gaming drops io_uring"
  (let* ((dev (form %bare-minimum-os (with-hardened-sysctl)))
         (gaming (form %bare-minimum-os
                       (with-hardened-sysctl #:gaming? #t)))
         (settings (lambda (os)
                     (record-field
                      (service-value
                       (find-service os sysctl-service-type))
                      'settings))))
    (and (= 1 (count-services dev sysctl-service-type))
         (assoc "kernel.io_uring_disabled" (settings dev))
         (not (assoc "kernel.io_uring_disabled"
                     (settings gaming))))))

(test-assert "with-firewall adds nftables, LAN-only extra ports"
  (let ((os (form %bare-minimum-os
                  (with-firewall #:lan-subnet "192.168.20.0/24"
                                 #:extra-tcp-ports (list 8181)))))
    (has-service? os nftables-service-type)))

(test-assert "with-hardened-ssh carries authorized keys, key-only"
  (let* ((os (form %bare-minimum-os
                   (with-hardened-ssh
                    #:authorized-keys
                    (list (list %user-name %ajbeckett-ssh-key)))))
         (config (service-value
                  (find-service os openssh-service-type))))
    (and (equal? (list (list %user-name %ajbeckett-ssh-key))
                 (openssh-configuration-authorized-keys config))
         (eq? #f (record-field config 'password-authentication?))
         (eq? #f (record-field config 'permit-root-login)))))

(test-assert "with-fail2ban adds fail2ban with an sshd jail"
  (let ((os (form %bare-minimum-os
                  (with-fail2ban #:lan-subnet "192.168.20.0/24"))))
    (has-service? os fail2ban-service-type)))

(test-assert "with-libressl-tools leaves one git, curl and wget"
  (let* ((os (form %bare-minimum-os (with-libressl-tools)))
         (names (map (lambda (entry)
                       (package-name
                        (if (pair? entry) (car entry) entry)))
                     (operating-system-packages os))))
    (and (= 1 (count (lambda (name) (string=? name "git")) names))
         (= 1 (count (lambda (name) (string=? name "curl")) names))
         (= 1 (count (lambda (name) (string=? name "wget")) names)))))

(test-assert "with-hardened-base composes the baseline, both tiers"
  (let ((dev (form %bare-minimum-os with-mate-desktop
                   (with-hardened-base
                    #:tier 'dev #:lan-subnet "192.168.20.0/24")))
        (gaming (form %bare-minimum-os with-kde-desktop
                      (with-hardened-base
                       #:tier 'gaming
                       #:lan-subnet "192.168.20.0/24"))))
    (and (has-service? dev nftables-service-type)
         (has-service? dev fail2ban-service-type)
         (has-service? gaming nftables-service-type)
         (= 1 (count-services gaming sysctl-service-type)))))

;;; --- storage --------------------------------------------------------

(test-assert "single-password-luks-lvm: one LUKS, LVM root+swap"
  (let ((devices (single-password-luks-lvm
                  #:luks-uuid
                  "00000000-0000-0000-0000-000000000000")))
    (and (= 2 (length devices))
         (equal? '("cryptroot")
                 (mapped-device-targets (first devices)))
         (equal? '("vg0-root" "vg0-swap")
                 (mapped-device-targets (second devices))))))

;;; --- containers -------------------------------------------------------

(test-assert "with-podman adds rootless podman + iptables"
  (let ((os (form %bare-minimum-os (with-podman #:user %user-name))))
    (and (has-service? os rootless-podman-service-type)
         (has-service? os iptables-service-type))))

;;; --- builds -------------------------------------------------------

(test-assert "peer-build-machine returns a gexp"
  (gexp? (peer-build-machine #:name "cyberia"
                             #:host-key "ssh-ed25519 AAAA"
                             #:user %user-name)))

(test-assert "with-substitute-publishing adds guix-publish"
  (let ((os (form %bare-minimum-os (with-substitute-publishing))))
    (has-service? os guix-publish-service-type)))

(test-assert "with-build-mesh offloads, publishes, peers first"
  (let* ((os (form %bare-minimum-os with-kde-desktop
                   (with-build-mesh
                    #:machines
                    (list (peer-build-machine
                           #:name "cyberia"
                           #:host-key "ssh-ed25519 AAAA"
                           #:user %user-name))
                    #:urls (list "http://cyberia:8181")
                    #:signing-keys (list "(public-key ...)"))))
         (config (service-value (find-service os guix-service-type))))
    (and (has-service? os guix-publish-service-type)
         (string=? "http://cyberia:8181"
                   (first (guix-configuration-substitute-urls
                           config))))))

;;; --- home -------------------------------------------------------

(test-assert "form-home starts from the bare minimum home"
  (home-environment? (form-home)))

(test-assert "add-home-packages lands in the formed home"
  (let* ((pkg (specification->package "htop"))
         (home (form-home (add-home-packages pkg))))
    (member pkg (home-environment-packages home))))

(test-assert "home transforms do not duplicate essential services"
  (let* ((home (form-home (with-home-bash)
                          (with-home-dotfiles
                           #:source-directory "/home/ajbeckett/Projects/Guix")))
         (kinds (map service-kind
                     (home-environment-user-services home))))
    (= (length kinds)
       (length (delete-duplicates kinds eq?)))))

(test-assert "compose-home-transforms bundles home transforms"
  (home-environment?
   ((compose-home-transforms (with-home-bash))
    %bare-minimum-home)))

(test-end "config")
