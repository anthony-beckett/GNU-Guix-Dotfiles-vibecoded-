# Custom system services

Custom system-level service definitions go here, as modules
`(config services <name>)`.  Empty for now: every service in
the formed configs is a Guix (or nonguix) service configured
by a transform in `config/*.scm`, not a service defined here.
When one is needed -- the per-user encrypted homes project
(DOCUMENTATION.md §11.1) is the likely first -- it lands here
and a transform in the library adds it.
