# rx-sandbox

`rx-sandbox` builds, runs, and tests the product in a worktree. It uses
a container engine: rootless Podman or Docker. An agent uses it to run the
real product many times, with no dialog for the user.

## Use it

1. Add `rx-sandbox.toml` only if the worktree root has neither config file.
   Keep an existing `hc-sandbox.toml`. The worktree also needs a `Containerfile`.
2. Run the steps from the worktree, or give the folder with `-C <dir>`:

   ```sh
   rx-sandbox build
   rx-sandbox up
   rx-sandbox test
   rx-sandbox exec -- <command> [args...]
   rx-sandbox logs [--tail N]
   rx-sandbox down
   rx-sandbox ls
   ```

3. Read the screenshots in `.rx-sandbox/out/` in the worktree.
4. Change the code, then run `build`, `up`, and `test` again.

`up --publish` also publishes the app port on `127.0.0.1` with a random host
port. The command prints the URL. Use it when the user wants to look at the
app.

## Compatibility

Use `rx sandbox ARGS...` to run the same tool.
The `hc-sandbox` command remains a relative link to `rx-sandbox`.
The tool reads `hc-sandbox.toml` only when `rx-sandbox.toml` is absent.
The nearest parent with either config file wins.
An invalid new config does not fall back to the old config.
The tool reads `HC_SANDBOX_ENGINE` when `RX_SANDBOX_ENGINE` is empty or absent.
New output goes to `.rx-sandbox/out/`. Old output stays in `.hc-sandbox/`.
See [the storage decision](rx-sandbox-storage.md).

## Engine

Podman is the default. Use the `--engine` option to pick the engine for one
command. Put it before the command:

```sh
rx-sandbox --engine docker build
rx-sandbox --engine podman build
```

The order of choice is: the `--engine` option, then the `RX_SANDBOX_ENGINE`
variable, then the `engine` key of the settings file, then Podman. To set
the engine for the machine, use
`${XDG_CONFIG_HOME:-~/.config}/hc/sandbox.toml`:

```toml
engine = "docker"
```

The `RX_SANDBOX_ENGINE` variable, `podman` or `docker`, overrides the file.
The `--engine` option overrides both.
The optional `dns` key sets the Docker build resolver. See the build network.
The wrapper refuses other values and unknown keys. The commands, the config
file, and the limits are the same for each engine. The sections below give
the differences.

For Docker, the wrapper uses the `docker` command. It finds the daemon
address in `DOCKER_HOST`, or else in the current Docker context. Then it runs
each command with that address and an empty Docker config folder in the
runtime folder. So the Docker config of the user does not apply. The Docker
command adds proxy settings from that config to each new container, and an
empty config stops this. A context with TLS files does not work. If the
daemon has no user namespace or no seccomp filter, `build` stops and the
other commands give a warning. A daemon on a local socket counts as having
a user namespace when its process maps UID 0 to a non-zero UID. See the
residual risks.

## Config file

```toml
name = "sandbox-hello"
containerfile = "Containerfile"
port = 8000
ready_path = "/"
ready_timeout = 60
test_command = ["python", "-m", "unittest"]

[[pages]]
path = "/"
expect = "count is "
```

- `name` is the project name. It names the images and the cache volume.
- `containerfile` is a relative path in the worktree. The default is
  `Containerfile`.
- `port` is the port that the app listens on in the pod. Listen on the pod
  address. The pod host name gives this address, for example
  `socket.gethostbyname(socket.gethostname())` in Python. The browser and
  `--publish` use this address.
- `test_command` runs in the app container during `test`.
- Each page in `pages` gets a screenshot. The page text must contain
  `expect`. The browser runs page scripts and WebGL before it reads the text.

The wrapper refuses unknown keys. The config cannot add engine options.

See `examples/sandbox-hello` for a full example.

## Limits

| Item | Build step | Run step |
|------|------------|----------|
| Network | Public internet through a filter | Internal network, no route out |
| Host, LAN, tailnet, link-local | Refused by the filter | No route |
| Host folders | None. The worktree arrives as a copy. | None |
| Volumes | `/cache`; the layer store | `/cache` |
| Capabilities | Each step: CHOWN, DAC_OVERRIDE, FOWNER, FSETID, SETUID, SETGID, in the user namespace of the engine | None |
| `no-new-privileges` | Yes | Yes |
| Host environment | None | None |
| Engine socket | Not mounted | Not mounted |
| Memory, processes, CPUs | 4 GB, 1024, 4 | 2 GB, 512, 2 |
| Published port | None | `127.0.0.1` only, with `--publish` |

### The build

The engine builds only the files in `rx-sandbox.d/` on the host. These are
the egress, builder, and browser images. With Podman, these builds also get
`SETFCAP`, because the builder packages set file capabilities. Project builds
do not get it. Docker builds these images with its default settings.

A project build runs in the builder container. The wrapper sends a copy of
the worktree to the builder as a tar stream. It reads the worktree through one
open folder handle, and it opens each file and folder without following links.
It sends a link as a link. It leaves out `.rx-sandbox` and `.hc-sandbox`. The builder runs
`buildah` with `--isolation chroot` on the copy. Each `RUN` step gets only the
capabilities in the table. The builder sends a `docker-archive` image back
on its output, and the engine loads it with `load`.
The layers stay in the `hcsb-store-<id>` volume for the next build. The id is
the project name and a hash of the worktree path.

The builder joins the network of a small egress container. With Podman,
this container is on a `pasta` network with `--no-map-gw`. With Docker, it is
on the default `bridge` network. So base image pulls, `ADD <url>`, and
`RUN --network=host` all use that network. The egress container has no
capabilities. It only keeps the network open. A second container joins that
network with only `NET_ADMIN`, loads `rx-sandbox.d/egress.nft`, and stops
before the build starts. The rules refuse private, loopback, link-local,
carrier-grade NAT (the tailnet range), and multicast addresses, and each
address of the host. IPv6 traffic must go to `2000::/3`. The builder has no
`NET_ADMIN`, so it cannot change the rules.

With Podman, DNS goes to the `pasta` forwarder at `169.254.1.1`, and from
there to the host resolver. With Docker, DNS goes to the public resolver
`9.9.9.9`. The filter accepts it as a public address.

With Docker, the user can set another resolver with the `dns` key in the
settings file. The value is one IPv4 or IPv6 address:

```toml
engine = "docker"
dns = "192.0.2.53"
```

The wrapper refuses any other value. The build uses this address for DNS. If
the address is not public, the filter accepts UDP and TCP port 53 to this one
address, before it refuses private addresses. It accepts no other port and no
other private address. If the address is public, the filter adds no
exception. Podman ignores the key.

### The run step

With Podman, the pod uses an internal network with no DNS. The app and the
browser share the pod. Neither container has a host folder. The app runs
the code from its image. Rebuild to change it.

Docker has no pods. A Docker internal network also lets a container connect
to host services on its gateway address. So the wrapper makes its own pod:

1. A holder container joins a network, with the pod name as its host name
   and the published port. It has no capabilities and only waits. The
   network is internal. With `up --publish`, Docker cannot publish a port
   from an internal network. So the network is then a normal bridge network.
2. A second container joins the network namespace of the holder with only
   `NET_ADMIN`. It loads `rx-sandbox.d/run.nft` and stops.
3. The app and the browser join the network namespace of the holder.

The rules accept replies and connections to the addresses of the namespace.
They refuse each other new outgoing connection, also to the gateway. They
refuse the Docker DNS server at `127.0.0.11`. The app and the browser have no
`NET_ADMIN`, so they cannot change the rules.

The bridge gateway is not an address of the namespace. So the rules refuse
it, as they refuse each host address. A test checks this.

The browser container has headless Chromium. The wrapper copies each
screenshot from the browser into `.rx-sandbox/out/` in the worktree. Git
ignores this folder.

### Logs

Podman sends container output to the user journal by default. A build writes
many lines, and the image archive on its output is binary data. So the
wrapper keeps the journal out of each container.

Each `podman` command gets `CONTAINERS_CONF_OVERRIDE`. It points to a
`containers.conf` file in the runtime folder that sets `log_driver = "none"`.
This default also covers the pod infra container, which takes no log flag.

| Container | Log driver | Why |
|-----------|------------|-----|
| Builder | `none` | The wrapper reads its output directly. |
| Egress, egress setup | `none` | They have no useful output. |
| Pod infra, browser | `none` | They only wait. |
| App | `k8s-file`, 10 MB at most | `rx-sandbox logs` reads it. |

Docker has no such override file. So each Docker helper container gets
`--log-driver none`, and the app gets `json-file` with one file of 10 MB at
most.

### Podman storage

With Podman, the wrapper does not use the Podman storage of the user. It
gives each `podman` command its own folders:

| Item | Folder |
|------|--------|
| Images and containers | `~/.local/share/hc-sandbox/graph` |
| Volumes | `~/.local/share/hc-sandbox/volumes` |
| Networks | `~/.local/share/hc-sandbox/networks` |
| Run state, runtime folder | `/run/user/<uid>/hc-sandbox`, or `hc-sandbox-<uid>` in the real path of `/tmp` |

rx-sandbox uses `/run/user/<uid>` only when it is a mount point of the user with mode 0700, as systemd-logind makes
it. A plain folder there is lost on a restart, so rx-sandbox uses the `/tmp` folder. `TMPDIR` does not change it.

If `graph/db.sql` stores another run root, that run root wins. If it stores a graph root or volume path that differs
from the one rx-sandbox passes, a run root that rx-sandbox cannot use, or a `db.sql` that sqlite cannot read, the error names the database and the
repair: `mv <graph> <graph>.bak-<date>`.

So a plain `podman ps -a`, `podman images`, `podman network ls`, or
`podman volume ls` shows nothing from the sandbox. Live services do not see
the sandbox. To see the sandbox, use `rx-sandbox ls`.

Docker has one store for each daemon. So `docker ps -a` and the other
`docker` lists show the sandbox objects. Each object has the `hc-sandbox`
label and an `hcsb-` name.

### The worktree

The worktree must be a folder at least two levels under
`~/Work/.worktrees`.
The wrapper finds the home folder in the user database,
not in `HOME`. It opens the worktree one time, and checks the real path of
that open folder. Later steps use only this open folder. It reads the config
file and the Containerfile without following links. It creates `.rx-sandbox`,
`out`, and `.gitignore` without following links. It replaces a screenshot
file and does not write through an old link.

## Residual risks

- `build` stops unless the engine has a user namespace and a seccomp
  filter. Podman must run rootless. Docker must run rootless or with
  `userns-remap`. If the engine does not answer, `build` stops. A Docker
  daemon that runs as root with no remap gives the builder `SYS_ADMIN` as
  host root, so `build` refuses it. The other commands only print a warning.
- Docker has one more accepted case. The daemon can run in a user namespace
  that the engine does not report, for example inside a Sysbox container.
  The wrapper accepts this daemon only if all of these are true:
  - The daemon address is a local `unix://` socket.
  - `SO_PEERCRED` on a connection to the socket gives a process ID that is
    not zero.
  - In `/proc/<pid>/uid_map` of that process, UID 0 maps to a UID that is
    not 0.
  - The name that the daemon reports in `docker info` is the host name of
    this machine. A local proxy that forwards to a remote daemon gets the
    name of the remote daemon, so it fails this check.

  For a TCP address, an SSH address, a process ID of zero, a map that the
  wrapper cannot read, or a name that is empty, different, or not readable,
  `build` keeps the refusal. The seccomp check applies in each case.
- The Docker namespace check guards against a wrong configuration. It does
  not guard against a hostile local user. A remote daemon with the same host
  name passes it. A process that can listen on the socket path can also
  pass the checks.
- The engine check reads what the engine reports. The engine can report
  seccomp support and still run a container with no filter. So the builder
  also reads `/proc/self/status` before it builds. If it has no active
  seccomp filter, the build stops. Each `RUN` step inherits this filter.
- The checks read the UID map only for the Docker daemon behind a local
  socket. They do not measure the UID map of a container. They do not judge
  the seccomp profile. The engine default profile applies. A profile made for
  `SYS_ADMIN` permits more calls than a profile for a plain step.
- With Docker, any user of the daemon can see, stop, or change the sandbox
  containers.
- With Docker and `up --publish`, the run step has a normal bridge network
  and one egress lock, `run.nft`. Without `--publish`, the network is
  internal and `run.nft` is the second lock. The holder container has no
  filter between its start and the load of the rules. It only waits, and
  the app and the browser start after the load.

- The build step can send data to any public address. A build can leak the
  worktree contents.
- With Podman, DNS in the build step uses the host resolver. A build can
  resolve tailnet names. It cannot connect to them. With Docker, DNS goes to
  `9.9.9.9`, so that resolver sees each name that a build looks up. If the
  user sets `dns` to a private address, a build can look up internal names
  but cannot connect to them. The resolver of the user sees each name.
- The app can write to the cache volume. Each worktree has its own cache
  volume and layer store.
- The builder has `SYS_ADMIN` and `SYS_CHROOT` in the user namespace of the
  engine. With rootless Podman, this is the user namespace of the user who
  runs it. The separate sandbox store separates data, not namespaces.
  `buildah` needs `SYS_ADMIN` for its mounts. Without it, `buildah` tries to
  make its own user namespace and cannot write the ID map.
  `buildah --isolation chroot` needs `SYS_CHROOT` for each `RUN` step. The
  `RUN` steps get neither capability in the builder namespace. A step can
  make a nested user namespace if seccomp allows it. Capabilities in that
  namespace give no power in the builder namespace. The builder does not
  get `MKNOD`.
- The builder has no registry credentials. A private base image does not
  work.
- Chromium runs with `--no-sandbox`. The container is its sandbox.
- The build gets a copy of the whole worktree, apart from `.rx-sandbox` and `.hc-sandbox`.
  Do not keep secrets in the worktree.
- A real data set needs a decision from the user. The sandbox has no way to
  mount data from outside the worktree.

## Tests

Run the unit tests:

```sh
bin/test-rx-sandbox
```

Run the end-to-end and escape tests. They need the engine and the internet.
The tests also accept `HC_SANDBOX_E2E` when `RX_SANDBOX_E2E` is absent.
They make temporary worktrees in `~/Work/.worktrees/rx-sandbox-test`:

```sh
RX_SANDBOX_E2E=1 bin/test-rx-sandbox
RX_SANDBOX_E2E=1 RX_SANDBOX_ENGINE=docker bin/test-rx-sandbox
```

The escape tests start a listener on `127.0.0.1` only. Nothing binds
`0.0.0.0` or a LAN or tailnet address. The tests do not connect to live
services. The tests check that the build, also with `RUN --network=host`, and
the app cannot reach the listener through `127.0.0.1`, `169.254.1.2`, or
`10.0.2.2`, or reach the tailnet. For the other host addresses, a test loads
the egress filter in a container with no network and checks that the filter
holds each host address and IPv6 prefix. They also
check that the app cannot reach the internet, read the home folder, find an
engine socket, read the host environment, or write to the worktree. They check
that a published port binds to `127.0.0.1` only. With Podman, while the
sandbox runs, they check that the plain `podman` commands of the user show
nothing from it.

The Docker path had a partial test only. The `docker` command ran against a
rootless Podman API socket in the sandbox store. The build step passed. The
run step failed in this setup, because the Podman DNS helper did not start
in the sandbox runtime folder. A real Docker daemon has no such helper. Unit
tests cover the Docker run step. An escape test loads `run.nft` in a
container on the default network of the engine. It checks that the container
reaches the internet before the rules load, and only its own address after.
