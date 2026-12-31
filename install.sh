#!/bin/sh
set -eu

dry_run=no
uninstall=no
operation=installation

usage() {
  cat <<'EOF'
Usage: ./install.sh [--dry-run] [--uninstall]

Install the managed dotfiles into $HOME and /etc. Existing paths are moved to
unique backup directories. Paths removed from the dotlists are removed when
they are still symlinks managed by this repository. Use --uninstall to remove
all symlinks recorded by a previous installation. Use --dry-run to preview
changes.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
  --dry-run) dry_run=yes ;;
  --uninstall) uninstall=yes ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    echo "Error: unknown option: $1" >&2
    usage >&2
    exit 2
    ;;
  esac
  shift
done

dotdir=$(CDPATH= cd -P "$(dirname "$0")" && pwd)

installer_uid=$(id -u)
backup_dir=
etc_backup_dir=
state_root=${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles
state_file=$state_root/installed
work_dir=
lock_dir=
pending_state=
committed=no

path_exists() {
  _path_exists_target=${1:?path_exists: missing path}
  [ -e "$_path_exists_target" ] || [ -L "$_path_exists_target" ]
}

run_for_scope() {
  if [ "$1" = etc ] && [ "$installer_uid" -ne 0 ]; then
    shift
    sudo "$@"
    return
  fi

  shift
  "$@"
}

journal() {
  printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >>"$history"
}

undo() {
  case "$1" in
  create)
    if ! path_exists "$3"; then return 0; fi
    [ -L "$3" ] && [ "$(readlink "$3")" = "$4" ] && run_for_scope "$2" rm "$3"
    ;;
  remove)
    if path_exists "$3"; then
      [ -L "$3" ] && [ "$(readlink "$3")" = "$4" ]
    else
      run_for_scope "$2" ln -s "$4" "$3"
    fi
    ;;
  move)
    if run_for_scope "$2" test -e "$4" || run_for_scope "$2" test -L "$4"; then
      ! path_exists "$3" && run_for_scope "$2" mv "$4" "$3"
    else
      path_exists "$3"
    fi
    ;;
  mkdir)
    if run_for_scope "$2" test -d "$3"; then run_for_scope "$2" rmdir "$3"; fi
    ;;
  *) return 1 ;;
  esac
}

rollback() {
  if ! awk '{ lines[NR] = $0 } END { for (i = NR; i > 0; i--) print lines[i] }' \
    "$history" >"$work_dir/reverse"; then
    echo "Error: cannot read rollback history." >&2
    return 1
  fi

  rollback_errors=0
  while IFS='	' read -r action area destination original; do
    if ! undo "$action" "$area" "$destination" "$original"; then
      echo "Error: failed to undo $action for $destination ($original)" >&2
      rollback_errors=$((rollback_errors + 1))
    fi
  done <"$work_dir/reverse"

  if [ "$rollback_errors" -gt 0 ]; then
    echo "Error: $rollback_errors rollback operations failed." >&2
    return 1
  fi
}

cleanup() {
  status=$?
  trap - EXIT HUP INT TERM
  set +e
  if [ "$status" -ne 0 ] && [ "$committed" = no ] && [ -n "$work_dir" ] && [ -s "$work_dir/history" ]; then
    echo "$operation failed; restoring changed paths..." >&2
    if ! rollback; then
      echo "Recovery history retained in $work_dir" >&2
      work_dir=
    fi
  fi
  if [ -n "$pending_state" ]; then
    rm -f "$pending_state" || status=1
  fi

  if [ -n "$work_dir" ]; then
    rm -f "$work_dir"/* && rmdir "$work_dir" || status=1
  fi

  if [ -n "$lock_dir" ]; then
    rmdir "$lock_dir" || status=1
  fi
  exit "$status"
}

trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

load_configuration() {
  if [ ! -f "$dotdir/dotconf.sh" ]; then
    echo "Error: $dotdir/dotconf.sh is missing. Create it before running the installer:" >&2
    echo "cp dotconf.example.sh dotconf.sh" >&2
    exit 1
  fi

  set -a
  . "$dotdir/dotconf.sh"
  set +a
  if [ ! -f "$dotdir/dotscopes.sh" ]; then
    echo "Error: $dotdir/dotscopes.sh is missing." >&2
    exit 1
  fi
  if [ ! -x "$dotdir/dotscopes.sh" ]; then
    echo "Error: dotscopes.sh is not executable: $dotdir/dotscopes.sh" >&2
    exit 1
  fi

  options=$(CDPATH= cd -P "$dotdir" && ./dotscopes.sh) || {
    echo "Error: failed to execute: $dotdir/dotscopes.sh" >&2
    exit 1
  }
  enabled_scopes=
  known_scopes=
  seen_scopes='|'
  while IFS= read -r option || [ -n "$option" ]; do
    case "$option" in
    *=*)
      scope=${option%%=*}
      value=${option#*=}
      ;;
    *)
      echo "Error: invalid dotscopes.sh output: $option" >&2
      exit 1
      ;;
    esac
    case "$scope" in
    '' | *[!a-zA-Z0-9_-]*)
      echo "Error: invalid scope in dotscopes.sh output: $scope" >&2
      exit 1
      ;;
    esac
    case "$value" in
    yes | no) ;;
    *)
      echo "Error: scope $scope in dotscopes.sh output must be yes or no." >&2
      exit 1
      ;;
    esac
    case "$seen_scopes" in
    *"|$scope|"*)
      echo "Error: duplicate scope in dotscopes.sh output: $scope" >&2
      exit 1
      ;;
    esac
    seen_scopes=$seen_scopes$scope'|'
    if [ -n "$known_scopes" ]; then known_scopes=$known_scopes,; fi
    known_scopes=$known_scopes$scope
    if [ "$value" = yes ]; then
      if [ -n "$enabled_scopes" ]; then enabled_scopes=$enabled_scopes,; fi
      enabled_scopes=$enabled_scopes$scope
    fi
  done <<EOF
$options
EOF
}

selected_paths() {
  list=${1:?selected_paths: missing list}
  awk -v enabled_scopes="$enabled_scopes" -v known_scopes="$known_scopes" '
    BEGIN {
      n = split(known_scopes, names, ",")
      for (i = 1; i <= n; i++) known[names[i]] = 1
      n = split(enabled_scopes, names, ",")
      for (i = 1; i <= n; i++) enabled[names[i]] = 1
    }
    /^[[:space:]]*($|#)/ { next }
    NF != 2 {
      printf "Error: invalid dotlist entry on line %d: expected scope and path\n", NR > "/dev/stderr"
      invalid = 1
      next
    }
    $1 in known {
      if ($1 in enabled) print $2
      next
    }
    {
      printf "Error: invalid dotlist scope on line %d: %s\n", NR, $1 > "/dev/stderr"
      invalid = 1
    }
    END { exit invalid }
  ' "$dotdir/$list"
}

managed_paths() {
  _managed_list=${1:?managed_paths: missing list}
  case "$_managed_list" in
  dotlist.home.txt) _managed_root=home ;;
  dotlist.etc.txt) _managed_root=etc ;;
  *)
    echo "Error: unknown dotlist: $_managed_list" >&2
    return 1
    ;;
  esac

  _selected=$(selected_paths "$_managed_list") || return 1
  while IFS= read -r _pattern; do
    [ -n "$_pattern" ] || continue
    case "$_pattern" in
    *'*'*)
      (
        CDPATH= cd -P "$dotdir/$_managed_root" || exit 1
        # Split the dotlist token and expand its glob against the source tree.
        set -- $_pattern
        if [ "$#" -eq 1 ] && [ "$1" = "$_pattern" ] && [ ! -e "$1" ]; then
          echo "Error: dotlist pattern has no matches: $_managed_list: $_pattern" >&2
          exit 1
        fi
        for _match; do
          printf '%s\n' "$_match"
        done
      ) || return 1
      ;;
    *) printf '%s\n' "$_pattern" ;;
    esac
  done <<EOF
$_selected
EOF
}

validate_state() {
  [ -f "$state_file" ] || return 0

  awk -F '	' '
    NF != 3 || ($1 != "home" && $1 != "etc") || $3 !~ /^\// ||
    $2 == "" || $2 ~ /(^|\/)[.][.]?(\/|$)|^\/|\/\/|\/$/ ||
    seen[$1, $2]++ {
      print "Error: invalid state entry on line " NR > "/dev/stderr"
      invalid = 1
    }
    END { exit invalid }
  ' "$state_file"
}

validate_managed_paths() {
  printf '%s\n' "$1" | awk '
    $0 == "" { next }
    /(^|\/)[.][.]?(\/|$)|^\/|\/\/|\/$|\t/ {
      print "Error: invalid managed path: " $0 > "/dev/stderr"
      invalid = 1
      next
    }
    {
      if ($0 in paths) {
        print "Error: duplicate managed path: " $0 > "/dev/stderr"
        invalid = 1
      }
      paths[$0] = 1
    }
    END {
      for (path in paths) {
        parent = path
        while (sub(/\/[^/]+$/, "", parent)) {
          if (parent in paths) {
            print "Error: managed paths must not overlap: " parent " and " path > "/dev/stderr"
            invalid = 1
          }
        }
      }
      exit invalid
    }
  '
}

record_state_path() {
  scope=${1:?record_state_path: missing scope}
  path=${2:?record_state_path: missing path}
  source=${3:?record_state_path: missing source}
  printf '%s\t%s\t%s\n' "$scope" "$path" "$source" >>"$new_state"
}

is_managed_link() {
  [ -L "$1" ] || return 1
  target=$(readlink "$1") || return 1
  case "$target" in
  /*) ;;
  *) target=$(dirname "$1")/$target ;;
  esac

  [ "$target" != "$2" ] || return 0
  target_dir=$(CDPATH= cd -P "$(dirname "$target")" 2>/dev/null && pwd) || return 1
  source_dir=$(CDPATH= cd -P "$(dirname "$2")" && pwd) || return 1
  [ "$target_dir/$(basename "$target")" = "$source_dir/$(basename "$2")" ]
}

resolve_source() {
  source=${1:?resolve_source: missing source}
  resolved_source=$source

  if [ ! -f "$source/dotmeta" ]; then
    return
  fi

  if [ ! -x "$source/dotmeta" ]; then
    echo "Error: dotmeta is not executable: $source/dotmeta" >&2
    return 1
  fi

  selected=$(CDPATH= cd -P "$source" && ./dotmeta) || {
    echo "Error: failed to execute: $source/dotmeta" >&2
    return 1
  }

  newline='
'
  case "$selected" in
  "" | */* | *"	"* | *"$newline"*)
    echo "Error: dotmeta must print one file name: $source/dotmeta" >&2
    return 1
    ;;
  esac

  resolved_source=$source/$selected
  if [ ! -f "$resolved_source" ]; then
    echo "Error: dotmeta selected a missing file: $resolved_source" >&2
    return 1
  fi
}

preflight() {
  load_configuration

  for area in home etc; do
    list=dotlist.$area.txt
    if [ ! -f "$dotdir/$list" ]; then
      echo "Error: dotfile list does not exist: $dotdir/$list" >&2
      exit 1
    fi

    managed_list=$(managed_paths "$list")
    validate_managed_paths "$managed_list"
    record_sources "$area" "$managed_list"
  done
}

record_sources() {
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    source=$dotdir/$1/$path
    if [ ! -e "$source" ]; then
      echo "Error: managed source does not exist: $source" >&2
      exit 1
    fi

    resolve_source "$source"
    record_state_path "$1" "$path" "$resolved_source"
  done <<EOF
$2
EOF
}

build_removals() {
  : >"$stale_list"
  [ -f "$state_file" ] || return 0

  awk -F '\t' '
    FILENAME == ARGV[1] { keep[$1, $2] = 1; next }
    !(($1, $2) in keep)
  ' "$new_state" "$state_file" >"$stale_list"
}

select_area() {
  case "$1" in
  home) base=$HOME; label='~'; current_backup=$backup_dir ;;
  etc) base=/etc; label=/etc; current_backup=$etc_backup_dir ;;
  *) exit 1 ;;
  esac
}

remove_links() {
  while IFS='	' read -r area relative expected; do
    select_area "$area"
    destination=$base/$relative
    if is_managed_link "$destination" "$expected"; then
      if [ "$dry_run" = yes ]; then
        echo "Would remove $label/$relative"
      else
        original=$(readlink "$destination")
        journal remove "$area" "$destination" "$original"
        run_for_scope "$area" rm "$destination"
        echo "Remove $label/$relative"
      fi
    elif [ "$uninstall" = yes ]; then
      echo "Leave $label/$relative (not a symlink to this repository)"
    fi
  done <"$stale_list"
}

save_state() {
  pending_state=$(mktemp "$state_root/.installed.XXXXXX")
  cat "$new_state" >"$pending_state"
  mv "$pending_state" "$state_file"
  committed=yes
}

ensure_parent() {
  if run_for_scope "$area" test -d "$1"; then return 0; fi

  ensure_parent "$(dirname "$1")"
  journal mkdir "$area" "$1" -
  run_for_scope "$area" mkdir "$1"
}

backup_path() {
  if [ -z "$current_backup" ]; then
    backup_root=$base/.dotfiles-backup
    ensure_parent "$backup_root"
    current_backup=$(run_for_scope "$area" mktemp -d "$backup_root/install.XXXXXXXX")
    journal mkdir "$area" "$current_backup" -
    case "$area" in
    home) backup_dir=$current_backup ;;
    etc) etc_backup_dir=$current_backup ;;
    esac
  fi

  backup_target=$current_backup/$relative
  ensure_parent "$(dirname "$backup_target")"
  journal move "$area" "$destination" "$backup_target"
  run_for_scope "$area" mv "$destination" "$backup_target"
  echo "Move $label/$relative to $backup_target"
}

install_files() {
  while IFS='	' read -r area relative expected; do
    select_area "$area"
    destination=$base/$relative
    if is_managed_link "$destination" "$expected"; then continue; fi

    if [ "$dry_run" = yes ]; then
      if path_exists "$destination"; then
        echo "Would move $label/$relative to a new backup directory"
      fi
      echo "Would create $label/$relative"
      continue
    fi

    if path_exists "$destination"; then backup_path; fi
    ensure_parent "$(dirname "$destination")"
    journal create "$area" "$destination" "$expected"
    run_for_scope "$area" ln -s "$expected" "$destination"
    echo "Create $label/$relative"
  done <"$new_state"
}

check_permissions() {
  if [ "$dry_run" = yes ] || [ "$installer_uid" -eq 0 ]; then return 0; fi

  needs_sudo=$(awk -F '	' '$1 == "etc" { print "yes"; exit }' "$new_state" "$stale_list")
  if [ "$needs_sudo" = yes ]; then
    if ! command -v sudo >/dev/null 2>&1; then
      echo "Error: sudo is required to manage files under /etc." >&2
      exit 1
    fi
    sudo -v
  fi
}

finish() {
  if [ -n "$etc_backup_dir" ]; then
    echo "Backups are available in $etc_backup_dir"
  fi

  if [ -n "$backup_dir" ]; then
    echo "Backups are available in $backup_dir"
  fi
}

install() {
  if [ "$uninstall" = yes ]; then
    operation=uninstallation
    if [ ! -f "$state_file" ]; then
      echo "No installed dotfiles state found: $state_file"
      return 0
    fi
    echo "Uninstalling dotfiles..."
  else
    echo "Installing dotfiles..."
    preflight
  fi

  build_removals
  check_permissions
  remove_links
  install_files

  if [ "$dry_run" = yes ]; then
    echo "$operation preview complete."
  elif [ "$uninstall" = yes ]; then
    rm "$state_file"
    committed=yes
    echo "Uninstalled dotfiles successfully."
  else
    save_state
    finish
    echo "Installed dotfiles successfully."
  fi
}

if [ "$dry_run" = no ]; then
  mkdir -p "$state_root"
  if ! mkdir "$state_root/lock"; then
    echo "Error: cannot acquire installer lock: $state_root/lock" >&2
    exit 1
  fi
  lock_dir=$state_root/lock
fi

work_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-install.XXXXXXXX")
history=$work_dir/history
stale_list=$work_dir/list
new_state=$work_dir/state
: >"$history"
: >"$new_state"

validate_state
install
