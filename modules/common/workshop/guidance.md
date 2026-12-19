# Workshop

Use the native shell to run `workshop 'command'` on the disposable remote Linux worker.
The local checkout is authoritative. Use `workshop rsync-up ./ project/` and
`workshop rsync-down project/out/file ./` for transfers. Use `rsync -e 'workshop ssh'`
with host `workshop` for custom filters. Do not upload secrets or local credentials.
Use `workshop forward 8080:localhost:8080` for a loopback tunnel.

Use native background shell calls for long operations. For disconnect-resistant
work, run `workshop run UNIQUE-NAME program args...` in a background shell. It
starts a transient user service and follows it. `workshop wait UNIQUE-NAME`
reconnects without relaunching. Inspect with `workshop journalctl --user -u NAME`
and stop with `workshop systemctl --user stop NAME`. A transport failure never
authorizes replaying a command. Ordinary shell jobs and wait share one shell.

Use `workshop systemd-run --user --slice=workshop-passive.slice --unit=NAME ...`
for development servers. Use `workshop android-start NAME`, `android-adb NAME ...`,
`android-list`, `android-stop NAME`, `android-reset NAME` on the worker. Passive
services and Android containers do not hold the VM awake. Stop after five idle
minutes, deletion after one hour total idle. Save needed files before deletion.

Keep small reusable assets in /workshop/persistent and setup scripts in
/workshop/settings/setup. Use numbered, bounded, idempotent scripts with network
preflight and verified downloads. Use metadata-authenticated `yc storage s3` for
manual DATA operations. Preserve the default AWS profile for cache and mount tools.
Use verified mirror/<artifact>/<version> keys; never overwrite mismatches.
Passwordless sudo is for installing tools; keep work inside the workload cgroups.
