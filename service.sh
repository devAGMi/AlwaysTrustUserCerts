#!/system/bin/sh
MODDIR=${0%/*}
APEX_CERT_DIR=/apex/com.android.conscrypt/cacerts
SYS_CERT_DIR=/system/etc/security/cacerts
printf "%s\n" "service: entry" >> "$MODDIR/log.txt" || exit 1
. "$MODDIR/cert-common.sh" 2>> "$MODDIR/log.txt" || {
    printf "%s\n" "Failed to load cert-common.sh" >> "$MODDIR/log.txt"
    exit 1
}

# Preserve a separate private source directory rather than copying into a
# module system/ overlay which can already be mounted on the destination.
STORE="$MODDIR/runtime-cacerts"
LABEL=u:object_r:system_security_cacerts_file:s0
identity() { stat -c '%d:%i' "$1" 2>/dev/null; }

bind_store() {
    local target="$1"
    [ -d "$target" ] || return 1
    if [ "$(identity "$target")" = "$STORE_ID" ]; then return 0; fi
    /system/bin/mount --bind "$STORE" "$target" || return 1
    [ "$(identity "$target")" = "$STORE_ID" ]
}

bind_in_namespace() {
    local pid="$1" target="$2"
    [ -d "/proc/$pid" ] || return 1
    if [ "$(identity "/proc/$pid/root$target")" = "$STORE_ID" ]; then return 0; fi
    /system/bin/nsenter --mount="/proc/$pid/ns/mnt" -- /system/bin/mount --bind "$STORE" "$target" || return 1
    [ "$(identity "/proc/$pid/root$target")" = "$STORE_ID" ]
}

monitor_zygote() {
    local zp child seen="" key start target kp kkey kstart kns keychain_seen="" ok
    while [ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ]; do
        for name in zygote zygote64; do
            for zp in $(pidof "$name" 2>/dev/null); do
                start=$(awk '{print $22}' "/proc/$zp/stat" 2>/dev/null)
                [ -n "$start" ] || continue
                key="$zp:$start"
                # Process a new zygote once. Do not repeatedly modify app-specific mounts.
                case " $seen " in *" $key "*) continue;; esac
                for target in $TARGETS; do
                    if bind_in_namespace "$zp" "$target"; then
                        log "Zygote $zp: $target mounted"
                    else
                        log "Zygote $zp: $target mount failed"
                    fi
                done
                # Existing direct children may have separate mount namespaces.
                for child in $(ps -A -o PID,PPID 2>/dev/null | awk -v p="$zp" '$2==p {print $1}'); do
                    for target in $TARGETS; do
                        bind_in_namespace "$child" "$target" || log "PID $child: $target mount failed"
                    done
                done
                seen="$seen $key"
            done
        done
        # KeyChain serves the CA aliases displayed by Android Settings.
        # It can start after the initial Zygote pass or have its own namespace.
        # Check only this platform service here, not arbitrary applications.
        for kp in $(pidof com.android.keychain 2>/dev/null); do
            kstart=$(awk '{print $22}' "/proc/$kp/stat" 2>/dev/null)
            kns=$(readlink "/proc/$kp/ns/mnt" 2>/dev/null)
            [ -n "$kstart" ] && [ -n "$kns" ] || continue
            kkey="$kp:$kstart:$kns"
            case " $keychain_seen " in *" $kkey "*) continue;; esac
            ok=1
            for target in $TARGETS; do
                if [ "$(identity "/proc/$kp/root$target")" = "$STORE_ID" ]; then
                    log "KeyChain $kp: $target already visible"
                elif bind_in_namespace "$kp" "$target" 2>> "$MODDIR/log.txt"; then
                    log "KeyChain $kp: $target mounted"
                else
                    log "KeyChain $kp: $target mount failed"
                    ok=0
                fi
            done
            # Avoid unbounded repeated mount attempts if the platform refuses.
            keychain_seen="$keychain_seen $kkey"
            [ "$ok" -eq 1 ] || log "KeyChain $kp: incomplete visibility; check namespace and SELinux"
        done
        sleep 5
    done
}

main() {
    log "service.sh"
    sdk=$(getprop ro.build.version.sdk)
    case "$sdk" in ''|*[!0-9]*) log "Invalid SDK"; return 1;; esac
    [ "$sdk" -ge 34 ] || { log "Legacy overlay handled in post-fs-data"; return 0; }

    while [ "$(getprop sys.boot_completed)" != 1 ]; do
        [ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || return 0
        sleep 1
    done

    # Wait for owner CE storage to become available (bounded; boot may occur
    # before the user unlocks the phone). Never fabricate empty input files.
    tries=0
    while [ "$(getprop sys.user.0.ce_available)" != true ] && [ "$tries" -lt 120 ]; do
        [ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || return 0
        sleep 1
        tries=$((tries + 1))
    done
    if [ "$(getprop sys.user.0.ce_available)" != true ]; then
        log "Owner unlock not confirmed; continuing with readable inputs only"
    fi

    # Avoid replacing a mounted source if the service is invoked twice.
    if [ -d "$STORE" ]; then
        old_id=$(identity "$STORE")
        for target in "$SYS_CERT_DIR" "$APEX_CERT_DIR"; do
            if [ -n "$old_id" ] && [ "$(identity "$target")" = "$old_id" ]; then
                log "Runtime store already mounted; reboot before rebuilding"
                return 1
            fi
        done
    fi
    stage="$MODDIR/.runtime-cacerts-new"
    [ ! -L "$stage" ] && [ ! -L "$STORE" ] || return 1
    rm -rf "$stage" || return 1
    mkdir -m 700 "$stage" || return 1
    source="$SYS_CERT_DIR"
    TARGETS="$SYS_CERT_DIR"
    if [ -d "$APEX_CERT_DIR" ]; then
        source="$APEX_CERT_DIR"
        TARGETS="$SYS_CERT_DIR $APEX_CERT_DIR"
    fi
    if ! copy_stock "$source" "$stage"; then
        log "Stock snapshot failed; leaving original trust stores untouched"
        rm -rf "$stage"
        return 1
    fi
    collect_user_certs "$stage"
    collect_external_certs "$stage"

    # Fail closed before any mount if copying or labeling did not succeed.
    for cert in "$stage"/*; do
        [ -f "$cert" ] && [ -s "$cert" ] || { log "Invalid staged file"; return 1; }
    done
    chown root:root "$stage" "$stage"/* &&
    chmod 755 "$stage" && chmod 644 "$stage"/* &&
    chcon "$LABEL" "$stage" "$stage"/* || {
        log "Permission/SELinux setup failed; no mounts applied"; return 1;
    }
    rm -rf "$STORE" && mv "$stage" "$STORE" || return 1
    STORE_ID=$(identity "$STORE")
    [ -n "$STORE_ID" ] || return 1
    for target in $TARGETS; do
        if bind_store "$target"; then
            log "Service namespace: $target mounted"
        else
            log "Service namespace: $target mount failed"
        fi
    done
    monitor_zygote &
    log "Certificate snapshot ready; reboot after changes or removal"
}
main
