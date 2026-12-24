export GUIX_PROFILE="$HOME/.guix-profile"
[ -r "$GUIX_PROFILE/etc/profile" ] && . "$GUIX_PROFILE/etc/profile"
export GUILE_LOAD_PATH="$XDG_CONFIG_HOME/guile:$HOME/.guix-profile/share/guile/site/3.0:$GUILE_LOAD_PATH"
