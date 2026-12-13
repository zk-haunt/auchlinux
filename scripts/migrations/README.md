# Migrations

Fix-up steps a change needs once on a desktop installed before it, run by
`scripts/install/update.sh` after `apply-config.sh`: each `NNN-name.sh` once, in
order, recorded in `~/.local/state/auch/migrations`. A fresh install records
them all as run (`update.sh --mark-done`, from `install-pac-nsetup.sh`).

A migration runs as the user, gets the repo's path in `$REPO`, must be safe to
run twice, and exits non-zero only when the next ones shouldn't run yet. No
sudo in them: something that needs root is printed as a command to run.
