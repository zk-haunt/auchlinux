#!/usr/bin/env bash
# phone-apps.sh [FOLDER]: the apps on the phone (adb), by the names you see on
# it, one per line, into two files in FOLDER (the one you're in, by default):
#
#   installedapps.txt   the apps you installed
#   system.txt          the ones that came with the phone
#
# Android gives adb only package names (com.google.android.gms); the names
# ("Google Play services") come from each app's own files. So a tiny helper
# (the Java in build_helper, built once with the Android SDK's javac,
# d8 and android.jar into ~/.cache/auch/phone-apps) is sent to the phone, run
# there as the shell user with app_process to ask Android for every app's
# name, and deleted. Without the SDK the files get the package names instead.
#
# Not over the unencrypted Wi-Fi link (port 5555), as the phone page's lists
# aren't: a cable, or wireless debugging (Android 11+, encrypted).
set -uo pipefail

dir=${1:-.}
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/auch/phone-apps"
REMOTE=/data/local/tmp/auch-app-names.dex

die() { printf 'phone-apps: %s\n' "$*" >&2; exit 1; }

command -v adb >/dev/null || die "adb isn't installed (sudo pacman -S android-tools)"
[[ -d $dir && -w $dir ]] || die "can't write in $dir"

# the phone: ANDROID_SERIAL if set, else the one attached
if [[ -z ${ANDROID_SERIAL:-} ]]; then
    mapfile -t devs < <(adb devices 2>/dev/null | awk 'NR > 1 && NF >= 2 { print $1 "\t" $2 }')
    (( ${#devs[@]} )) || die "no phone: plug it in with USB debugging on (or pair wireless debugging)"
    (( ${#devs[@]} == 1 )) || die "more than one phone; pick one: ANDROID_SERIAL=<serial> ${0##*/} ($(printf '%s ' "${devs[@]%%$'\t'*}"))"
    state=${devs[0]#*$'\t'}
    [[ $state == device ]] || die "the phone says '$state': unlock it and allow USB debugging for this computer"
    export ANDROID_SERIAL=${devs[0]%%$'\t'*}
fi
[[ $ANDROID_SERIAL == *:5555 ]] && die "not over the unencrypted Wi-Fi link (port 5555): use the cable or wireless debugging"

# The helper, built once (again if this file changes): the Java here,
# compiled against the SDK's newest android.jar, turned into a dex.
build_helper() {
    local jar d8 javac src sum
    jar=$(ls -d "$SDK"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -n1)
    d8=$(ls -d "$SDK"/build-tools/*/d8 2>/dev/null | sort -V | tail -n1)
    javac=$(command -v javac || ls -d "$HOME"/.jdks/*/bin/javac 2>/dev/null | tail -n1)
    [[ -n $jar && -n $d8 && -n $javac ]] || return 1
    sum=$(sha256sum "${BASH_SOURCE[0]}" | cut -c1-16)
    [[ -s $CACHE/$sum/classes.dex ]] && { echo "$CACHE/$sum/classes.dex"; return 0; }
    mkdir -p "$CACHE/$sum/src" "$CACHE/$sum/out" || return 1
    src="$CACHE/$sum/src/AuchAppNames.java"
    cat > "$src" <<'JAVA'
import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.os.Looper;

// Run on the phone by phone-apps.sh (app_process, as adb's shell user): every
// app installed for the user, "s" (system) or "u" (yours), its package and the
// name it shows, a tab between each.
public class AuchAppNames {
    public static void main(String[] args) throws Exception {
        Looper.prepareMainLooper();
        Class<?> at = Class.forName("android.app.ActivityThread");
        Object thread = at.getMethod("systemMain").invoke(null);
        Context context = (Context) at.getMethod("getSystemContext").invoke(thread);
        PackageManager pm = context.getPackageManager();
        for (ApplicationInfo ai : pm.getInstalledApplications(0)) {
            String name;
            try {
                name = String.valueOf(pm.getApplicationLabel(ai));
            } catch (Exception e) {
                name = "";
            }
            boolean system = (ai.flags & ApplicationInfo.FLAG_SYSTEM) != 0;
            System.out.println((system ? "s" : "u") + "\t" + ai.packageName + "\t" + name.replace('\t', ' ').replace('\n', ' ').trim());
        }
    }
}
JAVA
    "$javac" --release 11 -cp "$jar" -d "$CACHE/$sum/out" "$src" >/dev/null 2>&1 || return 1
    JAVA_HOME=${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$javac")")")} \
        "$d8" --min-api 26 --lib "$jar" --output "$CACHE/$sum" "$CACHE/$sum"/out/*.class >/dev/null 2>&1 || return 1
    [[ -s $CACHE/$sum/classes.dex ]] && echo "$CACHE/$sum/classes.dex"
}

# "s<TAB>package<TAB>name" or "u<TAB>package<TAB>name", one app a line
lines=""
if dex=$(build_helper) && adb push "$dex" "$REMOTE" >/dev/null 2>&1; then
    lines=$(adb shell "CLASSPATH=$REMOTE app_process /system/bin AuchAppNames; rm -f $REMOTE" 2>/dev/null | tr -d '\r' | grep -P '^[su]\t')
fi
if [[ -z $lines ]]; then
    printf 'phone-apps: names unavailable (no Android SDK, or the phone refused the helper): package names instead\n' >&2
    lines=$(adb shell 'pm list packages -s | sed "s/^package:/s\t/; s/$/\t/"; pm list packages -3 | sed "s/^package:/u\t/; s/$/\t/"' 2>/dev/null \
        | tr -d '\r' | awk -F '\t' 'NF >= 2 { print $1 "\t" $2 "\t" $2 }')
fi
[[ -n $lines ]] || die "the phone didn't answer"

# a name, else its package name; sorted the way people read
names() { awk -F '\t' -v k="$1" '$1 == k { print ($3 != "" ? $3 : $2) }' <<<"$lines" | sort -f; }
names u > "$dir/installedapps.txt" || die "couldn't write $dir/installedapps.txt"
names s > "$dir/system.txt" || die "couldn't write $dir/system.txt"
printf 'phone-apps: %s (%d apps you installed), %s (%d system apps)\n' \
    "$dir/installedapps.txt" "$(grep -c . "$dir/installedapps.txt")" "$dir/system.txt" "$(grep -c . "$dir/system.txt")"
exit 0
