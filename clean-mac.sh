#!/bin/bash

# Function to update the status of tasks dynamically
update_status() {
    tput cuu1 # Move cursor up one line
    tput el   # Clear the line
    echo "$1"
}

# ---------------------------------------------------------------------------
# Cleaning tasks
# ---------------------------------------------------------------------------

clear_system_cache() {
    echo "⏳ Clearing system cache..."
    CACHES=(
        "$HOME/Library/Caches"
        "/Library/Caches"
    )

    for CACHE_DIR in "${CACHES[@]}"
    do
        if [ -d "$CACHE_DIR" ]; then
            update_status "✅ Clearing cache in: $CACHE_DIR"
            find "$CACHE_DIR" -mindepth 1 ! -name "CloudKit" -exec sudo rm -rf {} + 2>/dev/null || \
            update_status "⚠️ Some items could not be deleted in: $CACHE_DIR"
        else
            update_status "❌ Cache directory not found: $CACHE_DIR"
        fi
    done
}

clear_quicklook_cache() {
    echo "⏳ Clearing Quick Look cache..."
    sudo qlmanage -r cache
    update_status "✅ Quick Look cache cleared"
}

remove_temp_files() {
    echo "⏳ Removing temporary files..."
    sudo rm -rf /private/tmp/* 2>/dev/null || \
    update_status "⚠️ Some items in /private/tmp could not be removed"
    update_status "✅ Temporary files removed"
}

clear_dns_cache() {
    echo "⏳ Clearing DNS cache..."
    sudo dscacheutil -flushcache
    sudo killall -HUP mDNSResponder
    update_status "✅ DNS cache cleared"
}

clear_system_logs() {
    echo "⏳ Clearing system logs..."
    sudo rm -rf /private/var/log/* 2>/dev/null || \
    update_status "⚠️ Some system logs could not be cleared"
    update_status "✅ System logs cleared"
}

clean_homebrew_cache() {
    echo "⏳ Cleaning Homebrew cache..."
    brew cleanup
    if [ $? -eq 0 ]; then
        update_status "✅ Homebrew cache cleaned"
    else
        update_status "❌ Homebrew cleanup failed"
    fi
}

remove_tm_snapshots() {
    echo "⏳ Removing old Time Machine snapshots..."
    sudo tmutil deletelocalsnapshots /
    update_status "✅ Old Time Machine snapshots removed"
}

clean_node_modules() {
    echo "⏳ Cleaning node_modules older than 120 days..."
    sudo find . -name "node_modules" -type d -mtime +120 | xargs sudo rm -rf
    update_status "✅ Old node_modules cleaned"
}

clean_cocoapods_cache() {
    echo "⏳ Cleaning CocoaPods cache..."
    sudo rm -rf "${HOME}/Library/Caches/CocoaPods"
    update_status "✅ CocoaPods cache cleaned"
}

delete_old_simulators() {
    echo "⏳ Deleting old simulators..."
    sudo xcrun simctl delete unavailable
    update_status "✅ Old simulators deleted"
}

clean_xcode_data() {
    echo "⏳ Cleaning Xcode derived data and logs..."
    sudo rm -rf ~/Library/Developer/Xcode/Archives
    sudo rm -rf ~/Library/Developer/Xcode/DerivedData
    sudo rm -rf ~/Library/Developer/Xcode/iOS\ Device\ Logs/
    update_status "✅ Xcode data and logs cleaned"
}

clean_docker_volumes() {
    echo "⏳ Cleaning up Docker volumes..."
    if docker info >/dev/null 2>&1; then
        sudo docker volume prune -f
        update_status "✅ Docker volumes cleaned"
    else
        update_status "❌ Docker daemon is not running or not accessible"
    fi
}

empty_trash() {
    echo "⏳ Emptying Trash..."
    # ~/.Trash is protected by macOS privacy controls (TCC): without Full Disk
    # Access for the terminal, even sudo gets "Operation not permitted".
    # Asking Finder to empty the Trash avoids that (it also empties the
    # Trash on external volumes). The first run may ask to allow your
    # terminal to control Finder.
    if osascript -e 'tell application "Finder" to empty trash' >/dev/null 2>&1; then
        update_status "✅ Trash emptied"
        return
    fi

    # Fallback: delete directly (requires Full Disk Access for the terminal)
    TRASH_DIR="$HOME/.Trash"
    if [ ! -d "$TRASH_DIR" ]; then
        update_status "❌ Trash directory not found"
    elif sudo find "$TRASH_DIR" -mindepth 1 -delete 2>/dev/null; then
        update_status "✅ Trash emptied"
    else
        update_status "⚠️ Could not empty Trash. Allow your terminal to control Finder (System Settings → Privacy & Security → Automation) or grant it Full Disk Access"
    fi
}

# ---------------------------------------------------------------------------
# Task registry (labels and functions must stay in the same order)
# ---------------------------------------------------------------------------

LABELS=(
    "Clear system cache"
    "Clear Quick Look cache"
    "Remove temporary files"
    "Clear DNS cache"
    "Clear system logs"
    "Clean Homebrew cache"
    "Remove old Time Machine snapshots"
    "Clean node_modules older than 120 days (current dir)"
    "Clean CocoaPods cache"
    "Delete old simulators"
    "Clean Xcode derived data and logs"
    "Clean Docker volumes"
    "Empty Trash"
)

TASKS=(
    clear_system_cache
    clear_quicklook_cache
    remove_temp_files
    clear_dns_cache
    clear_system_logs
    clean_homebrew_cache
    remove_tm_snapshots
    clean_node_modules
    clean_cocoapods_cache
    delete_old_simulators
    clean_xcode_data
    clean_docker_volumes
    empty_trash
)

# Every item is selected by default
SELECTED=()
for i in "${!LABELS[@]}"; do
    SELECTED[$i]=1
done

# ---------------------------------------------------------------------------
# Interactive selection menu
# ---------------------------------------------------------------------------

restore_cursor() {
    tput cnorm 2>/dev/null
}

draw_menu() {
    local cursor=$1
    local i mark prefix
    for i in "${!LABELS[@]}"; do
        if [ "${SELECTED[$i]}" -eq 1 ]; then mark="x"; else mark=" "; fi
        if [ "$i" -eq "$cursor" ]; then prefix="❯"; else prefix=" "; fi
        tput el
        if [ "$i" -eq "$cursor" ]; then
            printf "%s \033[1m[%s] %s\033[0m\n" "$prefix" "$mark" "${LABELS[$i]}"
        else
            printf "%s [%s] %s\n" "$prefix" "$mark" "${LABELS[$i]}"
        fi
    done
}

select_tasks() {
    local cursor=0
    local count=${#LABELS[@]}
    local key rest i all

    echo "🧹 Select the cleaning tasks to run:"
    echo "   ↑/↓ or k/j: move · space: toggle · a: toggle all · enter: run · q: quit"
    echo

    tput civis 2>/dev/null
    trap 'restore_cursor; echo; exit 130' INT TERM

    draw_menu "$cursor"

    while true; do
        IFS= read -rsn1 key
        case "$key" in
            $'\x1b')
                IFS= read -rsn2 rest
                case "$rest" in
                    "[A") cursor=$(( (cursor - 1 + count) % count )) ;;
                    "[B") cursor=$(( (cursor + 1) % count )) ;;
                esac
                ;;
            k) cursor=$(( (cursor - 1 + count) % count )) ;;
            j) cursor=$(( (cursor + 1) % count )) ;;
            " ") SELECTED[$cursor]=$(( 1 - SELECTED[$cursor] )) ;;
            a|A)
                all=1
                for i in "${!SELECTED[@]}"; do
                    [ "${SELECTED[$i]}" -eq 0 ] && all=0
                done
                for i in "${!SELECTED[@]}"; do
                    SELECTED[$i]=$(( 1 - all ))
                done
                ;;
            q|Q)
                restore_cursor
                echo "👋 Aborted. Nothing was cleaned."
                exit 0
                ;;
            "") break ;; # Enter
        esac
        tput cuu "$count"
        draw_menu "$cursor"
    done

    restore_cursor
    trap - INT TERM
    echo
}

# Show the menu only when running in an interactive terminal;
# otherwise run every task (default selection).
if [ -t 0 ] && [ -t 1 ]; then
    select_tasks
fi

# ---------------------------------------------------------------------------
# Run selected tasks
# ---------------------------------------------------------------------------

RAN=0
for i in "${!TASKS[@]}"; do
    if [ "${SELECTED[$i]}" -eq 1 ]; then
        "${TASKS[$i]}"
        RAN=$((RAN + 1))
    fi
done

# Final message
if [ "$RAN" -eq 0 ]; then
    echo "ℹ️ No tasks selected. Nothing to do."
else
    echo "🎉 All selected cleaning tasks completed successfully!"
fi
