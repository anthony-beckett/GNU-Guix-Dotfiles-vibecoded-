;;; config/services.scm --- services as transforms
;;;
;;; Services are added, not declared in a big list.  Each function
;;; returns a transform; the pipeline decides the order.
;;;
;;; The accessors here are operating-system-user-services, NOT
;;; operating-system-services: the latter appends Guix's essential
;;; services (system, etc, profile, shepherd-root...) to the user
;;; list (gnu/system.scm), so feeding its result back into the
;;; services field duplicates every essential service and the
;;; build fails folding them.  That bug was in this file until
;;; 2026-12-20; it is why nothing evaluated.  Read-only inspection
;;; (the tests) may use operating-system-services.

(define-module (config services)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu services)
  #:use-module (srfi srfi-1)
  #:export (add-service
            add-services
            remove-service))

(define (add-service service)
  "Return a transform adding SERVICE to the operating-system."
  (lambda (os)
    (operating-system (inherit os)
      (services (cons service
                      (operating-system-user-services os))))))

(define (add-services . services)
  "Return a transform adding each of SERVICES, in order."
  (lambda (os)
    (operating-system (inherit os)
      (services (append services
                        (operating-system-user-services os))))))

(define (remove-service service-type)
  "Return a transform removing every service of SERVICE-TYPE.
Useful for taking something out of %base-services or
%desktop-services without rebuilding the whole list by hand."
  (lambda (os)
    (operating-system (inherit os)
      (services (remove (lambda (service)
                          (eq? (service-kind service) service-type))
                        (operating-system-user-services os))))))
