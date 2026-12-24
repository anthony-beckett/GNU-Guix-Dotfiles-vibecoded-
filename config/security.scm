;;; config/security.scm --- security as transforms
;;;
;;; Goal: good security without sacrificing much performance.
;;; Everything here is small, cheap, and reversible -- no custom
;;; kernel, no lockdown that breaks ordinary use.  Each transform
;;; is one idea; a formed config picks the ones that fit that
;;; machine.  The gaming PC, for example, skips the io_uring
;;; sysctl (see with-hardened-sysctl).
;;;
;;; Honest limits, read before you trust this file:
;;;  * LibreSSL is per-package, not system-wide.  OpenSSL is deep
;;;    in Guix's own graph (guix-daemon, curl, and half the system
;;;    link it), and LibreSSL lacks some OpenSSL 3 APIs.  A global
;;;    rewrite would rebuild the world and break things.  So we
;;;    rewrite the TLS library only for a small list of user-facing
;;;    tools (git, curl, wget) via package-input-rewriting -- the
;;;    exact mechanism the Guix manual itself documents.
;;;  * OpenDoas: the Guix 1.5.0 manual has no opendoas service
;;;    at all (checked 2026-12-13 -- zero matches for "doas");
;;;    the devel manual does (opendoas-service-type, merged
;;;    2026-10, default rule exactly "permit :wheel").  Until
;;;    the Guix version on the machines is known to have it,
;;;    with-opendoas below is ours and works either way: an
;;;    /etc/doas.conf via etc-service-type, the opendoas
;;;    package in the profile, and a setuid privileged-program
;;;    for the doas binary.  Switch to the official service
;;;    once every machine's Guix is new enough.
;;;  * Nothing here is a substitute for full-disk encryption or
;;;    for keeping the system updated.  Those are separate
;;;    decisions, in DOCUMENTATION.org.

(define-module (config security)
  #:use-module (gnu)
  #:use-module (gnu system)
  ;; privileged-program and privileged-program-program live here
  ;; and are NOT re-exported by (gnu) or (gnu system) -- verified
  ;; in Guix master gnu/system/privilege.scm, 2026-12-14.  Without
  ;; this import with-opendoas and without-sudo are unbound.
  #:use-module (gnu system privilege)
  #:use-module (gnu packages)
  #:use-module (gnu packages admin)
  #:use-module (gnu packages tls)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu services sysctl)
  #:use-module (gnu services networking)
  #:use-module (gnu services ssh)
  #:use-module (gnu services security)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (srfi srfi-1)
  #:use-module (config core)
  #:use-module (config services)
  #:export (%hardened-sysctl-settings
            %gaming-sysctl-settings
            libressl-instead-of-openssl
            with-opendoas
            without-sudo
            with-hardened-kernel-arguments
            with-hardened-sysctl
            with-firewall
            with-hardened-ssh
            with-fail2ban
            with-libressl-tools
            with-hardened-base))

;;; --- sysctl settings ------------------------------------------------
;;;
;;; Extends Guix's two defaults (protected hardlinks / symlinks)
;;; rather than replacing them.  All of these are cheap at runtime.
;;; kernel.io_uring_disabled=2 is the one with teeth -- and the one
;;; most likely to break a tool that expects io_uring -- so the
;;; gaming set leaves it out.

(define %hardened-sysctl-settings
  '(("kernel.dmesg_restrict" . "1")
    ("kernel.kptr_restrict" . "2")
    ("kernel.yama.ptrace_scope" . "1")
    ("kernel.unprivileged_bpf_disabled" . "1")
    ("net.core.bpf_jit_harden" . "2")
    ("kernel.io_uring_disabled" . "2")
    ("net.ipv4.conf.all.rp_filter" . "1")
    ("net.ipv4.conf.default.rp_filter" . "1")
    ("net.ipv4.tcp_syncookies" . "1")
    ("net.ipv4.ip_forward" . "0")
    ("net.ipv6.conf.all.forwarding" . "0")
    ;; fs.protected_hardlinks/symlinks are Guix's own defaults,
    ;; appended via %default-sysctl-settings -- not repeated here.
    ("fs.suid_dumpable" . "0")
    ("kernel.perf_event_paranoid" . "3")))

(define %gaming-sysctl-settings
  ;; Same as %hardened-sysctl-settings, minus io_uring_disabled:
  ;; games, Wine/Proton and some launchers use io_uring, and the
  ;; performance cost of the rest here is negligible.
  (remove (lambda (setting)
            (string=? (car setting) "kernel.io_uring_disabled"))
          %hardened-sysctl-settings))

;;; --- LibreSSL --------------------------------------------------------
;;;
;;; (libressl-instead-of-openssl PACKAGE) -> PACKAGE
;;; A package variant with openssl replaced by libressl, everywhere
;;; in that package's graph.  This is Guix's own documented example
;;; (Manual, Defining Packages: package-input-rewriting/spec),
;;; applied to one package at a time.  The /spec variant matches
;;; by name, so any package called "openssl" in the graph is
;;; replaced; the identity variant would silently no-op on a
;;; versioned OpenSSL variant.  A tool with no OpenSSL at all
;;; (GnuTLS-built) still passes through unchanged -- whether
;;; git/curl/wget actually link LibreSSL after this is a
;;; first-build check (ldd), not a claim made here.

(define libressl-instead-of-openssl
  (package-input-rewriting/spec
   `(("openssl" . ,(lambda (_) libressl)))))

(define (with-libressl-tools)
  "Return a transform adding LibreSSL-built git and wget to
the global profile, replacing any stock copies already there.
The replacement matters: %base-packages already contains stock
wget (verified in Guix's gnu/system.scm, %base-packages-networking,
2026-12-13), so merely appending the LibreSSL-built wget would put
two variants of one package in the profile -- the same collision
stock git caused.  Stock git/curl are filtered out too, so the
transform is safe wherever it sits in a pipeline, as long as no
stock copy is added after it.  Curl is deliberately NOT
LibreSSL-built: flatpak propagates stock curl into the profile,
and a LibreSSL curl conflicts with it; rewriting flatpak instead
conflicts glib-networking against MATE (both proven by make vm,
2026-12-24).  Stock curl it is.  It does not -- and cannot, honestly
-- replace OpenSSL system-wide; see the header comment."
  (lambda (os)
    (operating-system (inherit os)
      (packages
       (append (list (libressl-instead-of-openssl
                      (specification->package "git"))
                     (libressl-instead-of-openssl
                      (specification->package "wget"))
                     (specification->package "curl")
                     libressl)
               ;; Drop stock git/curl/wget already in the profile
               ;; (wget comes from %base-packages).  Entries may be
               ;; (package output) tuples, hence the pair? check.
               (remove (lambda (entry)
                         (member (package-name
                                  (if (pair? entry) (car entry) entry))
                                 '("git" "curl" "wget")))
                       (operating-system-packages os)))))))

;;; --- OpenDoas instead of sudo -----------------------------------------
;;;
;;; doas is ~400 lines where sudo is ~200,000.  The rule below is
;;; the whole policy: members of wheel may run anything, with a
;;; password, and nothing else.  No nopass rules anywhere.

(define (with-opendoas)
  "Return a transform installing OpenDoas, wheel-only, password
required: /etc/doas.conf with the single rule \"permit :wheel\",
the opendoas package in the profile, and a setuid
privileged-program for the doas binary (doas must run as root
to switch users; the wrapper is how Guix grants that).
There is no opendoas service in Guix 1.5.0 -- see the header
comment.  The binary path /bin/doas is the conventional one;
if the package installs it elsewhere, evaluation still
succeeds and doas fails at runtime, so check `which doas`
after the first reconfigure."
  (compose-transforms
   (add-service
    (simple-service 'doas-config etc-service-type
                    (list (list "doas.conf"
                                (plain-file "doas.conf"
                                            "permit :wheel\n")))))
   (lambda (os)
     (operating-system (inherit os)
       (packages (cons (specification->package "opendoas")
                       (operating-system-packages os)))
       (privileged-programs
        (cons (privileged-program
               (program (file-append
                         (specification->package "opendoas")
                         "/bin/doas"))
               (setuid? #t))
              (operating-system-privileged-programs os)))))))

(define (without-sudo)
  "Return a transform removing sudo and sudoedit from the setuid
privileged programs, so sudo cannot actually run even if the
package is still in the profile.  Pair with (with-opendoas).
Note: this does not remove sudo from %base-packages -- Guix puts
it there.  If you want it gone from the profile too, rebuild the
package list from (delq sudo %base-packages) instead of
%base-packages; that is a bigger change and is not done here."
  (lambda (os)
    (operating-system (inherit os)
      (privileged-programs
       (remove (lambda (program)
                 (member (privileged-program-program program)
                         (list (file-append sudo "/bin/sudo")
                               (file-append sudo "/bin/sudoedit"))))
               (operating-system-privileged-programs os))))))

;;; --- kernel command line ----------------------------------------------
;;;
;;; Cheap hardening, kept on top of Guix's own defaults
;;; (%default-kernel-arguments stays at the end, so Guix's module
;;; blacklist is not lost).  init_on_alloc=1 is the only one with
;;; a measurable cost, and it is small (single-digit percent of
;;; system time in the worst synthetic case, ~nothing in real use).

(define (with-hardened-kernel-arguments)
  "Return a transform adding hardening kernel arguments."
  (lambda (os)
    (operating-system (inherit os)
      (kernel-arguments
       (cons* "slab_nomerge"
              "randomize_kstack_offset=on"
              "page_alloc.shuffle=1"
              "init_on_alloc=1"
              "init_on_free=1"
              "vsyscall=none"
              (operating-system-user-kernel-arguments os))))))

;;; --- sysctl ------------------------------------------------------------
;;;
;;; Implemented as remove-then-add, using only our own combinators:
;;; the stock sysctl service goes out, a hardened one goes in.
;;; #:gaming? #t uses the gaming set (no io_uring_disabled).

(define* (with-hardened-sysctl #:key (gaming? #f))
  "Return a transform replacing the sysctl service with a hardened
one.  With #:gaming? #t, the io_uring sysctl is left out."
  (compose-transforms
   (remove-service sysctl-service-type)
   (add-service
    (service sysctl-service-type
             (sysctl-configuration
              (settings (append (if gaming?
                                    %gaming-sysctl-settings
                                    %hardened-sysctl-settings)
                                %default-sysctl-settings)))))))

;;; --- firewall -----------------------------------------------------------
;;;
;;; nftables, default-deny inbound.  Loopback, established/related
;;; and ICMP are allowed; the only inbound port open is SSH (22).
;;; Every machine in this project runs hardened SSH (key-only),
;;; so the rule is right on all four -- if a machine ever stops
;;; running SSH, delete the "tcp dport ssh accept" line there.

(define* (with-firewall #:key lan-subnet
                        (extra-tcp-ports '())
                        (ssh-port 22)
                        (log-drops? #t))
  "Return a transform adding an nftables firewall: drop inbound
by default, allow loopback, established/related, ICMP, and SSH.
EXTRA-TCP-PORTS is a list of additional inbound TCP ports,
each accepted only from LAN-SUBNET -- the substitute-publish
port (config builds) is the intended use, and LAN-only is
the point: a publish service reachable from the internet
serves your store to the world.  LAN-SUBNET is required and
explicit: it is a fact about the machine's network, so the
machine instantiation states it.  SSH-PORT must match
(with-hardened-ssh #:port ...) if that is ever changed.  LOG-DROPS? rate-limits
a kernel log line for dropped inbound packets, so a port
scan is visible in the journal afterwards (pentest finding,
2026-12-14: the scan was only visible because services
logged; the firewall itself said nothing)."
  (add-service
   (service nftables-service-type
            (nftables-configuration
             (ruleset
              (plain-file
               "nftables.conf"
               (string-append
                "table inet filter {\n"
                "  chain input {\n"
                "    type filter hook input priority 0; policy drop;\n"
                "    ct state invalid drop\n"
                "    ct state { established, related } accept\n"
                "    iifname \"lo\" accept\n"
                "    ip protocol icmp accept\n"
                "    ip6 nexthdr icmpv6 accept\n"
                (string-append "    tcp dport " (number->string ssh-port) " accept\n")
                (apply string-append
                       (map (lambda (port)
                              (string-append
                               "    ip saddr " lan-subnet
                               " tcp dport " (number->string port)
                               " accept\n"))
                            extra-tcp-ports))
                (if log-drops?
                    "    limit rate 5/minute log prefix \"nft-drop: \" level info\n"
                    "")
                "  }\n"
                "  chain forward {\n"
                "    type filter hook forward priority 0; policy drop;\n"
                "  }\n"
                "  chain output {\n"
                "    type filter hook output priority 0; policy accept;\n"
                "  }\n"
                "}\n")))))))

;;; --- hardened SSH --------------------------------------------------------
;;;
;;; Key-only SSH: no password authentication, no root login at
;;; all, no empty passwords, no X11/agent/TCP forwarding.
;;; Do not add this together with (with-ssh) -- this is the
;;; SSH service.  Forwarding is off deliberately; if a workflow
;;; needs it, that is a conscious change here, not a default.

(define* (with-hardened-ssh #:key (port 22) (authorized-keys '()))
  "Return a transform adding a hardened OpenSSH server on PORT.
AUTHORIZED-KEYS is openssh-configuration's authorized-keys: a
list of (user key-file ...) entries, e.g.
  (list (list \"ajbeckett\" %ajbeckett-ssh-key))
Key-only means key-only: with no keys here, nobody can log in
over SSH at all."
  (add-service
   (service openssh-service-type
            (openssh-configuration
             (port-number port)
             (authorized-keys authorized-keys)
             (password-authentication? #f)
             (challenge-response-authentication? #f)
             (public-key-authentication? #t)
             (permit-root-login #f)
             (allow-empty-passwords? #f)
             (x11-forwarding? #f)
             (allow-agent-forwarding? #f)
             (allow-tcp-forwarding? #f)))))

;;; --- fail2ban -----------------------------------------------------------
;;;
;;; SSH is key-only, so password guessing cannot succeed --
;;; but it can still fill logs and, on the Tumbleweed install
;;; this config replaces, password auth was on (pentest,
;;; 2026-12-14).  Fail2Ban (Manual, "Fail2Ban service",
;;; (gnu services security)) bans sources that fail
;;; repeatedly, whichever auth method they are abusing.
;;; LAN sources are ignored: locking yourself out of your own
;;; machines for a typo'd key helps nobody.

(define* (with-fail2ban #:key lan-subnet)
  "Return a transform adding Fail2Ban with an sshd jail:
5 failures in 10 minutes bans the source for an hour,
except sources on LAN-SUBNET.  Honest limit: the jail's
ban action and log path are Guix/package defaults (Manual,
Fail2Ban: action and log-path default to the package's
jail.conf), not pinned here -- whether a ban lands in
nftables and which log is watched must be verified on the
machine (fail2ban-client status sshd; nft list ruleset)
before this is trusted to ban anything."
  (add-service
   (service fail2ban-service-type
            (fail2ban-configuration
             (extra-jails
              (list (fail2ban-jail-configuration
                     (name "sshd")
                     (enabled? #t)
                     (max-retry 5)
                     (find-time "10m")
                     (ban-time "1h")
                     (ignore-ip (list "127.0.0.1/8"
                                      lan-subnet)))))))))

;;; --- the base security profile -------------------------------------------
;;;
;;; One function for the security baseline every machine in this
;;; project gets.  Two tiers (2026-12-14): 'dev machines are as
;;; secure as is reasonable without sacrificing usability;
;;; 'gaming machines are secure enough, performance first.
;;; Today the tier changes exactly one thing -- the sysctl set
;;; (io_uring) -- plus nothing else, deliberately: a tier that
;;; silently drops the firewall or fail2ban on gaming machines
;;; would be a hole with a name.  Add tier differences here,
;;; explicitly, as they are decided.
(define* (with-hardened-base #:key lan-subnet (tier 'dev)
                             (extra-tcp-ports '()))
  (compose-transforms (with-opendoas)
                      (without-sudo)
                      (with-hardened-kernel-arguments)
                      (with-hardened-sysctl
                       #:gaming? (eq? tier 'gaming))
                      (with-firewall #:lan-subnet lan-subnet
                                     #:extra-tcp-ports extra-tcp-ports)
                      (with-fail2ban #:lan-subnet lan-subnet)
                      (with-libressl-tools)))
