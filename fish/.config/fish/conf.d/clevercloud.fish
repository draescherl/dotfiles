alias ccssh="ssh BASTION"

abbr workup "sudo systemctl start wg-quick-work.service"
abbr workdown "sudo systemctl stop wg-quick-work.service"

abbr dbsup "sudo systemctl start wg-quick-dbs2.service"
abbr dbsdown "sudo systemctl stop wg-quick-dbs2.service"

function ccbackup
    # Fetch all secrets in a single 1Password call, then split into env vars.
    set -l fields (op item get rustic-backup --vault Employee --reveal --format json \
        | jq -r '.fields | map(select(.label != null)) | INDEX(.label)
                 | .S3_REGION.value, .S3_BUCKET.value, .S3_ENDPOINT.value,
                   .S3_ACCESS_KEY_ID.value, .S3_SECRET_ACCESS_KEY.value, .password.value')
    or return

    set -lx RUSTIC_REPO_OPT_REGION $fields[1]
    set -lx RUSTIC_REPO_OPT_BUCKET $fields[2]
    set -lx RUSTIC_REPO_OPT_ENDPOINT $fields[3]
    set -lx OPENDAL_ACCESS_KEY_ID $fields[4]
    set -lx OPENDAL_SECRET_ACCESS_KEY $fields[5]
    set -lx RUSTIC_PASSWORD $fields[6]
    set -lx RUSTIC_REPO_OPT_ROOT "/"
    set -lx RUSTIC_REPOSITORY "opendal:s3"
    rustic $argv
end

function probackup
    ccbackup backup ~/Documents/pro
end

function exherbobackup
    set -l MACHINE_PATH "/var/lib/machines/exherbo"
    set -l BACKUP_DIR "$HOME/Documents/exherbo-backups"
    set -l TIMESTAMP (date +%Y%m%d-%H%M%S)
    set -l BACKUP_FILE "$BACKUP_DIR/exherbo-$TIMESTAMP.tar.gz"

    # Check if the machine is running
    if machinectl status exherbo &>/dev/null
        echo "Error: Machine 'exherbo' is currently running. Please stop it before backing up." >&2
        echo "You can stop it with: sudo machinectl stop exherbo" >&2
        return 1
    end

    # Check if source directory exists
    if not sudo test -d "$MACHINE_PATH"
        echo "Error: Source directory $MACHINE_PATH does not exist" >&2
        return 1
    end

    # Create backup directory if it doesn't exist
    if not test -d "$BACKUP_DIR"
        echo "Creating backup directory: $BACKUP_DIR"
        mkdir -p "$BACKUP_DIR" || return 1
    end

    # Get size for progress bar
    set -l SIZE (sudo du -sb "$MACHINE_PATH" | cut -f1)

    if test -z "$SIZE"
        echo "Error: Failed to calculate directory size" >&2
        return 1
    end

    # Create backup with progress bar
    echo "Creating backup: $BACKUP_FILE"
    if sudo tar -c -C "$MACHINE_PATH" . | pv -s "$SIZE" | gzip > "$BACKUP_FILE"
        echo "Backup completed successfully: $BACKUP_FILE"
        set -l BACKUP_SIZE (du -h "$BACKUP_FILE" | cut -f1)
        echo "Backup size: $BACKUP_SIZE"
        return 0
    else
        echo "Error: Backup failed" >&2
        return 1
    end
end

function exherborestore
    set -l MACHINE_PATH "/var/lib/machines/exherbo"
    set -l BACKUP_DIR "$HOME/Documents/exherbo-backups"

    # Find the most recent backup (names are timestamped, so newest sorts last)
    set -l BACKUP_FILE (path sort --reverse $BACKUP_DIR/exherbo-*.tar.gz)[1]

    if test -z "$BACKUP_FILE"
        echo "Error: No backup found in $BACKUP_DIR" >&2
        return 1
    end

    # Check if the machine is running
    if machinectl status exherbo &>/dev/null
        echo "Error: Machine 'exherbo' is currently running. Please stop it before restoring." >&2
        echo "You can stop it with: sudo machinectl stop exherbo" >&2
        return 1
    end

    echo "Latest backup: $BACKUP_FILE"
    echo "This will ERASE $MACHINE_PATH and replace it with the backup contents."
    read -l -P "Continue? [y/N] " confirm
    if not string match -qi y -- "$confirm"
        echo "Aborted."
        return 1
    end

    # Make sure the target directory exists
    sudo mkdir -p "$MACHINE_PATH" || return 1

    # Wipe existing contents so removed files don't linger after restore
    echo "Clearing $MACHINE_PATH"
    sudo find "$MACHINE_PATH" -mindepth 1 -delete || return 1

    # Restore with a progress bar (pv reads the file size automatically)
    echo "Restoring from $BACKUP_FILE"
    if pv "$BACKUP_FILE" | gzip -d | sudo tar -x -C "$MACHINE_PATH"
        echo "Restore completed successfully into $MACHINE_PATH"
        return 0
    else
        echo "Error: Restore failed" >&2
        return 1
    end
end

function cleverssh
    ssh -t bastion -- "source /data/bastion/.bashrc; $argv" 
end

function vmssh
    cleverssh instanceSSH $argv
end

function hvssh
    ssh -t "root@$argv.clvrcld.net"
end

function idssh
    cleverssh sshToFirstAppInstances $argv
end

