# Sourced by Umbrel before Compose, including when this app is a dependency.
if [[ -n "${EXPORTS_APP_ID:-}" && "${EXPORTS_APP_ID}" == "${app:-}" ]]; then
    # Optional companions do not have to replace the selected Bitcoin provider.
    # Look only for their manifests. Never source scripts or read another app's data.
    paperclip_export_indexers() {
        export APP_PAPERCLIP_INDEXERS=''
        [[ "${UMBREL_ROOT:-}" == /* ]] || return 0
        local id dir
        for id in paulscode-fulcrum-pruned paulscode-electrs-pruned kilombino-electrs-pruned; do
            dir="$UMBREL_ROOT/app-data/$id"
            if [[ ! -L "$dir" && -f "$dir/docker-compose.yml" && ! -L "$dir/docker-compose.yml" ]]; then
                APP_PAPERCLIP_INDEXERS="${APP_PAPERCLIP_INDEXERS:+$APP_PAPERCLIP_INDEXERS,}$id"
            fi
        done
    }
    paperclip_export_indexers
    unset -f paperclip_export_indexers

    paperclip_export_pairing_https() {
        export APP_PAPERCLIP_JARS_PAIRING_HTTPS_ORIGINS='[]'
        export APP_PAPERCLIP_JARS_PAIRING_CA_PEM=''
        [[ "${UMBREL_ROOT:-}" == /* && "${EXPORTS_APP_DIR:-}" == /* ]] || return 0
        local ingress="${UMBREL_ROOT}/lan-ingress"
        local ca origins port file
        [[ ! -L "$ingress" ]] || return 0
        for file in "$ingress/ca.pem" "$ingress/server-sans.json"; do
            [[ -f "$file" && ! -L "$file" && $(wc -c < "$file") -le 32768 ]] || return 0
        done
        # Paperclip generates a JSON (YAML-compatible) manifest. Use the actual
        # published port, independently of the container's internal port.
        port=$(jq -er '.port | select(type == "number" and floor == . and . >= 1 and . <= 65535)' \
            "$EXPORTS_APP_DIR/umbrel-app.yml" 2>/dev/null) || return 0
        # Extract only one public certificate, never a key or unrelated PEM data.
        ca=$(openssl x509 -in "$ingress/ca.pem" -outform PEM 2>/dev/null) || return 0
        origins=$(jq -cer --arg port "$port" '
            def lan_name: type == "string" and length <= 253 and endswith(".local")
                and (split(".") | all(.[]; test("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$")));
            def lan_ip: type == "string" and test("^([0-9]{1,3}\\.){3}[0-9]{1,3}$")
                and (split(".") | all(.[]; tostring == (tonumber | tostring) and tonumber <= 255)
                    and (.[0] | tonumber | . > 0 and . != 127 and . < 224));
            ([.dns[] | select(lan_name)] | unique | .[:16]) +
            ([.ips[] | select(lan_ip)] | unique | .[:16])
            | select(length > 0) | map("https://\(.)" + ":" + $port + "/")
        ' "$ingress/server-sans.json" 2>/dev/null) || return 0
        export APP_PAPERCLIP_JARS_PAIRING_HTTPS_ORIGINS="$origins"
        export APP_PAPERCLIP_JARS_PAIRING_CA_PEM="$ca"
    }
    paperclip_export_pairing_https
    unset -f paperclip_export_pairing_https
fi
