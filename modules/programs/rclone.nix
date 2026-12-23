{ config, pkgs, ... }:

let
  bisyncWorkDir = "$HOME/.local/state/rclone/bisync";
in
{
  environment.systemPackages = [
    pkgs.rclone

    # --- SETUP SCRIPT ---
    (pkgs.writeShellScriptBin "nix-rclone-setup" ''
      #!/usr/bin/env bash
      set -euo pipefail

      REMOTE=""
      DIR_NAME=""
      CLOUD_DIR=""

      while [[ $# -gt 0 ]]; do
        case $1 in
          -r|--remote) REMOTE="$2"; shift 2 ;;
          -d|--dir) DIR_NAME="$2"; shift 2 ;;
          -c|--cloud-dir) CLOUD_DIR="$2"; shift 2 ;;
          *) echo "Unknown parameter: $1"; exit 1 ;;
        esac
      done

      if [ -z "$REMOTE" ] || [ -z "$DIR_NAME" ]; then
        echo "Usage: nix-rclone-setup --remote <remotename> --dir <localfolder> [--cloud-dir <remotefolder>]"
        echo "Example 1 (Whole drive): nix-rclone-setup --remote onedrive --dir AllFiles"
        echo "Example 2 (Specific folder): nix-rclone-setup --remote onedrive --dir School --cloud-dir Documents/School"
        exit 1
      fi

      if [ -z "$CLOUD_DIR" ]; then
        REMOTE_PATH="$REMOTE:"
      else
        REMOTE_PATH="$REMOTE:$CLOUD_DIR"
      fi

      BASE_DIR="$HOME/Rclone"
      SYNC_DIR="$BASE_DIR/$DIR_NAME"
      ENV_DIR="$HOME/.config/rclone"
      ENV_FILE="$ENV_DIR/bisync-$DIR_NAME.env"
      STATE_DIR="${bisyncWorkDir}"
      WANTS_DIR="$HOME/.config/systemd/user/timers.target.wants"

      mkdir -p "$SYNC_DIR" "$ENV_DIR" "$STATE_DIR" "$WANTS_DIR"

      echo "1. Checking authentication for '$REMOTE'..."
      if ! ${pkgs.rclone}/bin/rclone listremotes | grep -q "^$REMOTE:"; then
        echo "Remote '$REMOTE' not found. Launching interactive setup..."
        ${pkgs.rclone}/bin/rclone config
      fi

      echo "2. Checking bisync state status for $DIR_NAME..."
      if [ ! -f "$ENV_FILE" ]; then
        echo "First run detected. Performing initial --resync. This may take a while..."
        ${pkgs.rclone}/bin/rclone bisync "$REMOTE_PATH" "$SYNC_DIR" \
          --workdir "$STATE_DIR" \
          --resync --verbose

        {
          echo "REMOTE_PATH=$REMOTE_PATH"
          echo "SYNC_DIR=$DIR_NAME"
        } > "$ENV_FILE"
      else
        echo "Bisync environment already exists. Skipping --resync."
      fi

      echo "3. Starting background sync timer for $DIR_NAME..."
      ln -sf "/etc/systemd/user/rclone-bisync@.timer" "$WANTS_DIR/rclone-bisync@$DIR_NAME.timer"
      systemctl --user daemon-reload
      systemctl --user start "rclone-bisync@$DIR_NAME.timer"

      echo "Setup complete! '$REMOTE_PATH' is actively syncing to '$SYNC_DIR'."
    '')

    # --- MANUAL RUN SCRIPT ---
    (pkgs.writeShellScriptBin "nix-rclone-run" ''
      #!/usr/bin/env bash
      set -euo pipefail

      ENV_DIR="$HOME/.config/rclone"
      RUN_ALL=false
      DRY_RUN=false
      RESYNC=false
      ASSUME_YES=false
      LIST_ONLY=false
      TARGETS=()

      while [[ $# -gt 0 ]]; do
        case $1 in
          --all) RUN_ALL=true; shift 1 ;;
          -d|--dir) TARGETS+=("$2"); shift 2 ;;
          --dry-run) DRY_RUN=true; shift 1 ;;
          --resync) RESYNC=true; shift 1 ;;
          -y|--yes) ASSUME_YES=true; shift 1 ;;
          --list) LIST_ONLY=true; shift 1 ;;
          *)
            TARGETS+=("$1")
            shift 1
            ;;
        esac
      done

      discover_names() {
        for env_file in "$ENV_DIR"/bisync-*.env; do
          [ -e "$env_file" ] || continue
          base=$(basename "$env_file" .env)
          printf '%s\n' "''${base#bisync-}"
        done
      }

      if [ "$LIST_ONLY" = true ]; then
        discover_names
        exit 0
      fi

      if [ "$RESYNC" = true ] && [ "$RUN_ALL" = true ]; then
        echo "❌ Refusing --resync --all. Specify explicit target(s) with -d <name>."
        exit 1
      fi

      if [ "$RUN_ALL" = true ]; then
        mapfile -t TARGETS < <(discover_names)
      fi

      if [ "''${#TARGETS[@]}" -eq 0 ]; then
        echo "Usage:"
        echo "  nix-rclone-run --all [--dry-run]"
        echo "  nix-rclone-run -d <name> [-d <name2>] [--dry-run]"
        echo "  nix-rclone-run -d <name> --resync [--dry-run] [--yes]"
        echo "  nix-rclone-run <name> [name2...]"
        echo "  nix-rclone-run --list"
        exit 1
      fi

      failures=0
      for name in "''${TARGETS[@]}"; do
        env_file="$ENV_DIR/bisync-$name.env"
        if [ ! -f "$env_file" ]; then
          echo "❌ Missing env file for '$name' ($env_file)"
          failures=$((failures + 1))
          continue
        fi

        # shellcheck disable=SC1090
        source "$env_file"
        local_dir="$HOME/Rclone/$SYNC_DIR"

        if [ "$RESYNC" = true ]; then
          echo "⚠️  Resync will rebuild bisync baseline for '$name': $REMOTE_PATH <-> $local_dir"
          if [ "$DRY_RUN" = false ] && [ "$ASSUME_YES" = false ]; then
            read -r -p "Continue with --resync for '$name'? (y/N): " ans
            if [[ ! "$ans" =~ ^[Yy]$ ]]; then
              echo "Skipping '$name'."
              continue
            fi
          fi

          timer_was_active=false
          if systemctl --user is-active --quiet "rclone-bisync@$name.timer"; then
            timer_was_active=true
            systemctl --user stop "rclone-bisync@$name.timer"
          fi

          resync_args=(
            bisync "$REMOTE_PATH" "$local_dir"
            --workdir "${bisyncWorkDir}"
            --resync
            --verbose
            --conflict-resolve newer
            --resilient
            --recover
          )
          if [ "$DRY_RUN" = true ]; then
            resync_args+=(--dry-run)
          fi

          if ${pkgs.rclone}/bin/rclone "''${resync_args[@]}"; then
            echo "✅ Resync finished for '$name'"
          else
            echo "❌ Resync failed for '$name'"
            failures=$((failures + 1))
          fi

          if [ "$timer_was_active" = true ]; then
            systemctl --user reset-failed "rclone-bisync@$name.service" 2>/dev/null || true
            systemctl --user start "rclone-bisync@$name.timer"
          fi
          continue
        fi

        if [ "$DRY_RUN" = true ]; then
          echo "🔍 Dry-run bisync for '$name' ($REMOTE_PATH <-> $local_dir)..."
          if ! ${pkgs.rclone}/bin/rclone bisync "$REMOTE_PATH" "$local_dir" \
            --workdir "${bisyncWorkDir}" \
            --max-lock 30m \
            --verbose \
            --conflict-resolve newer \
            --resilient \
            --recover \
            --dry-run; then
            failures=$((failures + 1))
          fi
          continue
        fi

        if systemctl --user is-active --quiet "rclone-bisync@$name.service"; then
          echo "⏳ '$name' is already running; waiting for it to finish..."
          while systemctl --user is-active --quiet "rclone-bisync@$name.service"; do
            sleep 2
          done
        fi

        echo "▶️  Running bisync for '$name'..."
        systemctl --user reset-failed "rclone-bisync@$name.service" 2>/dev/null || true
        if systemctl --user start --wait "rclone-bisync@$name.service"; then
          echo "✅ Finished '$name'"
        else
          echo "❌ Failed '$name' (check: journalctl --user -u rclone-bisync@$name.service -n 40)"
          failures=$((failures + 1))
        fi
      done

      exit "$failures"
    '')

    # --- REMOVE SCRIPT ---
    (pkgs.writeShellScriptBin "nix-rclone-remove" ''
      #!/usr/bin/env bash
      set -euo pipefail

      DIR_NAME=""
      REMOVE_ALL=false
      WANTS_DIR="$HOME/.config/systemd/user/timers.target.wants"

      while [[ $# -gt 0 ]]; do
        case $1 in
          -d|--dir) DIR_NAME="$2"; shift 2 ;;
          --all) REMOVE_ALL=true; shift 1 ;;
          *) echo "Unknown parameter: $1"; exit 1 ;;
        esac
      done

      cleanup_one() {
        local d="$1"
        systemctl --user stop "rclone-bisync@$d.timer" "rclone-bisync@$d.service" 2>/dev/null || true
        rm -f "$WANTS_DIR/rclone-bisync@$d.timer" \
              "$HOME/.config/systemd/user/rclone-bisync@$d.timer" \
              "$HOME/.config/rclone/bisync-$d.env"
        echo "✅ Disabled sync for: $d"
      }

      if [ "$REMOVE_ALL" = true ]; then
        echo "Removing ALL rclone bisync timers..."
        for env_file in "$HOME/.config/rclone"/bisync-*.env; do
          [ -e "$env_file" ] || continue
          name=$(basename "$env_file" .env)
          cleanup_one "''${name#bisync-}"
        done
        systemctl --user daemon-reload
        echo "All background syncs stopped. Your local files in ~/Rclone/ were NOT deleted."
        exit 0
      fi

      if [ -z "$DIR_NAME" ]; then
        echo "Usage: nix-rclone-remove --dir <foldername> OR nix-rclone-remove --all"
        exit 1
      fi

      cleanup_one "$DIR_NAME"
      systemctl --user daemon-reload
      echo "Note: Your local files are kept at ~/Rclone/$DIR_NAME."
    '')
  ];

  # --- SYSTEMD SERVICE TEMPLATE ---
  systemd.user.services."rclone-bisync@" = {
    description = "Automated Rclone Bisync for %i";
    after = [ "network-online.target" ];
    unitConfig = {
      ConditionPathExists = "%h/.config/rclone/bisync-%i.env";
    };
    serviceConfig = {
      Type = "oneshot";
      EnvironmentFile = "%h/.config/rclone/bisync-%i.env";
      ExecStart = "${pkgs.rclone}/bin/rclone bisync \${REMOTE_PATH} %h/Rclone/\${SYNC_DIR} --workdir %h/.local/state/rclone/bisync --max-lock 30m --verbose --conflict-resolve newer --resilient --recover";
    };
  };

  # --- SYSTEMD TIMER TEMPLATE ---
  systemd.user.timers."rclone-bisync@" = {
    description = "Timer for automated rclone bisync (%i)";
    timerConfig = {
      OnBootSec = "3m";
      OnUnitActiveSec = "5m";
      RandomizedDelaySec = "30s";
      Persistent = true;
      Unit = "rclone-bisync@%i.service";
    };
  };
}
