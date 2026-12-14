#!/system/bin/sh
MODDIR=${0%/*}
SYS_CERT_DIR=/system/etc/security/cacerts
: > "$MODDIR/log.txt" || exit 1
printf "%s\n" "post-fs-data: entry" >> "$MODDIR/log.txt"
. "$MODDIR/cert-common.sh" 2>> "$MODDIR/log.txt" || {
    printf "%s\n" "Failed to load cert-common.sh" >> "$MODDIR/log.txt"
    exit 1
}
log "post-fs-data"
sdk=$(getprop ro.build.version.sdk)
case "$sdk" in ''|*[!0-9]*) log "Invalid SDK"; exit 1;; esac

# On modern Android do not overlay individual files during early boot.
if [ "$sdk" -ge 34 ]; then
    touch "$MODDIR/skip_mount" || exit 1
    log "Deferred CA collection to late service (SDK $sdk)"
    exit 0
fi

# Legacy path: retain Magisk's early system overlay.
overlay="$MODDIR$SYS_CERT_DIR"
mkdir -p "$overlay" || exit 1
rm -f "$overlay"/* || exit 1
if ! copy_stock "$SYS_CERT_DIR" "$overlay"; then
    touch "$MODDIR/skip_mount"
    log "Legacy stock copy failed; refusing overlay"
    exit 1
fi
collect_user_certs "$overlay"
chown root:root "$overlay" "$overlay"/* &&
chmod 755 "$overlay" && chmod 644 "$overlay"/* || {
    touch "$MODDIR/skip_mount"; exit 1;
}
rm -f "$MODDIR/skip_mount"
