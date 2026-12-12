;;; functional-os/boot.scm --- bootloader and file systems as transforms
;;;
;;; The bare minimum OS boots from /dev/sda with a root file system
;;; labelled "guix-root".  A formed config replaces those with the
;;; real disk, via the transforms below.

(define-module (functional-os boot)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (srfi srfi-1)
  #:export (use-bios-bootloader
            use-efi-bootloader
            set-root-file-system
            add-file-system))

(define (use-bios-bootloader target)
  "Return a transform using GRUB in legacy BIOS mode on TARGET,
e.g. \"/dev/sda\"."
  (lambda (os)
    (operating-system (inherit os)
      (bootloader (bootloader-configuration
                   (bootloader grub-bootloader)
                   (targets (list target)))))))

(define (use-efi-bootloader target)
  "Return a transform using GRUB in UEFI mode, with the EFI system
partition mounted at TARGET, e.g. \"/boot/efi\"."
  (lambda (os)
    (operating-system (inherit os)
      (bootloader (bootloader-configuration
                   (bootloader grub-efi-bootloader)
                   (targets (list target)))))))

(define* (set-root-file-system device #:key (type "ext4"))
  "Return a transform making DEVICE the root file system.
DEVICE is a file-system device object, e.g.
(file-system-label \"guix-root\") or (uuid \"...\" 'ext4).
Any existing \"/\" entry is removed first, so this replaces the
bare minimum's placeholder root instead of duplicating it."
  (lambda (os)
    (operating-system (inherit os)
      (file-systems
       (cons (file-system (device device)
                          (mount-point "/")
                          (type type))
             (remove (lambda (fs)
                       (string=? (file-system-mount-point fs) "/"))
                     (operating-system-file-systems os)))))))

(define (add-file-system fs)
  "Return a transform adding the file-system FS."
  (lambda (os)
    (operating-system (inherit os)
      (file-systems (cons fs
                          (operating-system-file-systems os))))))
