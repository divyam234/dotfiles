# Batch Kconfig generation for phone kernels. Keep buildLinux's normal
# derivations, toolchain, patch handling and structured configuration.
{
  lib,
  stdenv,
  buildLinux,
}:
args:
let
  # Nixpkgs' interactive generator can ask about a child before its
  # tristate parent has been enabled. Merge all requested values first,
  # let Kconfig resolve dependencies, then check the resulting config.
  batchGenerator = builtins.toFile "generate-kconfig.pl" ''
    use strict;
    use warnings;

    my $root = $ENV{BUILD_ROOT};
    my $config = "$root/.config";
    my (%wanted, %optional);
    open my $answers, '<', $ENV{KERNEL_CONFIG} or die $!;
    while (<$answers>) {
        chomp;
        next if /^\s*(?:#.*)?$/;
        /^\s*(\w+)(\?)?(?:\s+(.*?))?\s*$/ or die "Invalid setting: $_";
        my ($name, $opt, $value) = ($1, $2, $3 // "");
        $optional{$name} = defined $opt;
        if ($value !~ /^(?:[ymn]|-?\d+|0x[\da-fA-F]+|".*")$/) {
            $value =~ s/([\\"])/\\$1/g;
            $value = qq("$value");
        }
        $wanted{$name} = $value;
    }
    close $answers;

    open my $base, '<', $config or die $!;
    my @base = <$base>;
    close $base;
    open my $out, '>', $config or die $!;
    for (@base) {
        next if /^(?:# )?CONFIG_(\w+)(?:=| is not set)/ && exists $wanted{$1};
        print $out $_;
    }
    for my $name (sort keys %wanted) {
        my $value = $wanted{$name};
        print $out $value eq "n" ? "# CONFIG_$name is not set\n" : "CONFIG_$name=$value\n";
    }
    close $out or die $!;

    system("make -C $ENV{SRC} O=$root olddefconfig SHELL=bash ARCH=$ENV{ARCH} CROSS_COMPILE=$ENV{CROSS_COMPILE} $ENV{MAKE_FLAGS}") == 0
        or die "olddefconfig failed";

    open my $resolved, '<', $config or die $!;
    my %actual;
    while (<$resolved>) {
        chomp;
        $actual{$1} = $2 if /^CONFIG_(\w+)=(.*)$/;
        $actual{$1} = "n" if /^# CONFIG_(\w+) is not set$/;
    }
    close $resolved;
    my $failed = 0;
    for my $name (sort keys %wanted) {
        my $got = $actual{$name} // "(absent)";
        next if $got eq $wanted{$name};
        # A hidden tristate with unmet dependencies is effectively disabled.
        next if $got eq "(absent)" && $wanted{$name} eq "n";
        my $optional = $optional{$name} || ($ENV{ignoreConfigErrors} // "") eq "1";
        warn(($optional ? "warning" : "error") . ": $name wanted $wanted{$name}, got $got\n");
        $failed = 1 unless $optional;
    }
    exit $failed;
  '';
  configStdenv = stdenv // {
    mkDerivation = lib.extendMkDerivation {
      constructDrv = stdenv.mkDerivation;
      extendDrvArgs =
        _: attrs:
        lib.optionalAttrs ((attrs.pname or "") == "linux-config") {
          generateConfig = batchGenerator;
        };
    };
  };
in
buildLinux (
  args
  // {
    # Enable only the structured settings and their Kconfig dependencies.
    defconfig = "allnoconfig";
    enableCommonConfig = false;
    autoModules = false;
    ignoreConfigErrors = false;
    stdenv = configStdenv;
  }
)
