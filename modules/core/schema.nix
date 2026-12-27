{ den, ... }:
{
  den.schema = {
    host =
      { lib, ... }:
      {
        options = {
          secretsFile = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Host-specific SOPS file consumed by aspects.";
          };

          domain = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = "bhunter.tech";
            description = "Primary public domain used by public services.";
          };
        };
      };

    user =
      { lib, ... }:
      {
        options = {
          authorizedKeys = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "SSH public keys added to authorized_keys for this user.";
          };
          email = lib.mkOption {
            type = lib.types.str;
            default = "bhunter@localhost";
            description = "Primary email address used by Git.";
          };
          fullName = lib.mkOption {
            type = lib.types.str;
            default = "Bhunter";
            description = "Account display name.";
          };
          gitName = lib.mkOption {
            type = lib.types.str;
            default = "Bhunter";
            description = "Author name used by Git.";
          };
          signingKey = lib.mkOption {
            type = lib.types.str;
            default = ".ssh/id_ed25519.pub";
            description = "SSH public key path used for Git commit signing (relative to home or absolute; ~ is not reliably expanded for SSH signing).";
          };
          signingPublicKey = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "SSH public key material used for Git commit signing.";
          };
          uid = lib.mkOption {
            type = lib.types.ints.positive;
            description = "Stable numeric UID used by system and runtime paths.";
          };
        };
      };
  };
}
