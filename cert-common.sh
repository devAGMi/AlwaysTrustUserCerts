#!/system/bin/sh
# Shared helpers. Inputs are copied into a private directory before publication.
log() {
    printf '%s %s\n' "$(date '+%m-%d %H:%M:%S')" "$*" >> "$MODDIR/log.txt"
}

cert_name_ok() {
    printf '%s\n' "$1" | grep -Eq '^[0-9a-f]{8}\.[0-9]+$'
}

# Android's user store may contain DER, PEM or zero-byte deletion tombstones.
# Check framing and decoding; use OpenSSL for full parsing when available.
normalize_cert() {
    local src="$1" dst="$2" der="$2.der" body="$2.body"
    [ -f "$src" ] && [ ! -L "$src" ] && [ -s "$src" ] || return 1
    rm -f "$dst" "$der" "$body"
    if grep -q -- '-----BEGIN CERTIFICATE-----' "$src"; then
        awk '
            { sub(/\r$/, "") }
            $0 == "-----BEGIN CERTIFICATE-----" && state == 0 { state=1; next }
            $0 == "-----END CERTIFICATE-----" && state == 1 { state=2; next }
            state == 1 && /^[A-Za-z0-9+\/=]+$/ { print; next }
            /^[[:space:]]*$/ { next }
            { bad=1 }
            END { if (bad || state != 2) exit 1 }
        ' "$src" > "$body" && base64 -d < "$body" > "$der" || {
            rm -f "$dst" "$der" "$body"; return 1;
        }
    else
        cp "$src" "$der" || { rm -f "$der"; return 1; }
    fi
    if [ ! -s "$der" ] || [ "$(od -An -N1 -tx1 "$der" | tr -d ' \n')" != 30 ]; then
        rm -f "$dst" "$der" "$body"; return 1
    fi
    if command -v openssl >/dev/null 2>&1; then
        openssl x509 -inform DER -in "$der" -out "$dst" 2>/dev/null || {
            rm -f "$dst" "$der" "$body"; return 1;
        }
    else
        base64 < "$der" > "$body" || {
            rm -f "$dst" "$der" "$body"; return 1;
        }
        {
            printf '%s\n' '-----BEGIN CERTIFICATE-----'
            tr -d '\r\n' < "$body" | fold -w 64
            printf '\n%s\n' '-----END CERTIFICATE-----'
        } > "$dst" || { rm -f "$dst" "$der" "$body"; return 1; }
    fi
    rm -f "$der" "$body"
    [ -s "$dst" ]
}

# Preserve stock entries and allocate the next suffix for hash collisions.
add_cert() {
    local src="$1" name="$2" dest="$3" hash i target temp
    cert_name_ok "$name" || return 1
    hash="${name%%.*}"
    temp="$dest/.pending"
    normalize_cert "$src" "$temp" || { log "Skipping invalid/empty $src"; return 1; }
    i=0
    while [ "$i" -lt 1024 ]; do
        target="$dest/$hash.$i"
        if [ ! -e "$target" ]; then
            mv "$temp" "$target" || { rm -f "$temp"; return 1; }
            log "Added $name as $hash.$i"
            return 0
        fi
        if cmp -s "$temp" "$target"; then
            rm -f "$temp"
            return 0
        fi
        i=$((i + 1))
    done
    rm -f "$temp"
    log "Too many collisions for $hash"
    return 1
}

collect_user_certs() {
    local dest="$1" dir cert
    # Only the device owner by default; do not elevate work-profile CAs globally.
    dir=/data/misc/user/0/cacerts-added
    [ -d "$dir" ] || { log "User CA directory unavailable: $dir"; return 0; }
    for cert in "$dir"/*; do
        [ -s "$cert" ] || continue
        add_cert "$cert" "${cert##*/}" "$dest"
    done
    return 0
}

copy_stock() {
    local source="$1" dest="$2" cert name count=0
    for cert in "$source"/*; do
        [ -f "$cert" ] && [ -s "$cert" ] || continue
        name="${cert##*/}"
        cert_name_ok "$name" || continue
        cp "$cert" "$dest/$name" && [ -s "$dest/$name" ] || return 1
        count=$((count + 1))
    done
    log "Stock CA count: $count ($source)"
    [ "$count" -gt 0 ]
}

# A shared-storage file is never trusted just because it is present.
# Its exact SHA-256 and hashed filename must be approved in a root-only list.
collect_external_certs() {
    local dest="$1" folder=/data/media/0/cert-add list="$MODDIR/approved.sha256"
    local cert name snapshot digest
    [ -d "$folder" ] || { log "cert-add directory unavailable: $folder"; return 0; }
    [ -f "$list" ] && [ ! -L "$list" ] || {
        log "cert-add skipped: root approval list missing or invalid"
        return 0
    }
    log "Scanning approved external CAs: $folder"
    [ "$(stat -c '%u:%a' "$list" 2>/dev/null)" = "0:600" ] || {
        log "Ignoring approval list: must be root-owned mode 600"; return 0;
    }
    for cert in "$folder"/*; do
        [ -f "$cert" ] && [ ! -L "$cert" ] && [ -s "$cert" ] || continue
        name="${cert##*/}"
        cert_name_ok "$name" || { log "External CA requires subject_hash_old.N: $name"; continue; }
        snapshot="$dest/.external"
        cp "$cert" "$snapshot" || { rm -f "$snapshot"; continue; }
        digest=$(sha256sum "$snapshot") || { rm -f "$snapshot"; continue; }
        digest="${digest%% *}"
        if grep -Fxq "$digest  $name" "$list"; then
            add_cert "$snapshot" "$name" "$dest"
        else
            log "External CA not approved: $name"
        fi
        rm -f "$snapshot"
    done
    return 0
}
