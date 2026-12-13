#!/bin/sh
# Behaviour of bin/git, the wrapper. Run with `devbox run -- task test`.

root=${ROOT:?run the tests with devbox run -- task test}

# A stand-in for the real git, after the wrapper on PATH, that prints its arguments.
setUp() {
    real=$SHUNIT_TMPDIR/real
    mkdir -p "$real"
    printf '#!/bin/sh\necho "real git $*"\n' >"$real/git"
    chmod +x "$real/git"
    # Bash alone, for a PATH that must hold no other git.
    shell=$SHUNIT_TMPDIR/shell
    mkdir -p "$shell"
    ln -sf "$(command -v bash)" "$shell/bash"
}

# wrapped args…: the wrapper run with these arguments, with only the wrapper and the stand-in on PATH.
wrapped() {
    env -u HUSKY -u GIT_CONFIG_PARAMETERS PATH="$root/bin:$real:/usr/bin:/bin" git "$@"
}

test_a_command_that_keeps_hooks_runs_the_next_git_on_path_with_the_same_arguments() {
    output=$(wrapped commit -m 'two words' 2>&1)
    assertEquals 0 $?
    assertEquals 'real git commit -m two words' "$output"
}

test_a_command_that_skips_hooks_is_refused_without_running_git() {
    output=$(wrapped commit -n -m x 2>&1)
    assertEquals 1 $?
    assertNotContains "$output" 'real git'
    assertContains "$output" 'git commit -n'
}

test_no_verify_from_a_script_is_refused() {
    printf '#!/bin/sh\ngit push --no-verify\n' >"$SHUNIT_TMPDIR/script.sh"
    output=$(env PATH="$root/bin:$real:/usr/bin:/bin" sh "$SHUNIT_TMPDIR/script.sh" 2>&1)
    assertEquals 1 $?
    assertNotContains "$output" 'real git'
}

test_an_environment_that_skips_hooks_is_refused() {
    HUSKY=0 PATH="$root/bin:$real:/usr/bin:/bin" git commit -m x >/dev/null 2>&1
    assertEquals 'HUSKY=0' 1 $?
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/dev/null \
        PATH="$root/bin:$real:/usr/bin:/bin" git commit -m x >/dev/null 2>&1
    assertEquals 'GIT_CONFIG_KEY_0' 1 $?
}

test_the_wrapper_listed_twice_on_path_still_reaches_the_real_git() {
    output=$(env PATH="$root/bin:$root/bin:$real:$shell" git status 2>&1)
    assertEquals 'real git status' "$output"
}

test_without_another_git_on_path_it_says_so() {
    output=$(env PATH="$root/bin:$shell" "$root/bin/git" status 2>&1)
    assertEquals 127 $?
    assertContains "$output" 'no git found'
}


test_a_git_that_runs_the_wrapper_again_with_the_same_arguments_is_stopped() {
    # A git that runs git from PATH again, as a child, with the same arguments. It stops by itself
    # after a few rounds, so a failing test can't loop without end.
    mkdir -p "$SHUNIT_TMPDIR/loop"
    cat >"$SHUNIT_TMPDIR/loop/git" <<'END'
#!/bin/sh
n=${RERUNS:-0}
[ "$n" -ge 5 ] && { echo "ran 5 times"; exit 3; }
RERUNS=$((n + 1)) git "$@"
END
    chmod +x "$SHUNIT_TMPDIR/loop/git"
    output=$(env PATH="$root/bin:$SHUNIT_TMPDIR/loop:$shell" git status 2>&1)
    assertNotEquals 0 $?
    assertContains "$output" 'loop without end'
    assertNotContains "$output" 'ran 5 times'
}

test_a_git_that_runs_git_with_other_arguments_reaches_the_real_git() {
    # As git runs an alias (!git …) or a helper: git from PATH, as a child, with other arguments.
    mkdir -p "$SHUNIT_TMPDIR/alias"
    cat >"$SHUNIT_TMPDIR/alias/git" <<'END'
#!/bin/sh
echo "outer git $*"
PATH=$INNER_PATH git inner
END
    chmod +x "$SHUNIT_TMPDIR/alias/git"
    output=$(env PATH="$root/bin:$SHUNIT_TMPDIR/alias:$shell" INNER_PATH="$root/bin:$real:$shell" git outer 2>&1)
    assertEquals 0 $?
    assertEquals "$(printf 'outer git outer\nreal git inner')" "$output"
}

test_a_developer_dir_reaches_a_git_other_than_the_macos_shim_unchanged() {
    cat >"$real/git" <<'END'
#!/bin/sh
echo "DEVELOPER_DIR=$DEVELOPER_DIR SDKROOT=$SDKROOT"
END
    output=$(env PATH="$root/bin:$real:$shell" DEVELOPER_DIR=/no/such/sdk SDKROOT=/no/such/sdk/root git status 2>&1)
    assertEquals 'DEVELOPER_DIR=/no/such/sdk SDKROOT=/no/such/sdk/root' "$output"
}

# On macOS, the real /usr/bin/git shim with a DEVELOPER_DIR like a Nix Apple SDK's: no git, and an
# xcrun that looks the tool up on PATH, where it finds the wrapper. The xcrun stops by itself after
# a few rounds, so a failing test can't loop without end.
test_the_macos_shim_with_a_developer_dir_that_has_no_git_runs_the_system_git() {
    if ! [ -x /usr/bin/xcrun ] || ! [ -x /usr/bin/git ]; then
        startSkipping
    fi
    sdk=$SHUNIT_TMPDIR/sdk
    mkdir -p "$sdk/usr/bin"
    cat >"$sdk/usr/bin/xcrun" <<'END'
#!/bin/sh
tool=$1
shift
n=${RERUNS:-0}
[ "$n" -ge 5 ] && { echo "ran 5 times"; exit 3; }
RERUNS=$((n + 1)) "$tool" "$@"
END
    chmod +x "$sdk/usr/bin/xcrun"
    output=$(env PATH="$root/bin:/usr/bin:/bin" DEVELOPER_DIR="$sdk" SDKROOT="$sdk" git --version 2>&1)
    assertEquals 0 $?
    assertContains "$output" 'git version'
}
