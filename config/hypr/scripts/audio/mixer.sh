#!/usr/bin/env bash
# mixer.sh: what the mixer card (quickshell/mixer/) needs beyond Quickshell's PipeWire API: card profiles, ports, moving an app's sound to another device.
# Uses pactl; its ids differ from PipeWire's, so objects are matched by object.id.
#
#   mixer.sh info                              one JSON line: cards, outputs, inputs
#   mixer.sh profile CARD PROFILE              e.g. a Bluetooth headset's mic mode
#   mixer.sh port sink|source DEVICE PORT
#   mixer.sh move playback|recording ID DEVICE ID: the app stream's PipeWire id;
#                                              DEVICE: the output/input's name
# A moved app stays there (WirePlumber remembers it per app).

# -u and pipefail, but NOT -e: bound to clicks; see menu-shim.sh.
set -uo pipefail

pa() { pactl -f json list "$1" 2>/dev/null || echo '[]'; }

case ${1:-} in
    info)
        jq -cn --argjson cards "$(pa cards)" --argjson sinks "$(pa sinks)" --argjson sources "$(pa sources)" '
            def devices: [.[]
                | select((.name | endswith(".monitor")) | not)
                | { id: (.properties["object.id"] // "" | tostring), name,
                    card: (.properties["device.id"] // "" | tostring),
                    activePort: (.active_port // ""),
                    ports: [(.ports // [])[] | { name, description,
                             available: (.availability != "not available") }] }];
            { cards: [$cards[] | { name, id: (.properties["object.id"] // "" | tostring),
                                   active: .active_profile,
                                   profiles: [.profiles | to_entries[] | { name: .key,
                                       description: .value.description,
                                       available: .value.available }] }],
              outputs: ($sinks | devices),
              inputs: ($sources | devices) }' ;;
    profile)
        pactl set-card-profile "${2:?card}" "${3:?profile}" ;;
    port)
        case ${2:-} in
            sink)   pactl set-sink-port "${3:?device}" "${4:?port}" ;;
            source) pactl set-source-port "${3:?device}" "${4:?port}" ;;
            *)      echo "mixer.sh port sink|source DEVICE PORT" >&2; exit 2 ;;
        esac ;;
    move)
        case ${2:-} in
            playback)  kind=sink-inputs   cmd=move-sink-input ;;
            recording) kind=source-outputs cmd=move-source-output ;;
            *)         echo "mixer.sh move playback|recording ID DEVICE" >&2; exit 2 ;;
        esac
        idx=$(pa "$kind" | jq -r --arg id "${3:?id}" 'first(.[] | select((.properties["object.id"] // "" | tostring) == $id) | .index) // empty')
        [[ -n $idx ]] || { echo "mixer.sh: no stream with PipeWire id $3" >&2; exit 1; }
        pactl "$cmd" "$idx" "${4:?device}" ;;
    *)
        echo "usage: mixer.sh info | profile CARD PROFILE | port sink|source DEVICE PORT | move playback|recording ID DEVICE" >&2
        exit 2 ;;
esac
