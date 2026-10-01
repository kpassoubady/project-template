#!/bin/bash
# Build Mermaid diagrams to SVG and/or PNG for course slides
# Usage: ./scripts/build-diagrams.sh [day-folder] [--svg|--png|--both] [-p <path>]
#   day-folder: day1-session1, day2-session2, or all (default: all)
#   -p <path>   Build diagrams found directly under <path> (overrides day-folder)
#   --svg       Generate SVG only (default)
#   --png       Generate PNG only
#   --both      Generate both SVG and PNG

set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SLIDES_DIR="$REPO_ROOT/slides/slides-2-day-am-pm"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_info() {
    echo -e "${BLUE}ℹ${NC} $1"
}

print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

# Function to check if mmdc is installed
check_mmdc() {
    if ! command -v mmdc &> /dev/null; then
        print_error "Mermaid CLI (mmdc) is not installed"
        echo ""
        echo "Install Mermaid CLI:"
        echo "  npm install -g @mermaid-js/mermaid-cli"
        echo ""
        exit 1
    fi
    print_success "Mermaid CLI found: $(mmdc --version | head -1)"
}

# Function to build diagrams found directly in a given directory
build_diagrams_dir() {
    local diagrams_dir=$1
    local format=$2
    local label=$3

    if [ ! -d "$diagrams_dir" ]; then
        print_warning "Diagrams directory not found: $diagrams_dir"
        return 1
    fi

    # Count .mmd files
    local mmd_count=$(find "$diagrams_dir" -name '*.mmd' | wc -l | tr -d ' ')

    if [ "$mmd_count" -eq 0 ]; then
        print_warning "No .mmd files found in $diagrams_dir"
        return 1
    fi

    print_info "Building $mmd_count diagram(s) for $label ($format)..."

    local success_count=0
    local fail_count=0

    # Build each diagram
    for mmd_file in "$diagrams_dir"/*.mmd; do
        local filename=$(basename "$mmd_file" .mmd)
        local outputs=""
        local ok=true

        if [ "$format" = "svg" ] || [ "$format" = "both" ]; then
            local svg_file="$diagrams_dir/$filename.svg"
            if mmdc -i "$mmd_file" -o "$svg_file" -t neutral -b transparent 2>/dev/null; then
                outputs="$filename.svg"
            else
                print_error "  Failed (SVG): $filename.mmd"
                ok=false
            fi
        fi

        if [ "$format" = "png" ] || [ "$format" = "both" ]; then
            local png_file="$diagrams_dir/$filename.png"
            if mmdc -i "$mmd_file" -o "$png_file" -t neutral -b transparent --scale 3 2>/dev/null; then
                [ -n "$outputs" ] && outputs="$outputs + $filename.png" || outputs="$filename.png"
            else
                print_error "  Failed (PNG): $filename.mmd"
                ok=false
            fi
        fi

        if $ok && [ -n "$outputs" ]; then
            print_success "  $filename.mmd → $outputs"
            ((success_count++))
        elif ! $ok; then
            ((fail_count++))
        fi
    done

    echo ""
    if [ $success_count -gt 0 ]; then
        print_success "$label: $success_count diagram(s) built"
    fi
    if [ $fail_count -gt 0 ]; then
        print_warning "$label: $fail_count diagram(s) failed"
    fi

    return 0
}

# Function to build diagrams for a day (slides/slides-2-day-am-pm/<day-folder>/diagrams)
build_day() {
    local day_folder=$1
    local format=$2
    build_diagrams_dir "$SLIDES_DIR/$day_folder/diagrams" "$format" "$day_folder"
}

# Function to show usage
show_usage() {
    echo "Usage: $0 [day-folder] [--svg|--png|--both] [-p <path>]"
    echo ""
    echo "Build Mermaid diagrams to SVG and/or PNG for course slides"
    echo ""
    echo "Arguments:"
    echo "  day-folder    Day folder to build (default: all)"
    echo "                Options: day1-session1, day2-session2, all"
    echo "  -p <path>     Build diagrams found directly under <path>, e.g. a"
    echo "                repo-specific diagrams/ folder outside the standard"
    echo "                slides/slides-2-day-am-pm layout. Overrides day-folder."
    echo "  --svg         Generate SVG only (default)"
    echo "  --png         Generate PNG only"
    echo "  --both        Generate both SVG and PNG"
    echo ""
    echo "Examples:"
    echo "  $0                         # Build all diagrams as SVG"
    echo "  $0 --both                  # Build all diagrams as SVG and PNG"
    echo "  $0 day1-session1           # Build only day1-session1 as SVG"
    echo "  $0 day1-session1 --png     # Build only day1-session1 as PNG"
    echo "  $0 day2-session2 --both    # Build day2-session2 as SVG and PNG"
    echo "  $0 -p day1/diagrams --both # Build diagrams under a custom path"
}

# Main script
main() {
    local day="all"
    local format="svg"
    local path=""

    # Parse arguments
    while [ $# -gt 0 ]; do
        case "$1" in
            --svg)  format="svg" ;;
            --png)  format="png" ;;
            --both) format="both" ;;
            -h|--help)
                show_usage
                exit 0
                ;;
            -p)
                path="$2"
                shift
                ;;
            *) day="$1" ;;
        esac
        shift
    done

    echo ""
    print_info "GitHub Copilot Diagrams Build"
    echo ""

    # Check prerequisites
    check_mmdc
    echo ""

    if [ -n "$path" ]; then
        build_diagrams_dir "$path" "$format" "$path"
    else
        # Build diagrams
        case "$day" in
            day1-session1)
                build_day "day1-session1" "$format"
                ;;
            day2-session2)
                build_day "day2-session2" "$format"
                ;;
            all)
                print_info "Building all diagrams..."
                echo ""
                build_day "day1-session1" "$format"
                echo ""
                build_day "day2-session2" "$format"
                ;;
            *)
                print_error "Unknown day folder: $day"
                echo ""
                show_usage
                exit 1
                ;;
        esac
    fi

    echo ""
    print_success "Diagram build complete!"
    echo ""
}

# Run main function
main "$@"
