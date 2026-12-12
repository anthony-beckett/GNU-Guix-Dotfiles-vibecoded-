;;; functional-os/services.scm --- services as transforms
;;;
;;; Services are added, not declared in a big list.  Each function
;;; returns a transform; the pipeline decides the order.

(define-module (functional-os services)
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
                      (operating-system-services os))))))

(define (add-services . services)
  "Return a transform adding each of SERVICES, in order."
  (lambda (os)
    (operating-system (inherit os)
      (services (append services
                        (operating-system-services os))))))

(define (remove-service service-type)
  "Return a transform removing every service of SERVICE-TYPE.
Useful for taking something out of %base-services or
%desktop-services without rebuilding the whole list by hand."
  (lambda (os)
    (operating-system (inherit os)
      (services (remove (lambda (service)
                          (eq? (service-kind service) service-type))
                        (operating-system-services os))))))
