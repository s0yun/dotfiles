
#!/usr/bin/env bash

set -uo pipefail
shopt -s nullglob

# Configuration
HOST=$(hostname)
STACK_DIR="${1:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")}"
START=$SECONDS

# Colours
GREEN='\033[0;32m'
RED='\033[0;31m'
CYAN='\033[0;36m'
YELLOW='\033[0;33m'
NC='\033[0m'

# Tracking
success=()
failed=()
cleanup="SKIPPED"

log() {
    printf "[%s] %b\n" "$(date '+%H:%M:%S')" "$1"
}

# Preflight checks
cd "$STACK_DIR" || exit 1

if ! docker info >/dev/null 2>&1; then
    log "${RED}Cannot connect to Docker daemon${NC}"
    exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
    log "${RED}Docker Compose is unavailable${NC}"
    exit 1
fi

echo
echo "========================================"
echo "       Docker Maintenance Cycle"
echo "========================================"
echo "Host:      $HOST"
echo "Directory: $PWD"
echo "Started:   $(date '+%Y-%m-%d %H:%M:%S')"
echo "========================================"

# Discover and update Compose stacks
for file in *.yml *.yaml; do

    # Ignore example definitions
    case "$file" in
        *example*|*template*) continue ;;
    esac

    echo
    log "${CYAN}Updating ${file%.*}${NC}"
    echo "----------------------------------------"

    log "Pulling images..."

    if ! docker compose -f "$file" pull; then
        failed+=("$file (pull)")
        log "${RED}FAILED: Image pull${NC}"
        continue
    fi

    log "Updating containers..."

    if docker compose -f "$file" up -d; then
        success+=("$file")
        log "${GREEN}SUCCESS: $file${NC}"
    else
        failed+=("$file (deploy)")
        log "${RED}FAILED: Container deployment${NC}"
    fi

done

# Ensure at least one stack was discovered
if (( ${#success[@]} + ${#failed[@]} == 0 )); then
    log "${YELLOW}No Compose definitions found${NC}"
    exit 1
fi

# Clean up unused images
echo
echo "========================================"
log "${CYAN}Docker Image Cleanup${NC}"
echo "========================================"

if (( ${#failed[@]} == 0 )); then
    if docker image prune -af; then
        cleanup="SUCCESS"
        log "${GREEN}Image cleanup complete${NC}"
    else
        cleanup="FAILED"
        log "${RED}Image cleanup failed${NC}"
    fi
else
    log "${YELLOW}Skipping cleanup due to failed updates${NC}"
fi

# Final summary
echo
echo "========================================"
echo "          Maintenance Summary"
echo "========================================"
echo "Host: $HOST"
echo

printf "${GREEN}Successful stacks: %s${NC}\n" "${#success[@]}"
for file in "${success[@]}"; do
    echo "  + $file"
done

echo

printf "${RED}Failed stacks: %s${NC}\n" "${#failed[@]}"
for file in "${failed[@]}"; do
    echo "  - $file"
done

echo
echo "Image cleanup: $cleanup"
echo "Elapsed: $(( (SECONDS-START)/60 ))m $(( (SECONDS-START)%60 ))s"
echo "Finished: $(date '+%Y-%m-%d %H:%M:%S')"
echo "========================================"

# Return meaningful exit status
if (( ${#failed[@]} > 0 )) || [[ "$cleanup" == "FAILED" ]]; then
    exit 1
fi

exit 0
