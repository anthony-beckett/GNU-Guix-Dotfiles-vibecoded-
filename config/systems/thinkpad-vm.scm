;;; config/systems/thinkpad-vm.scm --- VM variant, no LUKS
;;;
;;; The real ThinkPad config asks for a LUKS passphrase for a
;;; placeholder UUID, so its image cannot boot in a VM.  This
;;; variant loads that config and overrides only storage:
;;; no mapped devices, no swap, plain ext4 root.  Everything
;;; else -- desktop, hardening, packages, user -- is the real
;;; pipeline, which is the point of the VM test.
;;;   make vm
;;; then boot the qcow2 with OVMF (see Makefile).

(use-modules (gnu)
             (gnu system file-systems))

(let ((os (load (string-append (dirname (current-filename))
                       "/thinkpad-t450s.scm"))))
  (operating-system
    (inherit os)
    (host-name "thinkpad-vm")
    (kernel-arguments %default-kernel-arguments)
    (mapped-devices '())
    (swap-devices '())
    (file-systems
     (cons* (file-system
              (device (file-system-label "Guix_image"))
              (mount-point "/")
              (type "ext4"))
            ;; Label is "GNU-ESP", not "ESP": Guix's esp-partition
            ;; (gnu system image) and its vm-image-efi template
            ;; both use "GNU-ESP"; root-label is "Guix_image".
            (file-system
              (device (file-system-label "GNU-ESP"))
              (mount-point "/boot/efi")
              (type "vfat"))
            %base-file-systems))))
