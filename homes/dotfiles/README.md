# Dotfiles

This directory is deployed into `$HOME` as-is (`plain` layout)
by `homes/ajbeckett.scm`, via Guix Home's dotfiles service.

Drop your files in here, mirroring your home directory:

```
dotfiles/
├── .gitconfig
├── .guile
└── .config/
    └── ...
```

Then reconfigure (this repo lives at `~/Projects/Guix`):

```
guix home -L ~/Projects/Guix reconfigure ~/Projects/Guix/homes/ajbeckett.scm
```

Guix Home backs up anything already in `$HOME` that would clash,
so reconfiguring over an existing setup is safe. This directory
is empty on purpose right now — no dotfiles of yours were
available to put in it. Put yours here, keep the whole repo
under version control, and the home config travels with the
system configs.
