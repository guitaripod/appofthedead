#!/bin/bash
# Captures the raw simulator screens that compose_store_shots.py and compose_creative.py frame and caption.
#
# Usage: capture_raws.sh RAW_DIR APP_PATH DEVICE UDID LOCALE [LOCALE ...]
#
# DEVICE is iphone (an iPhone 17 Pro Max simulator, 1320x2868) or ipad (an iPad Pro 13-inch, 2064x2752). APP_PATH is a
# Debug build of the aotd scheme for the simulator, whose DemoWorld rig (AOTD_DEMO) seeds a learner and opens each
# screen. Every locale gets the screens the app shows in its language: English gets all nine, the other languages
# the Judgment, the Soul Card, the weighing and the Oracle (lessons and quizzes are English everywhere). The verdict
# is taken as an owner (AOTD_DEMO_PREMIUM) so it carries no dated Premium Week banner. ORACLE_ASK=1 also asks
# the real on-device model for the Oracle screen (Apple Intelligence on the host Mac), in the locale's language;
# its answers vary, so read every Oracle capture and retake a refusal with SCREENS=05-oracle.
# Output: RAW_DIR/<device>/<locale>/NN-name.png.

set -euo pipefail

RAW_DIR=$1
APP_PATH=$2
DEVICE=$3
UDID=$4
shift 4
BUNDLE=com.marcusziade.aotd

language_for() {
    case $1 in
        en-*) echo en ;;
        de-DE) echo de ;;
        es-ES | es-MX) echo es ;;
        fr-FR) echo fr ;;
        no) echo nb ;;
        *) echo "$1" ;;
    esac
}

region_for() {
    case $1 in
        en-US) echo en_US ;;
        de-DE) echo de_DE ;;
        es-ES) echo es_ES ;;
        fr-FR) echo fr_FR ;;
        it) echo it_IT ;;
        ja) echo ja_JP ;;
        ko) echo ko_KR ;;
        pt-BR) echo pt_BR ;;
        zh-Hans) echo zh_CN ;;
        zh-Hant) echo zh_TW ;;
        da) echo da_DK ;;
        fi) echo fi_FI ;;
        no) echo nb_NO ;;
        pl) echo pl_PL ;;
        sv) echo sv_SE ;;
        *) echo en_US ;;
    esac
}

oracle_question_for() {
    case $1 in
        en-*) echo "How do I earn a place in Valhalla?|And everyone else?" ;;
        de-DE) echo "Wie verdiene ich mir einen Platz in Walhall?|Und alle anderen?" ;;
        es-ES) echo "¿Cómo me gano un lugar en el Valhalla?|¿Y todos los demás?" ;;
        fr-FR) echo "Comment gagner une place au Valhalla ?|Et tous les autres ?" ;;
        it) echo "Come mi guadagno un posto nel Valhalla?|E tutti gli altri?" ;;
        ja) echo "ヴァルハラに迎えられるにはどうすればいい？|それ以外の人はどうなるの？" ;;
        ko) echo "발할라에 들어가려면 어떻게 해야 하나요?|다른 사람들은요?" ;;
        pt-BR) echo "Como conquisto um lugar em Valhala?|E todos os outros?" ;;
        zh-Hans) echo "我怎样才能在瓦尔哈拉赢得一席之地？|那其他人呢？" ;;
        zh-Hant) echo "我要怎樣才能在英靈殿贏得一席之地？|那其他人呢？" ;;
        da) echo "Hvordan fortjener jeg en plads i Valhal?|Og alle andre?" ;;
        no) echo "Hvordan fortjener jeg en plass i Valhall?|Og alle andre?" ;;
        sv) echo "Hur förtjänar jag en plats i Valhall?|Och alla andra?" ;;
        *) echo "" ;;
    esac
}

screens_for() {
    if [ -n "${SCREENS:-}" ]; then
        echo "$SCREENS"
        return
    fi
    case $1 in
        en-*) echo "01-verdict 02-charon 03-quiz 04-pathmap 05-oracle 06-soulcard 07-lesson 08-home 09-weighing" ;;
        *) echo "01-verdict 02-charon 05-oracle 06-soulcard 09-weighing" ;;
    esac
}

capture() {
    local locale=$1 name=$2 wait=$3
    shift 3
    local language region
    language=$(language_for "$locale")
    region=$(region_for "$locale")
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    env "$@" xcrun simctl launch "$UDID" "$BUNDLE" -AppleLanguages "($language)" -AppleLocale "$region" >/dev/null
    sleep "$wait"
    xcrun simctl io "$UDID" screenshot --type=png "$RAW_DIR/$DEVICE/$locale/$name.png" >/dev/null 2>&1
    echo "$DEVICE $locale $name"
}

xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$UDID" >/dev/null
xcrun simctl ui "$UDID" appearance dark
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName "" --batteryState charged --batteryLevel 100
xcrun simctl install "$UDID" "$APP_PATH"

for locale in "$@"; do
    mkdir -p "$RAW_DIR/$DEVICE/$locale"
    for screen in $(screens_for "$locale"); do
        case $screen in
            01-verdict) capture "$locale" "$screen" 5 SIMCTL_CHILD_AOTD_DEMO=judgment-verdict SIMCTL_CHILD_AOTD_DEMO_PREMIUM=1 ;;
            02-charon) capture "$locale" "$screen" 4 SIMCTL_CHILD_AOTD_DEMO=judgment-scene SIMCTL_CHILD_AOTD_DEMO_SCENE=1 ;;
            03-quiz) capture "$locale" "$screen" 6 SIMCTL_CHILD_AOTD_DEMO=quiz-mc SIMCTL_CHILD_AOTD_DEMO_QUESTION=norse-q6-4 SIMCTL_CHILD_AOTD_DEMO_ANSWER=right ;;
            04-pathmap) capture "$locale" "$screen" 5 SIMCTL_CHILD_AOTD_DEMO=path-map SIMCTL_CHILD_AOTD_DEMO_PATH=hinduism ;;
            05-oracle)
                question=$(oracle_question_for "$locale")
                if [ "${ORACLE_ASK:-0}" = 1 ] && [ -n "$question" ]; then
                    capture "$locale" "$screen" "${ORACLE_WAIT:-45}" SIMCTL_CHILD_AOTD_DEMO=oracle SIMCTL_CHILD_AOTD_DEMO_DEITY=odin "SIMCTL_CHILD_AOTD_ORACLE_ASK=$question"
                elif [ "${locale%%-*}" = en ]; then
                    capture "$locale" "$screen" 5 SIMCTL_CHILD_AOTD_DEMO=oracle SIMCTL_CHILD_AOTD_DEMO_DEITY=odin
                fi
                ;;
            06-soulcard) capture "$locale" "$screen" 5 SIMCTL_CHILD_AOTD_DEMO=soul-card ;;
            07-lesson) capture "$locale" "$screen" 5 SIMCTL_CHILD_AOTD_DEMO=lesson SIMCTL_CHILD_AOTD_DEMO_PATH=egyptian-afterlife SIMCTL_CHILD_AOTD_DEMO_LESSON=2 ;;
            08-home) capture "$locale" "$screen" 5 SIMCTL_CHILD_AOTD_DEMO=home ;;
            09-weighing) capture "$locale" "$screen" 6 SIMCTL_CHILD_AOTD_DEMO=judgment-weighing ;;
        esac
    done
done

xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
