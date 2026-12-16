# A nu_binary's/nu_test's entry point, run by its launcher (see
# scripts/launcher.nu) with the plugin's nu:
#
#   runner.nu <staged|repo> <base> <src> <lib> <args...>
#
# Runs the script `src` with the same nu, with `args` - and with modules
# `use`able relative to the repository root, and runfiles.nu (`lib`) able to
# find its runtime files. Those are where Please staged them for a test (or
# `plz run --in_tmp_dir`), relative to `base`; or, for a plain `plz run`,
# relative to the repository root, `base` - whether they're source files or
# other rules' outputs, in plz-out.
def --wrapped main [mode: string, base: string, src: string, lib: string, ...args] {
    let roots = if $mode == "staged" {
        [$base]
    } else {
        [$base ($base | path join plz-out gen) ($base | path join plz-out bin)]
    }
    # runfiles.nu tells modules where to look for runtime files from this.
    $env.PLZ_NU_RUNFILES_ROOTS = ($roots | str join (char record_sep))
    let include_path = ($roots | first (if $mode == "staged" { 1 } else { 2 }) | append ($lib | path dirname))
    exec $nu.current-exe --no-config-file --include-path ($include_path | str join (char record_sep)) $src ...$args
}
