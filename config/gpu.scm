;;; config/gpu.scm --- GPU compute: ROCm (AMD) and CUDA (NVIDIA)
;;;
;;; Two stacks, two very different Guix stories:
;;;
;;; ROCm is free software and is in Guix proper: the HIP/ROCm
;;; stack (40+ packages, ROCm 7.1.1) was absorbed from the
;;; Guix-HPC channel, with a --amd-gpu package transformation
;;; for targeting a specific GPU architecture (Manual §9.1.2,
;;; "--amd-gpu=targets").  No extra channel.  The kernel side
;;; is amdgpu + its firmware, which this project already gets
;;; from (use-nonguix-kernel) on the Ryzen machine.
;;;
;;; CUDA is proprietary and is NOT in Guix or nonguix.  The
;;; cuda-dev package lives in the guix-science-nonfree
;;; channel (see channels.scm; introduction verified
;;; 2026-12-14 against that repo's README), with substitutes
;;; from guix.bordeaux.inria.fr.  The driver side is nonguix's
;;; nvda, already here via (with-nvidia).  libcuda.so comes
;;; from the driver, not the toolkit: Guix CUDA applications
;;; commonly need LD_PRELOAD pointing at the driver's
;;; libcuda.so (documented by the Guix-HPC/NumPEx tutorials);
;;; on Guix System with nonguix's nvda in the profile the
;;; search paths are set up, but verify with the first real
;;; program, do not assume.
;;;
;;; Computer vision / AI userland (OpenCV, PyTorch, ONNX) is
;;; deliberately NOT baked into the system profile: it churns
;;; faster than the OS, and Guix shells/manifests per project
;;; are the right granularity (Cookbook ch. 7-8).  This
;;; module installs the toolchains and runtimes those shells
;;; build against.  Whether Guix's python-pytorch / opencv
;;; variants are ROCm/CUDA-enabled at the pinned commits is
;;; unverified -- check `guix search' / package properties
;;; before planning around them; the fallback is a
;;; Distrobox/Podman container with the vendor wheels, GPU
;;; passed through, which this project's container setup
;;; already supports.
;;;
;;; GPU target identifiers: run
;;;   guix shell rocminfo -- rocm_agent_enumerator
;;; on the Ryzen machine to get its gfxNNNN identifier
;;; (Manual §9.1.2), then build project packages with
;;; --amd-gpu=<id>.  Packages built without it use Guix's
;;; default target set, which may not include a consumer
;;; Radeon -- that is the first thing to check if a ROCm
;;; program reports no usable device.  HSA_OVERRIDE_GFX_VERSION
;;; is the usual consumer-card workaround; treat it as a
;;; diagnostic, not a configuration.

(define-module (config gpu)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu packages)
  #:use-module (config packages)
  #:export (with-rocm
            with-cuda))

(define (with-rocm)
  "Return a transform adding the ROCm/HIP toolchain and
runtime libraries to the global profile: rocminfo (device
enumeration), the HIP compiler toolchain, MIOpen (deep
learning primitives), and the rocBLAS/rocFFT/rocRAND math
libraries computer-vision and AI frameworks link against.
All from Guix proper; no channel beyond the default.
The user needs the \"render\" group for /dev/dri/renderD*
-- (config users) adds it by default.  Apply on the Ryzen
machine, after (use-nonguix-kernel): ROCm needs the amdgpu
firmware that transform provides."
  (apply add-packages
         (map specification->package
              '("rocminfo"
                "rocm-toolchain"
                "miopen"
                "rocblas"
                "rocfft"
                "rocrand"
                "hipblas"))))

(define (with-cuda)
  "Return a transform adding the CUDA toolkit to the global
profile.  Requires the guix-science-nonfree channel
(channels.scm) -- without it, specification->package fails
at evaluation, which is intentional: a CUDA config that
silently lacks CUDA is worse than one that refuses to load.
Apply before (with-nvidia) in the pipeline, so the NVIDIA
transformation's mesa->nvda graft sees these packages.
The public package is cuda-dev (a metapackage; cuda-toolkit
itself is hidden and specification->package cannot see it --
checked 2026-12-24), pinned @12.8 because CUDA 13 dropped
Maxwell/Pascal.  Driver/toolkit version pairing matters: the toolkit must
not require a newer driver than nvda-580 provides; check
`nvidia-smi' (maximum supported CUDA version) against
`nvcc --version' at first boot."
  (add-packages (specification->package "cuda-dev@12.8")))
