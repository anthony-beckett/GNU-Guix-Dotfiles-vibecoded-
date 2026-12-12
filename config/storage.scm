;;; config/storage.scm --- encryption, swap, and hibernation
;;;
;;; Every machine in this project is encrypted: the root file
;;; system lives in a LUKS volume, and on the laptops the swap
;;; lives in one too, so hibernation does not write RAM -- keys,
;;; passwords, the lot -- to a plaintext disk.
;;;
;;; The disk layout itself is Anthony's to fill in (see the
;;; CHANGE-ME notes in the formed configs): these transforms take
;;; the LUKS partition's UUID as an argument, and that UUID comes
;;; from `cryptsetup luksUUID /dev/...` on the real disk.  The
;;; placeholder UUIDs below are obviously fake -- all zeroes for
;;; root, all ones for swap -- so a config that still has them
;;; fails loudly instead of silently encrypting the wrong disk.
;;;
;;; Ordering in a pipeline:
;;;   (set-root-file-system ...) first, then (with-luks-root ...):
;;;   with-luks-root replaces the "/" entry's device with
;;;   /dev/mapper/cryptroot.  Swap and hibernate are independent
;;;   of it, but with-hibernate must name the same swap device
;;;   with-encrypted-swap created.
;;;
;;; Note: mapped-device takes (targets (list ...)), not the
;;; singular (target ...) the 1.5.0 manual still documents --
;;; the singular field is rejected as extraneous when the
;;; config is evaluated (found 2026-12-13).
;;;
;;; Honest limits:
;;;  * The EFI partition stays unencrypted, as it must: GRUB
;;;    needs to read it before anything is unlocked.
;;;  * Hibernation needs swap at least as large as RAM -- the
;;;    Guix manual says hibernation uses at most half the RAM in
;;;    the configured swap space, so size generously, at least
;;;    RAM-sized.  It also needs the kernel resume= argument,
;;;    which with-hibernate adds.  Resume from an encrypted swap
;;;    is the fiddliest part of this whole project: the initrd
;;;    must unlock the swap volume before the kernel can resume
;;;    from it.  Test it on the real laptop (suspend to disk,
;;;    reboot, check it comes back) before relying on it.
;;;  * ZRAM cannot hibernate -- it is RAM, not disk -- so the
;;;    laptops get disk swap, and only the Ryzen desktop gets
;;;    zram.  The CRT desktop gets neither: its CPU is too weak
;;;    for compression to be a win, and its swap needs do not
;;;    matter enough to spend a disk partition on.

(define-module (config storage)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu system file-systems)
  #:use-module (gnu system mapped-devices)
  #:use-module (gnu system uuid)
  #:use-module (gnu services linux)
  #:use-module (srfi srfi-1)
  #:use-module (config services)
  #:export (%btrfs-layout
            with-luks-root
            with-encrypted-swap
            with-hibernate
            with-zram
            with-btrfs-layout))

(define %luks-root-placeholder-uuid
  "00000000-0000-0000-0000-000000000000")

(define %luks-swap-placeholder-uuid
  "11111111-1111-1111-1111-111111111111")

(define* (with-luks-root #:key
                         (source (uuid %luks-root-placeholder-uuid))
                         (target "cryptroot"))
  "Return a transform putting the root file system in a LUKS
volume.  SOURCE identifies the LUKS partition -- a (uuid ...)
from `cryptsetup luksUUID` on the real disk.  TARGET is the
mapped-device name, so the root device becomes
\"/dev/mapper/TARGET\".  Apply after (set-root-file-system ...).
CHANGE-ME: replace the placeholder UUID with the real one."
  (lambda (os)
    (let ((devices (cons (mapped-device
                          (source source)
                          (targets (list target))
                          (type luks-device-mapping))
                         (operating-system-mapped-devices os))))
      (operating-system (inherit os)
        (mapped-devices devices)
        (file-systems
         (map (lambda (fs)
                (if (string=? (file-system-mount-point fs) "/")
                    (file-system (inherit fs)
                      (device (string-append "/dev/mapper/" target))
                      (dependencies devices))
                    fs))
              (operating-system-file-systems os)))))))

(define* (with-encrypted-swap #:key
                               (source (uuid %luks-swap-placeholder-uuid))
                               (target "cryptswap"))
  "Return a transform adding an encrypted swap device: a LUKS
volume mapped to \"/dev/mapper/TARGET\", used as swap.  SOURCE
is the LUKS partition's (uuid ...) from `cryptsetup luksUUID`.
Pair with (with-hibernate) on a laptop that must suspend to
disk.  CHANGE-ME: replace the placeholder UUID with the real one."
  (lambda (os)
    (let ((devices (cons (mapped-device
                          (source source)
                          (targets (list target))
                          (type luks-device-mapping))
                         (operating-system-mapped-devices os))))
      (operating-system (inherit os)
        (mapped-devices devices)
        (swap-devices
         (cons (swap-space
                (target (string-append "/dev/mapper/" target))
                (dependencies devices))
               (operating-system-swap-devices os)))))))

(define* (with-hibernate #:key (resume-device "/dev/mapper/cryptswap"))
  "Return a transform adding the kernel resume= argument for
hibernation, pointing at RESUME-DEVICE -- the swap device
(with-encrypted-swap) created.  Without this the kernel does
not know where the hibernation image lives, and resume silently
does not happen.  See the header comment: test resume on the
real machine before relying on it."
  (lambda (os)
    (operating-system (inherit os)
      (kernel-arguments
       (cons (string-append "resume=" resume-device)
             (operating-system-kernel-arguments os))))))

(define* (with-zram #:key (size "16G") (algorithm 'zstd))
  "Return a transform adding a zram compressed swap device of
SIZE, using ALGORITHM ('zstd is the fast, well-compressing
default; 'lz4 is faster still, 'lzo the conservative one).
Zram is better than zswap here: it needs no disk swap device
at all, and on a 32 GiB machine a 16G zram (half of RAM) is
the usual sizing.  Do NOT use this where hibernation is
needed -- zram is RAM, and you cannot hibernate to RAM."
  (add-service
   (service zram-device-service-type
            (zram-device-configuration
             (size size)
             (compression-algorithm algorithm)))))

;;; --- btrfs subvolume layout -------------------------------------------
;;;
;;; Flat, openSUSE-style layout on one btrfs pool (the LUKS
;;; volume, labelled "guix-root"):
;;;
;;;   @          -> /            the system itself
;;;   @gnu       -> /gnu         the store, and everything under it
;;;   @home      -> /home
;;;   @var       -> /var         logs, spool, daemon state
;;;   @snapshots -> /.snapshots  where snapshots of @ live
;;;
;;; Why /gnu is its own subvolume: the store is huge and churns
;;; on every pull and reconfigure.  If it lived inside @, every
;;; snapshot of the system would drag the store along with it,
;;; and rolling the system back would drag the store back too.
;;; Separate, it is untouched by snapshots of @ -- and Guix's
;;; own generations are the rollback mechanism anyway, so the
;;; snapshots are a safety net, not the plan.
;;;
;;; Why /var is its own subvolume: logs and daemon state change
;;; constantly.  Keeping them out of @ keeps snapshots of the
;;; system small and clean.
;;;
;;; Why @snapshots exists: snapshots of @ have to live
;;; somewhere that is not itself snapshotted.  /.snapshots is
;;; that place.  The btrfs top level is not mounted anywhere in
;;; normal use; to take a snapshot, mount it on demand
;;; (e.g. `mount -o subvol=/ /dev/mapper/cryptroot /mnt/btrfs`)
;;; and run `btrfs subvolume snapshot /mnt/btrfs/@
;;; /mnt/btrfs/@snapshots/@-2026-12-10`.
;;;
;;; The subvolumes must exist before the first reconfigure --
;;; Guix will not create them.  At install time, after
;;; unlocking and formatting:
;;;   mount /dev/mapper/cryptroot /mnt
;;;   btrfs subvolume create /mnt/@
;;;   btrfs subvolume create /mnt/@gnu
;;;   btrfs subvolume create /mnt/@home
;;;   btrfs subvolume create /mnt/@var
;;;   btrfs subvolume create /mnt/@snapshots
;;;   umount /mnt
;;;
;;; GRUB only mounts a btrfs partition at its top level during
;;; early boot, so it needs to know which subvolume the store
;;; lives on.  Guix extracts that from the operating-system
;;; configuration itself (the file-system entry for /gnu) and
;;; prepends it to the kernel and initrd paths in grub.cfg --
;;; that is the Guix manual's documented behaviour, not a
;;; hope.  The VM test is still the check that it works on a
;;; real boot.

(define %btrfs-layout
  '(("@" . "/")
    ("@gnu" . "/gnu")
    ("@home" . "/home")
    ("@var" . "/var")
    ("@snapshots" . "/.snapshots")))

(define* (with-btrfs-layout #:key (layout %btrfs-layout)
                             (options "compress=zstd"))
  "Return a transform replacing the root file system with a
btrfs subvolume layout (see %btrfs-layout).  The \"/\" entry
becomes btrfs on the same device it already had -- normally
/dev/mapper/cryptroot after (with-luks-root) -- with
\"subvol=@\"; every other entry in LAYOUT becomes a btrfs
file system on the same device, with \"subvol=<name>\".
OPTIONS (compression) is appended to every subvolume's
options; noatime goes in the flags field, where the manual
says file-system-independent mount options belong.  @gnu is
needed-for-boot? -- the store must be mounted in the initrd,
or the system comes up with an empty /gnu.  check? is off:
btrfs check is an offline tool, not a boot-time fsck.  Apply after (with-luks-root),
and only once the subvolumes exist on the disk -- see the
header comment for the install-time commands."
  (lambda (os)
    (let* ((file-systems (operating-system-file-systems os))
           (root (find (lambda (fs)
                         (string=? (file-system-mount-point fs) "/"))
                       file-systems))
           (device (file-system-device root))
           (dependencies (file-system-dependencies root))
           (subvolume-options
            (lambda (name)
              (string-append "subvol=" name "," options)))
           (rest (remove (lambda (fs)
                           (string=? (file-system-mount-point fs) "/"))
                         file-systems)))
      (operating-system (inherit os)
        (file-systems
         (append (list (file-system (inherit root)
                         (type "btrfs")
                         (options (subvolume-options "@"))
                         (flags (cons 'no-atime
                                      (file-system-flags root)))
                         (needed-for-boot? #t)
                         (check? #f)))
                 (map (lambda (entry)
                        (file-system
                         (device device)
                         (mount-point (cdr entry))
                         (type "btrfs")
                         (options (subvolume-options (car entry)))
                         (flags '(no-atime))
                         (needed-for-boot?
                          (string=? (car entry) "@gnu"))
                         (create-mount-point? #t)
                         (check? #f)
                         (dependencies dependencies)))
                      (remove (lambda (entry)
                                (string=? (cdr entry) "/"))
                              layout))
                 rest))))))
