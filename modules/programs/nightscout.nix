{ ... }:
{
  # Nightscout stores glucose readings from the LinX CGM and serves them
  # back through its HTTP API, so past days can be read and graphed later.
  # This is for keeping history, so nothing here has to be real time.
  #
  # Nightscout and its MongoDB database run as containers from the pinned
  # official images. The native NixOS packaging of Nightscout is an old
  # example that no longer builds, and the container images are the
  # supported way to run the current release.
  #
  # Nightscout is published on 127.0.0.1 only. The LinX app does not
  # upload from the phone: it hands the address and secret to MicroTech's
  # cloud, and those servers do the uploading. Tailscale Funnel therefore
  # gives Nightscout a public HTTPS address, because a private tailnet
  # address is unreachable for them.
  flake.nixosModules.nightscout =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      stateDir = "/var/lib/nightscout";
      secretFile = "${stateDir}/api-secret";
      # Podman keeps its own copy of the secret so it can mount it into the
      # container owned by the unprivileged user Nightscout runs as. The
      # copy stays root-only on the host.
      podmanSecretName = "nightscout-api-secret";
      networkName = "nightscout";
      mongoContainer = "nightscout-mongo";
      nightscoutContainer = "nightscout";

      # Creates the API secret once and keeps it. Later starts reuse the
      # same file, so the uploader and any reader keep working. The secret is
      # 48 hex characters, which meets Nightscout's minimum of 12 letters
      # and digits and avoids special characters that uploaders mishandle.
      prepare = pkgs.writeShellApplication {
        name = "nightscout-prepare";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.podman
        ];
        text = ''
          install -d -m 0700 -o root -g root ${stateDir}
          # The MongoDB image runs as uid 999 inside the container, and a
          # rootful container sees the same numeric ids on the host.
          install -d -m 0700 -o 999 -g 999 ${stateDir}/mongo

          if [ ! -s ${secretFile} ]; then
            umask 077
            tmp=$(mktemp ${secretFile}.XXXXXX)
            od -An -tx1 -N 24 /dev/urandom | tr -d ' \n' > "$tmp"
            printf '\n' >> "$tmp"
            chmod 0600 "$tmp"
            mv "$tmp" ${secretFile}
          fi
          chown root:root ${secretFile}
          chmod 0600 ${secretFile}

          if ! podman secret inspect ${podmanSecretName} >/dev/null 2>&1; then
            podman secret create ${podmanSecretName} ${secretFile} >/dev/null
          fi

          # A user-defined network lets the two containers reach each other
          # by container name. Podman's default network has name lookup off.
          if ! podman network exists ${networkName}; then
            podman network create ${networkName} >/dev/null
          fi
        '';
      };
    in
    {
      virtualisation.oci-containers = {
        # Podman is the default container backend for this system's
        # state version, and it needs no background daemon.
        backend = "podman";

        containers.${mongoContainer} = {
          image = "docker.io/library/mongo:6.0.28@sha256:8b6d8f5bbedb25cb73517b65cf99f13aeb75ad5b157a56c479287a840bbad3ac";
          networks = [ networkName ];
          volumes = [ "${stateDir}/mongo:/data/db" ];
          # Docker's default of 1024 open files is too low for MongoDB.
          # The cache is capped because this laptop has 8 GiB of RAM and
          # Nightscout's database stays small.
          extraOptions = [
            "--ulimit"
            "nofile=64000:64000"
          ];
          cmd = [
            "--wiredTigerCacheSizeGB"
            "0.25"
          ];
          # No port is published: only the Nightscout container on the
          # private network talks to MongoDB.
        };

        containers.${nightscoutContainer} = {
          image = "docker.io/nightscout/cgm-remote-monitor:15.0.9@sha256:28ec928271a293745724f934df2ed9f2cddaf66442de734c2780662171b611a2";
          dependsOn = [ mongoContainer ];
          networks = [ networkName ];
          # Only local processes, including Tailscale Funnel, can connect
          # directly to Nightscout.
          #
          # Once Tailscale is signed in, enable HTTPS certificates for the
          # tailnet, then run:
          #   sudo tailscale funnel --bg --https=443 http://127.0.0.1:1337
          # The first run prints a link for allowing Funnel on the tailnet.
          # Tailscale saves that setting across restarts and its daemon
          # handles the HTTPS connections itself, so no firewall port or
          # router forwarding is needed. Keeping these steps manual lets
          # the system activate before the first sign-in or before HTTPS
          # certificates are enabled.
          ports = [ "127.0.0.1:1337:1337" ];
          extraOptions = [
            "--secret=${podmanSecretName},target=nightscout_api_secret,uid=1000,gid=1000,mode=0400"
          ];
          environment = {
            NODE_ENV = "production";
            TZ = config.time.timeZone;
            # Tailscale terminates HTTPS and forwards plain HTTP to this
            # loopback port, so Nightscout itself must accept HTTP.
            INSECURE_USE_HTTP = "true";
            NIGHTSCOUT_HOSTNAME = "0.0.0.0";
            MONGO_CONNECTION = "mongodb://${mongoContainer}:27017/nightscout";
            # The secret is read from the mounted file, never from the
            # Nix store or an environment variable in this configuration.
            API_SECRET_FILE = "/run/secrets/nightscout_api_secret";
            DISPLAY_UNITS = "mg/dl";
            # "denied" is the value Nightscout accepts for requiring a
            # token or the API secret on every read. Keep it, because
            # Funnel makes the site reachable from the internet.
            AUTH_DEFAULT_ROLES = "denied";
          };
        };
      };

      systemd.services.nightscout-prepare = {
        description = "Prepare Nightscout secret, data directory, and container network";
        wantedBy = [ "multi-user.target" ];
        before = [
          "podman-${mongoContainer}.service"
          "podman-${nightscoutContainer}.service"
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = lib.getExe prepare;
          UMask = "0077";
        };
      };

      systemd.services."podman-${mongoContainer}" = {
        after = [ "nightscout-prepare.service" ];
        requires = [ "nightscout-prepare.service" ];
      };

      systemd.services."podman-${nightscoutContainer}" = {
        after = [ "nightscout-prepare.service" ];
        requires = [ "nightscout-prepare.service" ];
      };
    };
}
