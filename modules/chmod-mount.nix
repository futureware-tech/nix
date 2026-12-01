/*
  Owner, group and mode for mounted filesystem roots.

  `fileSystems.<mountpoint>.rootMode`, `rootOwner` and `rootGroup` declare
  the owner and mode of the mounted filesystem's root directory — while
  mounted, that is what stat of the mountpoint shows. Enforcement is
  non-recursive: files and directories inside keep their own modes. This is
  the node services touch first, before their own paths exist below it.

  Enforcement is a oneshot unit per mount, `RequiresMountsFor` the mount
  unit itself. That ordering matters and is the reason this is not a tmpfiles
  rule: a tmpfiles rule cannot depend on a mount, and mounts carrying the
  `nofail` option have no ordering edge against local-fs.target (that is the
  point of nofail: a missing device must not stop boot). tmpfiles therefore
  races such mounts at boot and usually wins, chmodding a shadow directory
  the mount later hides, or no-opping entirely; rules only reach the real
  filesystem at activation time, against whatever is mounted at that moment.
  Either way the result differs per boot. With RequiresMountsFor the chmod
  cannot run before the mount is up, and a dead or missing mount fails the
  dependency loudly rather than touching the unmounted directory.

  Defaults are null/unchanged, so mounting without declaring anything keeps
  existing behavior. A filesystem mounted by other means than `fileSystems`
  (e.g. inside another service's namespace) is out of scope by design.
*/
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) types mkOption;

  # systemd's mount-unit escaping of a path (same as `systemd-escape -p`):
  # drop the leading slash, slashes become dashes, original dashes become
  # \x2d to stay unambiguous. /mnt/tank/NVR -> mnt-tank-NVR, so the generated
  # unit is chmod-mount-mnt-tank-NVR next to mnt-tank-NVR.mount.
  escapePath =
    path:
    builtins.replaceStrings
      [
        "/"
        "-"
      ]
      [
        "-"
        "\\x2d"
      ]
      (lib.removePrefix "/" path);

  mountsWithRootMode = lib.filterAttrs (_: fs: fs.rootMode != null) config.fileSystems;
in
{
  options.fileSystems = mkOption {
    type =
      with types;
      attrsOf (submodule {
        options = {
          rootMode = mkOption {
            type = types.nullOr types.str;
            default = null;
            example = "2770";
            description = ''
              Mode for the root directory of the mounted filesystem (what
              stat of the mountpoint reports while it is mounted). The chmod
              is non-recursive: entries inside the filesystem keep their own
              modes. null leaves the mode alone.
            '';
          };
          rootOwner = mkOption {
            type = types.str;
            default = "root";
            description = "Owner of the mounted filesystem's root directory.";
          };
          rootGroup = mkOption {
            type = types.str;
            default = "root";
            description = "Group of the mounted filesystem's root directory.";
          };
        };
      });
  };

  config.systemd.services = lib.mapAttrs' (
    m: fs:
    lib.nameValuePair "chmod-mount-${escapePath m}" {
      description = "Set owner and mode of ${m}";
      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      unitConfig.RequiresMountsFor = m;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = [
          "${pkgs.coreutils}/bin/chown -c ${fs.rootOwner}:${fs.rootGroup} ${lib.escapeShellArg m}"
          "${pkgs.coreutils}/bin/chmod -c ${fs.rootMode} ${lib.escapeShellArg m}"
        ];
      };
    }
  ) mountsWithRootMode;
}
