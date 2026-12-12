;;; config/identity.scm --- who / where / what language this machine is
;;;
;;; Each function takes an operating-system and returns an
;;; operating-system with one field changed.  Nothing else moves.

(define-module (config identity)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:export (set-host-name
            set-timezone
            set-locale
            set-keyboard-layout))

(define (set-host-name name)
  "Return a transform setting the host name to NAME."
  (lambda (os)
    (operating-system (inherit os)
      (host-name name))))

(define (set-timezone timezone)
  "Return a transform setting the time zone to TIMEZONE,
e.g. \"Australia/Adelaide\" or \"Etc/UTC\"."
  (lambda (os)
    (operating-system (inherit os)
      (timezone timezone))))

(define (set-locale locale)
  "Return a transform setting the locale to LOCALE,
e.g. \"en_AU.utf8\"."
  (lambda (os)
    (operating-system (inherit os)
      (locale locale))))

(define (set-keyboard-layout layout)
  "Return a transform setting the keyboard layout to LAYOUT,
an XKB layout name, e.g. \"us\".  There is no \"au\" layout
in xkeyboard-config; Australian keyboards use \"us\".  Name
only -- no variant/model/options; extend if ever needed."
  (lambda (os)
    (operating-system (inherit os)
      (keyboard-layout (keyboard-layout layout)))))
