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
;;;  * OpenDoas: Guix gained an official opendoas-service-type
;;;    only recently (in (gnu services admin), Guix 1.5 / devel).
;;;    If your Guix is older than that, with-opendoas will fail
;;;    to load and you need the custom-service version documented
;;;    in DOCUMENTATION.md instead.
;;;  * Nothing here is a substitute for full-disk encryption or
;;;    for keeping the system updated.  Those are separate
;;;    decisions, in DOCUMENTATION.md.

(define-module (config security)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu system setuid)
  #:use-module (gnu packages admin)
  #:use-module (gnu packages tls)
  #:use-module (gnu services admin)
  #:use-module (gnu services base)
  #:use-module (gnu services linux)
  #:use-module (gnu services sysctl)
  #:use-module (gnu services networking)
  #:use-module (gnu services ssh)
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
    ("fs.protected_hardlinks" . "1")
    ("fs.protected_symlinks" . "1")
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
;;; (package-input-rewriting), applied to one package at a time.

(define libressl-instead-of-openssl
  (package-input-rewriting `((,openssl . ,libressl))))

(define (with-libressl-tools)
  "Return a transform adding LibreSSL-built git, curl and wget to
the global profile.  It does not -- and cannot, honestly -- replace
OpenSSL system-wide; see the header comment."
  (lambda (os)
    (operating-system (inherit os)
      (packages (append (list (libressl-instead-of-openssl
                               (specification->package "git"))
                              (libressl-instead-of-openssl
                               (specification->package "curl"))
                              (libressl-instead-of-openssl
                               (specification->package "wget"))
                              libressl)
                        (operating-system-packages os))))))

;;; --- OpenDoas instead of sudo -----------------------------------------
;;;
;;; doas is ~400 lines where sudo is ~200,000.  The rule below is
;;; the whole policy: members of wheel may run anything, with a
;;; password, and nothing else.  No nopass rules anywhere.

(define (with-opendoas)
  "Return a transform adding the OpenDoas service, wheel-only,
password required.  Requires a recent Guix (see header comment)."
  (add-service
   (service opendoas-service-type
            (opendoas-configuration
             (rules (list (opendoas-permit-rule
                           (identity ":wheel"))))))))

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
       (delete (file-like->setuid-program
                (file-append sudo "/bin/sudo"))
               (delete (file-like->setuid-program
                        (file-append sudo "/bin/sudoedit"))
                       (operating-system-privileged-programs os)))))))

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
              (operating-system-kernel-arguments os))))))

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

(define (with-firewall)
  "Return a transform adding an nftables firewall: drop inbound
by default, allow loopback, established/related, ICMP, and SSH."
  (add-service
   (service nftables-service-type
            (nftables-configuration
             (ruleset
              (plain-file "nftables.conf"
                          "table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state invalid drop
    ct state { established, related } accept
    iifname \"lo\" accept
    ip protocol icmp accept
    ip6 nexthdr icmpv6 accept
    tcp dport ssh accept
  }
  chain forward {
    type filter hook forward priority 0; policy drop;
  }
  chain output {
    type filter hook output priority 0; policy accept;
  }
}
"))))))

;;; --- hardened SSH --------------------------------------------------------
;;;
;;; Key-only SSH: no password authentication, no root login with a
;;; password, no empty passwords, no X11 forwarding.  Do not add
;;; this together with (with-ssh) -- this is the SSH service.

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
             (permit-root-login 'prohibit-password)
             (allow-empty-passwords? #f)
             (x11-forwarding? #f)))))

;;; --- the base security profile -------------------------------------------
;;;
;;; One function for the security baseline every machine in this
;;; project gets.  Gaming machines pass #:gaming? #t (sysctl only);
;;; everything else is identical.
(define* (with-hardened-base #:key (gaming? #f))
  (compose-transforms (with-opendoas)
                      (without-sudo)
                      (with-hardened-kernel-arguments)
                      (with-hardened-sysctl #:gaming? gaming?)
                      (with-firewall)
                      (with-libressl-tools)))
