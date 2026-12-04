#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SKILLS_SRC="${SCRIPT_DIR}/skills"

MODE="symlink"
ACTION="install"
FORCE=0
DRY_RUN=0
TARGETS=()
CUSTOM_DIRS=()

usage() {
  cat <<'EOF'
Usage: ./install.sh [options] <target...>

Install or uninstall dootask-skills into one or more Agent skills directories.
Each skill under skills/<name>/ is linked (default) or copied directly into
<target-skills-dir>/<name> so directory-based agents discover them cleanly.

Targets:
  deepseek, dsh     ${DSH_HOME:-~/.dsh}/skills
  agents            ${DSH_AGENTS_HOME:-~/.agents}/skills  (shared standard dir)
  antigravity, agy  ~/.gemini/config/skills
  gemini            ~/.gemini/skills
  qoder             ${QODER_CONFIG_DIR:-~/.qoder}/skills
  qodercn           ${QODERCN_CONFIG_DIR:-~/.qoder-cn}/skills
  claude            ${CLAUDE_CONFIG_DIR:-~/.claude}/skills
  codex             ${CODEX_HOME:-~/.codex}/skills

Options:
  --dir <path>      Install into a custom skills directory (repeatable)
  --copy            Copy skill directories instead of symlinking
  --uninstall       Remove installed skills from the specified target(s)
  --force           Overwrite existing conflicting paths (or remove copies on uninstall)
  --dry-run         Show what would be done without modifying files
  -h, --help        Show this help message

Examples:
  ./install.sh deepseek
  ./install.sh deepseek antigravity
  ./install.sh --dir ./.agents/skills
  ./install.sh --uninstall deepseek

Note:
  For Claude Code, Codex, Qoder/Qoder CN, Antigravity, and Gemini CLI, prefer
  their native plugin/extension commands (see README.md) to avoid duplicates.
EOF
}

resolve_target_dir() {
  local target="$1"
  case "${target}" in
    deepseek|dsh)
      printf '%s/skills\n' "${DSH_HOME:-${HOME}/.dsh}"
      ;;
    agents)
      printf '%s/skills\n' "${DSH_AGENTS_HOME:-${HOME}/.agents}"
      ;;
    antigravity|agy)
      printf '%s/.gemini/config/skills\n' "${HOME}"
      ;;
    gemini)
      printf '%s/.gemini/skills\n' "${HOME}"
      ;;
    qoder)
      printf '%s/skills\n' "${QODER_CONFIG_DIR:-${HOME}/.qoder}"
      ;;
    qodercn)
      printf '%s/skills\n' "${QODERCN_CONFIG_DIR:-${HOME}/.qoder-cn}"
      ;;
    claude)
      printf '%s/skills\n' "${CLAUDE_CONFIG_DIR:-${HOME}/.claude}"
      ;;
    codex)
      printf '%s/skills\n' "${CODEX_HOME:-${HOME}/.codex}"
      ;;
    *)
      printf 'Error: unknown target "%s"\n' "${target}" >&2
      return 1
      ;;
  esac
}

run_cmd() {
  if [ "${DRY_RUN}" -eq 1 ]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir)
      if [ $# -lt 2 ]; then
        printf 'Error: --dir requires a path argument\n' >&2
        exit 1
      fi
      CUSTOM_DIRS+=("$2")
      shift 2
      ;;
    --copy)
      MODE="copy"
      shift
      ;;
    --uninstall)
      ACTION="uninstall"
      shift
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      printf 'Error: unknown option "%s"\n' "$1" >&2
      usage >&2
      exit 1
      ;;
    *)
      TARGETS+=("$1")
      shift
      ;;
  esac
done

if [ ${#TARGETS[@]} -eq 0 ] && [ ${#CUSTOM_DIRS[@]} -eq 0 ]; then
  usage
  exit 1
fi

if [ ! -d "${SKILLS_SRC}" ]; then
  printf 'Error: skills directory not found: %s\n' "${SKILLS_SRC}" >&2
  exit 1
fi

DEST_DIRS=()
if [ ${#TARGETS[@]} -gt 0 ]; then
  for target in "${TARGETS[@]}"; do
    dir="$(resolve_target_dir "${target}")"
    DEST_DIRS+=("${dir}")
  done
fi
if [ ${#CUSTOM_DIRS[@]} -gt 0 ]; then
  for dir in "${CUSTOM_DIRS[@]}"; do
    DEST_DIRS+=("${dir}")
  done
fi

SKILLS=()
for entry in "${SKILLS_SRC}"/*; do
  if [ -d "${entry}" ] && [ -f "${entry}/SKILL.md" ]; then
    SKILLS+=("$(basename "${entry}")")
  fi
done

if [ ${#SKILLS[@]} -eq 0 ]; then
  printf 'Error: no skills found under %s\n' "${SKILLS_SRC}" >&2
  exit 1
fi

CONFLICTS=0

install_skill() {
  local src="$1"
  local dest="$2"

  if [ "${MODE}" = "symlink" ]; then
    if [ -L "${dest}" ]; then
      local current
      current="$(readlink "${dest}")"
      if [ "${current}" = "${src}" ]; then
        printf '[ok] already linked: %s -> %s\n' "${dest}" "${src}"
        return 0
      fi
    fi

    if [ -e "${dest}" ] || [ -L "${dest}" ]; then
      if [ "${FORCE}" -eq 1 ]; then
        run_cmd rm -rf "${dest}"
      else
        printf '[skip] exists (use --force to replace): %s\n' "${dest}" >&2
        CONFLICTS=$((CONFLICTS + 1))
        return 0
      fi
    fi

    run_cmd ln -s "${src}" "${dest}"
    if [ "${DRY_RUN}" -eq 0 ]; then
      printf '[link] %s -> %s\n' "${dest}" "${src}"
    fi
  else
    if [ -e "${dest}" ] || [ -L "${dest}" ]; then
      if [ "${FORCE}" -eq 1 ]; then
        run_cmd rm -rf "${dest}"
      else
        printf '[skip] exists (use --force to overwrite): %s\n' "${dest}" >&2
        CONFLICTS=$((CONFLICTS + 1))
        return 0
      fi
    fi

    run_cmd cp -R "${src}" "${dest}"
    if [ "${DRY_RUN}" -eq 0 ]; then
      printf '[copy] %s -> %s\n' "${src}" "${dest}"
    fi
  fi
}

uninstall_skill() {
  local src="$1"
  local dest="$2"

  if [ ! -e "${dest}" ] && [ ! -L "${dest}" ]; then
    printf '[skip] not installed: %s\n' "${dest}"
    return 0
  fi

  if [ -L "${dest}" ]; then
    local current
    current="$(readlink "${dest}")"
    if [ "${current}" = "${src}" ] || [ "${FORCE}" -eq 1 ]; then
      run_cmd rm -f "${dest}"
      if [ "${DRY_RUN}" -eq 0 ]; then
        printf '[remove] %s\n' "${dest}"
      fi
    else
      printf '[skip] symlink points elsewhere (use --force to remove): %s -> %s\n' "${dest}" "${current}" >&2
      CONFLICTS=$((CONFLICTS + 1))
    fi
  else
    if [ "${FORCE}" -eq 1 ]; then
      run_cmd rm -rf "${dest}"
      if [ "${DRY_RUN}" -eq 0 ]; then
        printf '[remove] %s\n' "${dest}"
      fi
    else
      printf '[skip] non-symlink exists (use --force to remove): %s\n' "${dest}" >&2
      CONFLICTS=$((CONFLICTS + 1))
    fi
  fi
}

for dest_dir in "${DEST_DIRS[@]}"; do
  printf '==> %s (%s)\n' "${dest_dir}" "${ACTION}"
  if [ "${ACTION}" = "install" ]; then
    run_cmd mkdir -p "${dest_dir}"
  fi
  for skill in "${SKILLS[@]}"; do
    src="${SKILLS_SRC}/${skill}"
    dest="${dest_dir}/${skill}"
    if [ "${ACTION}" = "install" ]; then
      install_skill "${src}" "${dest}"
    else
      uninstall_skill "${src}" "${dest}"
    fi
  done
done

if [ "${CONFLICTS}" -gt 0 ]; then
  printf 'Completed with %d skipped conflict(s).\n' "${CONFLICTS}" >&2
  exit 1
fi
