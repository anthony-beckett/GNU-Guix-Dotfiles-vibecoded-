;;; tests/transforms-test.scm --- pipeline checks, run on Guix
;;;
;;;   guile -L . tests/transforms-test.scm
;;;   make check
;;;
;;; These test the combinators, not Guix itself: that a pipeline
;;; applies transforms in order, that form starts from the bare
;;; minimum, that a composed profile behaves as one transform, and
;;; that adding a service / user / package lands in the formed OS.
;;; They do not build a system image.

(use-modules (srfi srfi-1)
             (srfi srfi-13)
             (srfi srfi-64)
             (gnu)
             (gnu packages)
             (guix packages)
             (rnrs records procedural)
             (gnu system)
             (gnu system file-systems)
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
             (config core)
             (config identity)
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
;;; bluetooth-configuration-* accessors (verified 2026-12-13),
;;; so read record fields generically, the way Guix's own
;;; handle-xorg-configuration does.
(define (record-field record field)
  ((record-accessor (record-type-descriptor record) field)
   record))

(define (find-service os type)
  (find (lambda (service)
          (eq? (service-kind service) type))
        (operating-system-services os)))

(test-begin "config")

(test-assert "the bare minimum is an operating-system"
  (operating-system? %bare-minimum-os))

(test-equal "form starts from the bare minimum"
  "Etc/UTC"
  (operating-system-timezone (form)))

(test-equal "a transform changes one field"
  "anthony-desktop"
  (operating-system-host-name
   (form (set-host-name "anthony-desktop"))))

(test-equal "transforms apply left to right, in order"
  "Australia/Adelaide"
  (operating-system-timezone
   (form (set-timezone "Europe/Berlin")
         (set-timezone "Australia/Adelaide"))))

(test-assert "add-service lands in the formed OS"
  (let ((os (form (add-service (service openssh-service-type)))))
    (any (lambda (service)
           (eq? (service-kind service) openssh-service-type))
         (operating-system-services os))))

(test-assert "add-user lands in the formed OS"
  (let ((os (form (add-user (make-user "ajbeckett")))))
    (any (lambda (user)
           (string=? (user-account-name user) "ajbeckett"))
         (operating-system-users os))))

(test-assert "add-packages lands in the formed OS"
  (let* ((pkg (specification->package "git"))
         (os (form (add-packages pkg))))
    (member pkg (operating-system-packages os))))

(test-equal "a composed profile is a single transform"
  "Australia/Adelaide"
  (operating-system-timezone
   ((compose-transforms (set-timezone "Australia/Adelaide"))
    %bare-minimum-os)))

(test-assert "with-mate-desktop adds MATE and SDDM, removes GDM"
  (let ((os (form with-mate-desktop)))
    (and (any (lambda (service)
                (eq? (service-kind service) mate-desktop-service-type))
              (operating-system-services os))
         (any (lambda (service)
                (eq? (service-kind service) sddm-service-type))
              (operating-system-services os))
         (not (any (lambda (service)
                     (eq? (service-kind service) gdm-service-type))
                   (operating-system-services os))))))

(test-assert "with-kde-desktop adds Plasma and removes GDM"
  (let ((os (form with-kde-desktop)))
    (and (any (lambda (service)
                (eq? (service-kind service) plasma-desktop-service-type))
              (operating-system-services os))
         (not (any (lambda (service)
                     (eq? (service-kind service) gdm-service-type))
                   (operating-system-services os))))))

(test-assert "with-hardened-bluetooth keeps the adapter off at boot"
  (let* ((os (form with-mate-desktop (with-hardened-bluetooth)))
         (service (find (lambda (service)
                          (eq? (service-kind service)
                               bluetooth-service-type))
                        (operating-system-services os))))
    (and service
         (eq? #f (record-field (service-value service)
                               'auto-enable?)))))

(test-assert "with-zram adds a zram device service"
  (let ((os (form (with-zram #:size "16G" #:algorithm 'zstd))))
    (any (lambda (service)
           (eq? (service-kind service) zram-device-service-type))
         (operating-system-services os))))

(test-assert "with-podman adds rootless podman for the user"
  (let ((os (form (with-podman #:user "ajbeckett"))))
    (any (lambda (service)
           (eq? (service-kind service) rootless-podman-service-type))
         (operating-system-services os))))

(test-assert "with-luks-root maps / onto /dev/mapper/cryptroot"
  (let* ((os (form (with-luks-root)))
         (root (find (lambda (fs)
                       (string=? (file-system-mount-point fs) "/"))
                     (operating-system-file-systems os))))
    (and root
         (string=? (file-system-device root) "/dev/mapper/cryptroot"))))

(test-assert "with-encrypted-swap adds an encrypted swap device"
  (let* ((os (form (with-encrypted-swap)))
         (swap (find (lambda (device)
                       (string=? (swap-space-target device)
                                 "/dev/mapper/cryptswap"))
                     (operating-system-swap-devices os))))
    (and swap #t)))

(test-assert "with-hardened-ssh carries authorized keys"
  (let* ((os (form (with-hardened-ssh
                    #:authorized-keys
                    (list (list "ajbeckett" %ajbeckett-ssh-key)))))
         (service (find (lambda (service)
                          (eq? (service-kind service)
                               openssh-service-type))
                        (operating-system-services os))))
    (and service
         (equal? (list (list "ajbeckett" %ajbeckett-ssh-key))
                 (openssh-configuration-authorized-keys
                  (service-value service))))))

(test-assert "with-btrfs-layout splits root into subvolumes"
  (let* ((os (form (with-luks-root) (with-btrfs-layout)))
         (file-systems (operating-system-file-systems os))
         (root (find (lambda (fs)
                       (string=? (file-system-mount-point fs) "/"))
                     file-systems))
         (gnu (find (lambda (fs)
                      (string=? (file-system-mount-point fs) "/gnu"))
                    file-systems))
         (home (find (lambda (fs)
                       (string=? (file-system-mount-point fs) "/home"))
                     file-systems)))
    (and root gnu home
         (string=? (file-system-type root) "btrfs")
         ;; noatime is in flags, not options (manual: file-system-
         ;; independent mount options belong in flags).
         (string=? (file-system-options root)
                   "subvol=@,compress=zstd")
         (memq 'no-atime (file-system-flags root))
         (string=? (file-system-type gnu) "btrfs")
         (string=? (file-system-options gnu)
                   "subvol=@gnu,compress=zstd")
         (equal? '(no-atime) (file-system-flags gnu))
         (string=? (file-system-device gnu)
                   (file-system-device root)))))

(test-assert "form-home starts from the bare minimum home"
  (home-environment? (form-home)))

(test-assert "add-home-packages lands in the formed home"
  (let* ((pkg (specification->package "htop"))
         (home (form-home (add-home-packages pkg))))
    (member pkg (home-environment-packages home))))

(test-assert "KDE SDDM is Wayland + Breeze, MATE SDDM is X11 + maldives"
  (let ((kde (service-value
              (find-service (form with-kde-desktop)
                            sddm-service-type)))
        (mate (service-value
               (find-service (form with-mate-desktop)
                             sddm-service-type))))
    (and (string=? "wayland" (record-field kde 'display-server))
         (string=? "breeze" (record-field kde 'theme))
         (string=? "x11" (record-field mate 'display-server))
         (string=? "maldives" (record-field mate 'theme)))))

(test-assert "with-crt-monitor adds an Xorg extension, no default modules"
  (let* ((os (form with-mate-desktop (with-crt-monitor)))
         (extension
          (find (lambda (service)
                  (xorg-configuration? (service-value service)))
                (operating-system-services os))))
    (and extension
         ;; modules/fonts must be empty, or Guix's merge would
         ;; re-add the default Xorg-ABI modules (with-xlibre)
         ;; removes.
         (null? (xorg-configuration-modules
                 (service-value extension)))
         (null? (xorg-configuration-fonts
                 (service-value extension)))
         (any (lambda (line)
                (string-contains line "Modeline"))
              (xorg-configuration-extra-config
               (service-value extension))))))

(test-assert "with-libressl-tools leaves one git, curl and wget"
  ;; %base-packages already contains stock wget, so appending the
  ;; LibreSSL-built one without removing the stock copy would put
  ;; two variants of wget in the profile.  Exactly one of each
  ;; tool must survive the transform.
  (let* ((os (form (with-libressl-tools)))
         (names (map (lambda (entry)
                       (package-name
                        (if (pair? entry) (car entry) entry)))
                     (operating-system-packages os))))
    (and (= 1 (count (lambda (name) (string=? name "git")) names))
         (= 1 (count (lambda (name) (string=? name "curl")) names))
         (= 1 (count (lambda (name) (string=? name "wget")) names)))))


(test-assert "with-substitute-publishing adds guix-publish"
  (let ((os (form (with-substitute-publishing))))
    (any (lambda (service)
           (eq? (service-kind service)
                guix-publish-service-type))
         (operating-system-services os))))

(test-assert "with-fail2ban adds fail2ban"
  (let ((os (form (with-fail2ban))))
    (any (lambda (service)
           (eq? (service-kind service)
                fail2ban-service-type))
         (operating-system-services os))))

(test-assert "with-crt-burn-in-protection sets consoleblank"
  (let ((os (form with-mate-desktop (with-crt-monitor)
                  (with-crt-burn-in-protection))))
    (any (lambda (arg)
           (string-prefix? "consoleblank=" arg))
         (operating-system-kernel-arguments os))))

(test-end "config")
