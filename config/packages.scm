;;; config/packages.scm --- globally-installed packages as transforms

(define-module (config packages)
  #:use-module (gnu)
  #:use-module (gnu system)
  #:use-module (gnu packages)
  #:export (add-packages
            add-package
            with-dev-tools
            with-latex
            with-arduino-tools))

(define (add-packages . packages)
  "Return a transform adding PACKAGES to the global profile."
  (lambda (os)
    (operating-system (inherit os)
      (packages (append packages
                        (operating-system-packages os))))))

(define (add-package package)
  "Return a transform adding a single PACKAGE to the global profile."
  (apply add-packages (list package)))

(define (with-dev-tools)
  "Return a transform adding the software-engineering toolkit
to the global profile: a C toolchain (gcc-toolchain, make,
gdb, pkg-config), Python, and Guile.  No stock git here --
with-hardened-base already installs a LibreSSL-built git, and
Guix errors on two variants of one package in the profile."
  (apply add-packages
         (map specification->package
              '("gcc-toolchain" "make" "gdb" "pkg-config"
                "python" "guile"))))

(define (with-latex)
  "Return a transform adding a usable LaTeX setup -- the modular
TeX Live, not the 4+ GiB monolithic `texlive` package: the
basic scheme, the recommended LaTeX and font collections, and
rubber (a build wrapper).  A subset of the Guix manual's
frugal starting set (which also lists babel-french,
tabularray and texdoc).  If a document fails on a missing .sty, add the
matching texlive-* package -- `guix search texlive <name>`
finds it -- rather than switching to the monolith."
  (apply add-packages
         (map specification->package
              '("texlive-scheme-basic"
                "texlive-collection-latexrecommended"
                "texlive-collection-fontsrecommended"
                "rubber"))))

(define (with-arduino-tools)
  "Return a transform adding the Arduino toolchain: the AVR
cross-compiler (gcc-cross-avr-toolchain) and avrdude for
flashing, and arduino-cli (in Guix proper since 2026; an
earlier version of this docstring said it was not).  The
Arduino IDE itself is still not in Guix's own channel; run
it in a Distrobox container (with-podman is in every
machine) or add a third-party channel that ships it.  Serial-port access needs
the \"dialout\" group, which (config users) adds by
default."
  (apply add-packages
         (map specification->package
              '("gcc-cross-avr-toolchain" "avrdude"
                "arduino-cli"))))
