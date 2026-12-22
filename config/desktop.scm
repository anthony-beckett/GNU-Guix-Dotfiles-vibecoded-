;;; config/desktop.scm --- reusable "profile" transforms
;;;
;;; A profile is just a composed transform: several small transforms
;;; bundled into one function, so a whole desktop is a single
;;; reusable value you can drop into any pipeline.
;;;
;;; Desktops here are KDE Plasma (powerful machines) and MATE
;;; (lighter / older machines).  There is no GNOME anywhere in
;;; this project, on purpose -- and no GDM either: SDDM is the
;;; login manager on every machine (Wayland greeter for KDE,
;;; X11 greeter for MATE).  %desktop-services ships GDM, so
;;; both desktop profiles remove it explicitly.

(define-module (config desktop)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu services desktop)
  #:use-module (gnu services sddm)
  #:use-module (gnu services ssh)
  #:use-module (gnu services networking)
  #:use-module (gnu services xorg)
  #:use-module (gnu packages)
  #:use-module (gnu packages display-managers)
  #:use-module (config core)
  #:use-module (config services)
  #:export (use-desktop-services
            with-kde
            with-mate
            with-sddm
            with-ssh
            with-dhcp
            with-crt-monitor
            without-bluetooth
            with-hardened-bluetooth
            with-kde-desktop
            with-mate-desktop
            with-crt-burn-in-protection))

(define (use-desktop-services)
  "Return a transform replacing the service list with
%desktop-services -- the set Guix itself recommends for a machine
with a graphical display (dbus, elogind, NetworkManager, etc.).
Apply this before adding a desktop environment -- and before
every other service-adding transform: this REPLACES the service
list wholesale, so anything added earlier in the pipeline
(security transforms included) is silently discarded."
  (lambda (os)
    (operating-system (inherit os)
      (services %desktop-services))))

(define (with-kde)
  "Return a transform adding the KDE Plasma desktop service.
Plasma 6 in Guix 1.5 defaults to Wayland, and that is what the
KDE machines in this project run -- see with-sddm."
  (add-service (service plasma-desktop-service-type)))

(define (with-mate)
  "Return a transform adding the MATE desktop service.
MATE is X11, light, and a good fit for older or weaker machines."
  (add-service (service mate-desktop-service-type)))

(define* (with-sddm #:key (display-server "x11") (theme "maldives"))
  "Return a transform adding SDDM as the graphical login manager.
SDDM runs on every machine in this project; %desktop-services
ships GDM, so use this together with
(remove-service gdm-service-type) -- both desktop profiles do.
DISPLAY-SERVER is the greeter's display server: \"wayland\" for
the KDE machines (with the \"breeze\" theme), \"x11\" for the
MATE machines, which are X11 sessions -- SDDM's own defaults,
kept here so a MATE machine does not depend on KDE theme files
being present.  X applications under a Wayland Plasma session
run through XWayland, not through an X server; for X sessions,
the X server itself is configured in the sddm-configuration's
xorg-configuration field -- see (config xlibre) and
with-crt-monitor.

The sddm package is set explicitly to the Qt6 build: since
2026-03 Guix's sddm-configuration defaults to sddm-qt5
(verified in gnu/services/sddm.scm, 2026-12-13), and the
Breeze theme and Wayland greeter the KDE machines use need
Qt6 -- nonguix's NVIDIA transformation docstring recommends
the same explicit (sddm sddm).  The MATE machines get the
same package for consistency; maldives is one of SDDM's own
themes either way."
  (add-service (service sddm-service-type
                        (sddm-configuration
                         (sddm sddm)
                         (theme theme)
                         (display-server display-server)))))

(define* (with-ssh #:key (port 22))
  "Return a transform adding a plain OpenSSH server on PORT.
For a hardened server, use (with-hardened-ssh) from
(config security) instead -- do not add both."
  (add-service (service openssh-service-type
                        (openssh-configuration
                         (port-number port)))))

(define (with-dhcp)
  "Return a transform adding a DHCP client (dhcpcd).
Warning: %desktop-services already includes NetworkManager, so
applying this after a desktop profile means two network
managers fighting.  It is for a non-desktop config."
  (add-service (service dhcpcd-service-type)))

(define (without-bluetooth)
  "Return a transform removing the Bluetooth service, if present.
Verified in Guix master gnu/services/desktop.scm (2026-12-14):
%desktop-services does NOT include bluetooth-service-type (nor
does %base-services), so on current Guix this removes nothing --
kept as a guard if that ever changes.  Apply after the desktop
profile."
  (remove-service bluetooth-service-type))

(define (with-hardened-bluetooth)
  "Return a transform adding a hardened Bluetooth service.
Remove-then-add, deliberately: verified in Guix master
gnu/services/desktop.scm (2026-12-14) that %desktop-services
does NOT include bluetooth-service-type, so a modify-services
clause for it would be a silent no-op -- the laptops would get
no Bluetooth at all and nobody would notice until pairing
failed.  This way the service is there, hardened, whether or
not the desktop profile brought one.  For the laptops, which
need Bluetooth, but as locked down as BlueZ allows:
  - the adapter is NOT powered on at boot (auto-enable? #f) --
    turn it on only when you are about to pair something;
  - discoverable-timeout 60 and pairable-timeout 60 -- a mode
    once entered ends after a minute.  (0 would mean forever:
    BlueZ org.bluez.Adapter(5) -- \"a value of zero means the
    timeout is disabled\".  An earlier version set 0 believing
    it meant never; it meant the opposite.)  Timeouts bound a
    mode, they do not prevent entering it; auto-enable? #f is
    what keeps the adapter off until wanted;
  - always-pairable? #f -- pairing only with an agent running;
  - privacy 'network/on -- only accept advertising from peers
    using private addresses.
Apply this after the desktop profile.  The user also needs
the \"lp\" group to reach BlueZ over D-Bus -- see
(config users), and the laptop formed configs, which add it."
  (compose-transforms
   (remove-service bluetooth-service-type)
   (add-service
    (service bluetooth-service-type
             (bluetooth-configuration
              (auto-enable? #f)
              (discoverable-timeout 60)
              (always-pairable? #f)
              (pairable-timeout 60)
              (privacy 'network/on))))))

(define* (with-crt-monitor #:key output horiz-sync vert-refresh
                           modeline mode-name)
  "Return a transform configuring X for a CRT monitor.
HORIZ-SYNC and VERT-REFRESH are the monitor's sync ranges as
Xorg strings (e.g. \"30.0 - 95.0\", \"50.0 - 160.0\"),
MODELINE is the full Modeline body after the mode name,
MODE-NAME is that name (e.g. \"1024x768_85.00\"), and OUTPUT
is the RandR output name the monitor is attached to (check
`xrandr', e.g. \"DVI-I-1\") -- the Monitor section is named
after it, which is how Xorg binds a Monitor section to an
output.  All five
are required and explicit: they are facts about one tube, so
the machine instantiation states them -- a library default
modeline is how a wrong sync range reaches real hardware.
Check the monitor's manual before trusting any values.
This is X11 only: a CRT cannot do Wayland.

Mechanism, verified against Guix's gnu/services/xorg.scm
(2026-12-13): set-xorg-configuration adds an extension
service, and SDDM's handle-xorg-configuration MERGES it into
the existing xorg-configuration -- list fields (modules,
drivers, extra-config) are appended, and the server is
taken from whichever config sets a non-default one.  So
this composes with the NVIDIA extension from
(with-nvidia #:configure-xorg? sddm-service-type) and with
(with-xlibre)'s server swap, in any pipeline order, as long
as SDDM itself is already there (apply after the desktop
profile).

No Screen section is emitted: Guix generates its own
Device/Screen sections from the drivers list, and a second
Screen risks a duplicate identifier.  The Monitor section
alone, named after the output, is the binding mechanism.

Two fields are set to '() on purpose: a fresh
xorg-configuration defaults modules to %default-xorg-modules
and fonts to the default font paths, and the merge would
append those back in -- re-adding the Xorg-ABI driver
modules (with-xlibre) exists to remove.  Empty lists merge
as no-ops.  (An earlier version of this transform modified
SDDM's record in place via an accessor,
sddm-configuration-xorg-configuration, that does not exist
in Guix -- the real accessor is sddm-configuration-xorg and
it is not exported.  The extension route needs no accessor.)"
  (add-service
   (set-xorg-configuration
    (xorg-configuration
     (modules '())
     (fonts '())
     (extra-config
      (list "Section \"Monitor\""
            (string-append "  Identifier \"" output "\"")
            (string-append "  HorizSync " horiz-sync)
            (string-append "  VertRefresh " vert-refresh)
            (string-append "  Modeline \"" mode-name "\" "
                           modeline)
            (string-append "  Option \"PreferredMode\" \""
                           mode-name "\"")
            "  Option \"DPMS\" \"true\""
            "EndSection")))
    sddm-service-type)))

;;; A KDE desktop, as one function: %desktop-services, the login
;;; manager it ships removed (GDM on x86_64, SDDM on some other
;;; architectures -- remove both, Guix's own plasma template does
;;; the same), Plasma + SDDM with a Wayland greeter and the
;;; Breeze theme.  The greeter being Wayland does not select the
;;; session: pick "Plasma (Wayland)" at first login.  No SSH here
;;; -- add (with-hardened-ssh) explicitly in the formed config;
;;; every machine in this project runs it.
(define with-kde-desktop
  (compose-transforms (use-desktop-services)
                      (remove-service gdm-service-type)
                      (remove-service sddm-service-type)
                      (with-kde)
                      (with-sddm #:display-server "wayland"
                                 #:theme "breeze")))

;;; A MATE desktop, as one function: %desktop-services, its
;;; login manager removed (GDM or SDDM, see above), MATE + SDDM
;;; on X11.  SDDM is the login manager on
;;; every machine in this project (Anthony, 2026-12-12) -- the
;;; MATE machines included, which also sidesteps nonguix's
;;; warning about GDM with the proprietary NVIDIA driver on the
;;; CRT desktop.
(define with-mate-desktop
  (compose-transforms (use-desktop-services)
                      (remove-service gdm-service-type)
                      (remove-service sddm-service-type)
                      (with-mate)
                      (with-sddm)))

;;; --- CRT burn-in protection ---------------------------------------------
;;;
;;; Burn-in is uneven phosphor wear: a bright static image
;;; wears the spots it lights, permanently.  The hierarchy of
;;; prevention, strongest first:
;;;   1. Display off (DPMS).  A dark tube wears nothing.
;;;   2. Blank screen.  Same wear argument, tube still powered.
;;;   3. Moving screensaver.  Changes the image, still drives
;;;      the phosphors -- better than a static desktop, worse
;;;      than blank.  Included because it is visible proof the
;;;      idle path works, not because animation protects.
;;; So: short BlankTime, DPMS standby/suspend/off shortly
;;; after, consoleblank for the TTY, and a blank-capable
;;; screensaver package.  Verify on the real tube:
;;; `xset q' shows the timeouts, `xset dpms force off' must
;;; visibly blank it -- settings existing does not prove the
;;; monitor/GPU chain honours DPMS.  Keep brightness/contrast
;;; moderate; no software undoes existing wear.  Panel
;;; autohide (MATE settings) stops the panel/clock wearing a
;;; stripe; that is a user setting, so it lives in Guix Home
;;; dotfiles, not here.

(define* (with-crt-burn-in-protection #:key (blank-minutes 5)
                                      (off-minutes 10))
  "Return a transform protecting a CRT from burn-in: Xorg
ServerFlags blanking after BLANK-MINUTES and DPMS
standby/suspend/off by OFF-MINUTES, merged into SDDM's X
configuration by the same extension route as
with-crt-monitor; consoleblank for the virtual console;
and the xscreensaver package (blank mode).  Apply after
the desktop profile and with-crt-monitor.  MATE machines
only -- this is X11 configuration."
  (compose-transforms
   (add-service
    (set-xorg-configuration
     (xorg-configuration
      (modules '())
      (fonts '())
      (extra-config
       (list "Section \"ServerFlags\""
             (string-append "  Option \"BlankTime\" \""
                            (number->string blank-minutes) "\"")
             (string-append "  Option \"StandbyTime\" \""
                            (number->string off-minutes) "\"")
             (string-append "  Option \"SuspendTime\" \""
                            (number->string off-minutes) "\"")
             (string-append "  Option \"OffTime\" \""
                            (number->string off-minutes) "\"")
             "EndSection")))
     sddm-service-type))
   (lambda (os)
     (operating-system (inherit os)
       (kernel-arguments
        (cons (string-append "consoleblank="
                             (number->string
                              (* 60 blank-minutes)))
              (operating-system-user-kernel-arguments os)))
       (packages
        (cons (specification->package "xscreensaver")
              (operating-system-packages os)))))))
