# OMZ Plus! task runner

# List available recipes
default:
    @just --list

# Run the full test suite (e2e tests need network)
test:
    env -u OMZ_PLUS bats --jobs 4 tests

# Run a single test file, eg: just test-file pins
test-file name:
    env -u OMZ_PLUS bats tests/{{name}}.bats
