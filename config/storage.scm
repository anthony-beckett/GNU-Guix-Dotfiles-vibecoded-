;;; config/storage.scm --- single-password encryption and LUKS2
;;;
;;; Storage is defined in each machine instantiation file
;;; (config/systems/*.scm): mapped-devices, file-systems and swap
;;; are literal definitions there, because they are particular to
;;; that machine's disk.  This module keeps only the two pieces
;;; that are genuinely shared mechanism, not layout:
;;;
;;;   1. Single-password encryption: one passphrase unlocking both
;;;      root and swap (single-password-luks-lvm, below).
;;;   2. LUKS2: how to format a volume Guix + GRUB can actually
;;;      boot from (this header).
;;;
;;; --- LUKS2 -------------------------------------------------------
;;;
;;; Guix formats nothing itself -- cryptsetup does, at install
;;; time -- and Guix's initrd opens whatever cryptsetup created:
;;; the Manual's "Automatic LUKS Master Key Passing" (Bootloader
;;; Configuration) documents the initrd reading a master key GRUB
;;; passes it, with a "luks2_mount" line for LUKS2 volumes, so
;;; LUKS2 is a supported shape, not a hack.  Two constraints
;;; decide the format command:
;;;
;;;   * GRUB must unlock the volume holding /gnu/store, because
;;;     the kernel and initrd live there.  GRUB's luks2 module
;;;     supports only the PBKDF2 key derivation, NOT Argon2 --
;;;     cryptsetup's LUKS2 default (Guix issue 55723, "Full disk
;;;     encryption with grub-efi and LUKS2").  A volume formatted
;;;     with the Argon2id default cannot be unlocked by GRUB and
;;;     the machine will not boot.
;;;   * So format with PBKDF2 explicitly:
;;;
;;;       cryptsetup luksFormat --type luks2 --pbkdf pbkdf2 \
;;;         --pbkdf-force-iterations 600000 /dev/<partition>
;;;
;;;     (600,000 is OWASP's PBKDF2-HMAC-SHA256 floor; cryptsetup
;;;     benchmarks by default, and GRUB unlocks slowly, so do not
;;;     raise it blindly -- every boot pays it twice over, once
;;;     in GRUB.  Actually once: see master-key passing below.)
;;;
;;;   * With that, one prompt at boot: GRUB cryptomounts the
;;;     volume, retains the master key, and Guix's generated
;;;     grub.cfg passes it to the initrd, which opens the volume
;;;     with `cryptsetup open --volume-key-file` and only prompts
;;;     if that fails (Manual, "Automatic LUKS Master Key
;;;     Passing").  No configuration is required for this; Guix
;;;     loads the procfs/luks GRUB modules automatically when a
;;;     luks-device-mapping is declared.
;;;
;;; --- Single password for root + swap -----------------------------
;;;
;;; Two separate LUKS partitions (root, swap) would prompt twice:
;;; master-key passing covers only the device holding the store,
;;; and luks-device-mapping's #:key-file argument (Manual,
;;; "Mapped Devices") needs the key file available at unlock
;;; time, which for swap is before the root volume is mounted --
;;; a key file inside root cannot unlock swap, and one on the
;;; unencrypted EFI partition would defeat the encryption.
;;;
;;; The mechanism that gives one prompt is one LUKS volume with
;;; LVM inside it: the volume unlocks once (GRUB, master key
;;; passed to the initrd), LVM activates from the unlocked
;;; volume, and root and swap are logical volumes in it.  Swap
;;; is then encrypted by construction, and hibernation resumes
;;; from the swap logical volume.  That is what
;;; single-password-luks-lvm builds: the mapped-devices list for
;;; a machine definition.  The file-systems and swap-devices
;;; that use those devices are still written literally in the
;;; machine file, with (dependencies ...) naming them.
;;;
;;; Desktops without swap need none of this: a single LUKS
;;; mapped-device written literally in the machine file is the
;;; whole story (see config/systems/cyberia.scm).
;;;
;;; Note: mapped-device takes (targets (list ...)), not the
;;; singular (target ...) the 1.5.0 manual documents -- the
;;; singular field is rejected as extraneous when the config is
;;; evaluated (found 2026-12-13).  The devel manual documents
;;; both fields (Mapped Devices); this code uses targets.
;;;
;;; Honest limits:
;;;  * The EFI partition stays unencrypted, as it must: GRUB
;;;    needs to read it before anything is unlocked.
;;;  * Hibernation needs swap at least as large as RAM -- the
;;;    Manual (Swap Space) says hibernation uses at most half
;;;    the RAM in the configured swap space, so size generously,
;;;    at least RAM-sized.  It also needs the kernel resume=
;;;    argument, written literally in the laptop machine files.
;;;    Test resume on the real laptop (suspend to disk, reboot,
;;;    check it comes back) before relying on it.
;;;  * Nothing here has been booted yet.  The LUKS2 + PBKDF2 +
;;;    LVM shape is assembled from the Manual sections cited
;;;    above and Guix issue 55723; first install is the proof.

(define-module (config storage)
  #:use-module (gnu system mapped-devices)
  #:use-module (gnu system uuid)
  #:export (single-password-luks-lvm))

(define* (single-password-luks-lvm #:key luks-uuid
                                   (volume-group "vg0")
                                   (logical-volumes '("root" "swap"))
                                   (allow-discards? #t))
  "Return the mapped-devices list for single-password
encryption: one LUKS volume (LUKS-UUID, a string from
`cryptsetup luksUUID` on the real disk, formatted as in the
header comment) mapped to /dev/mapper/cryptroot, holding the
LVM volume group VOLUME-GROUP with LOGICAL-VOLUMES activated
from it.  Logical volume names in Guix are \"<group>-<name>\"
(Manual, Mapped Devices, lvm-device-mapping), so the default
devices are /dev/mapper/vg0-root and /dev/mapper/vg0-swap.
One passphrase unlocks both.  ALLOW-DISCARDS? passes TRIM
through to the SSD (luks-device-mapping's #:allow-discards?
argument); set it #f on a spinning disk or if you would
rather not leak which blocks are free.
The machine file splices this into its mapped-devices and
names the resulting devices in its literal file-systems /
swap-devices definitions, with dependencies on this list."
  (list (mapped-device
         (source (uuid luks-uuid))
         (targets (list "cryptroot"))
         (type luks-device-mapping)
         (arguments (if allow-discards?
                        '(#:allow-discards? #t)
                        '())))
        (mapped-device
         (source volume-group)
         (targets (map (lambda (name)
                         (string-append volume-group "-" name))
                       logical-volumes))
         (type lvm-device-mapping))))
