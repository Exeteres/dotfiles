# Workshop

Use the native shell to run `workshop 'command'` on the disposable remote Linux worker.
The local checkout is authoritative. Use `workshop rsync-up reviewed/ project/` and
`workshop rsync-down project/out/file ./` for transfers. Use `rsync -e 'workshop ssh'`
with host `workshop` for custom filters. Do not upload secrets or local credentials.
Use `workshop forward 8080:localhost:8080` for a loopback tunnel.

Maximize useful throughput on the 16-vCPU, 32-GiB worker. Use as much available
CPU and memory as the build can use productively. Parallelize independent builds
and tests in separate Workshop invocations and use tool-native parallelism (e.g.
`make -j$(nproc)` on the worker). Do not reserve cores for other builds; Linux
shares idle capacity automatically. Avoid multiplying parallelism across nested
tools. Reduce concurrency if memory pressure or I/O contention slows progress.
Workloads share a 29 GiB soft and 30 GiB hard memory limit. Check `free -h`,
`systemd-cgtop -b -n1` and `/proc/pressure/{cpu,memory,io}` when tuning.

Use normal priority for builds. Use `workshop -i bash` for interactive work,
`workshop --priority=low 'command'` or `workshop run --priority=low NAME program ...`
for background maintenance. Priorities high, normal and low change relative CPU
and I/O weights under contention, not CPU limits. Reserve high for latency-sensitive work.

Never run or wait for long operations in the foreground. Start builds, test suites,
large transfers and other potentially long operations with the native shell's
`background: true`. This also applies to `workshop wait`, long log follows and
port forwards. Rely on completion notifications; do not poll or sleep to wait.
For disconnect-resistant work, run `workshop run UNIQUE-NAME program args...` in a background shell. It
starts a transient user service and follows it. `workshop wait UNIQUE-NAME`
reconnects without relaunching. Inspect with `workshop journalctl --user -u NAME`
and stop with `workshop systemctl --user stop NAME`. A transport failure never
authorizes replaying a command. Each invocation starts in the worker home.

Prefer one background call for a complete attempt, using the project's existing
build or test entrypoint. Example (replace the paths and unique name):
`workshop run --upload reviewed/ build-42/ --cwd build-42 --download build-42/out/report.json ./report.json build-42 make check`.
Repeat `--upload LOCAL REMOTE` for selected inputs and `--download REMOTE LOCAL`
for needed outputs. Remote transfer paths are relative to the worker home, not
`--cwd`. Uploads run before launch and downloads only after success. Use a fresh
directory for clean builds; uploads do not delete stale files. Never sync an
unreviewed checkout. Use separate workspaces for concurrent writers.

Edit source locally and transfer the changed files directly. Avoid writing
temporary patches, wrappers or scripts just to change directory, copy inputs,
capture exit status or run an existing command. For short diagnostics, request
related facts together and dispatch independent calls in parallel. While a job
runs, do independent useful work rather than checking progress.

Use `workshop run --passive NAME program ...` for development servers and
`workshop docker-run --passive --name NAME IMAGE ...` for passive containers.
Both detach immediately. Do not use passive mode for builds or tests.
Use `workshop android-start NAME`, `android-adb NAME ...`,
`android-list`, `android-stop NAME`, `android-reset NAME` on the worker. Passive
services and Android containers do not hold the VM awake. Stop after five idle
minutes, deletion after one hour total idle. Save needed files before deletion.

Keep small reusable assets in /workshop/persistent and setup scripts in
/workshop/settings/setup. Use numbered, bounded, idempotent scripts with network
preflight and verified downloads. Use metadata-authenticated `yc storage s3` for
manual DATA operations. Preserve the default AWS profile for cache and mount tools.
Use verified mirror/<artifact>/<version> keys; never overwrite mismatches.
Passwordless sudo is for installing tools; keep work inside the workload cgroups.
