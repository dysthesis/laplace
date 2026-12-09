set working-directory := ".."

pins_dir := "user/wrapped/npins"

# List wrapper source pins.
list:
    npins -d {{ quote(pins_dir) }} show

# Preview updates for the named pins, or all pins if no names are given.
[positional-arguments]
preview *NAMES:
    npins -d {{ quote(pins_dir) }} update --dry-run -- "$@"

# Update one pin without committing or pushing.
update NAME:
    npins -d {{ quote(pins_dir) }} update -- {{ quote(NAME) }}

# Verify the hashes of the named pins, or of all pins if no names are given.
[positional-arguments]
verify *NAMES:
    npins -d {{ quote(pins_dir) }} verify -- "$@"

# Run another npins subcommand, such as add, freeze or remove.
[positional-arguments]
run +ARGS:
    npins -d {{ quote(pins_dir) }} "$@"
