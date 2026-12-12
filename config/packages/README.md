# Custom packages

Custom package definitions go here, as modules
`(config packages <name>)`.  Empty for now: the only package
variants in use (LibreSSL-built git/curl/wget) are defined
inside `config/security.scm`, next to the transform that
installs them.  A package that outgrows that, or one with no
transform attached, belongs here.
