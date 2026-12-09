# Keep existing sandbox storage

The command name changes to `rx-sandbox`. Existing engine storage keeps its names.

Keep the `hc-sandbox` data folder, runtime folders, labels, and image namespace.
Keep the `hcsb-` prefix for containers, networks, and volumes.
Keep the engine settings file and the paths inside helper images.

Podman records absolute paths in its database.
A name change could disconnect existing storage or leave containers behind.
The rename therefore does not move storage or change object identities.
Existing stored-path checks still apply.

Write new screenshots to `.rx-sandbox/out/`.
Leave `.hc-sandbox/` in place without copying or deleting its files.
Exclude both folders from build copies and Git.
Both command names use the same new output folder.
