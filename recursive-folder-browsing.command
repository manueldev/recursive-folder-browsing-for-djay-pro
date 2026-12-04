#!/bin/bash
set -e
BASE="$HOME/Library/Application Support/DJAY Virtual"
AGENT="$HOME/Library/LaunchAgents/com.djay.virtual.plist"
LABEL="gui/$(id -u)/com.djay.virtual"
if [ "${1:-}" = '--uninstall' ]; then
  /usr/bin/perl - "$BASE" "$AGENT" "$LABEL" 3<&0 <<'UNINSTALL'
use strict; use warnings;
use Cwd qw(abs_path);
use File::Find;
use Fcntl qw(:flock);
use JSON::PP;
my ($base,$agent,$label)=@ARGV;
my $config="$base/config.json";
die "No supported installation found (missing configuration). Nothing removed.\n"
    unless -f $config && !-l $config && !-l $base;
open my $cfg,'<',$config or die $!;
my $c=decode_json(do {local $/; <$cfg>}); close $cfg;
my ($src,$dst)=@$c{qw(source destination)};
die "Unsafe configuration. Nothing removed.\n" unless
    defined $src && defined $dst && $src =~ m{^/} && $dst =~ m{^/} &&
    $src ne '/' && $dst ne '/' && $src ne $dst &&
    index($dst,"$src/") != 0 && index($src,"$dst/") != 0 &&
    $dst !~ m{(?:^|/)\.\.?(/|$)} && $dst !~ m{/$};
my $marker="$dst/.djay-virtual-managed";
sub validate_destination {
    die "Unsafe destination: $dst\n" if -l $dst;
    return 0 unless -e $dst;
    die "Unsafe destination: $dst\n" unless -d $dst && abs_path($dst) eq $dst;
    die "Missing ownership marker: $marker\n" unless -f $marker && !-l $marker;
    open my $m,'<',$marker or die $!;
    my $owner=do {local $/; <$m>}; close $m;
    die "Ownership mismatch. Nothing removed from destination.\n" unless $owner eq $src;
    return 1;
}
validate_destination();
print "Uninstall Recursive Folder Browsing for djay Pro?\n";
print "Source (will not be modified): $src\nVirtual destination: $dst\n";
print "The launch agent, generated links and empty folders will be removed.\n";
print "Regular files and unrelated links will be preserved. Continue? [y/N]: ";
$|=1;
open my $input, "<&=3" or die "Cannot read confirmation: $!\n";
my $answer=<$input>; close $input;
if (!defined $answer || $answer !~ /^y(?:es)?\s*$/i) { print "Cancelled.\n"; exit 0; }
# Stop scheduling before taking the same lock used by synchronization.
system('/bin/launchctl','bootout',$label);
if (system('/bin/launchctl','print',$label)==0) {
    die "Launch agent is still loaded. Uninstall aborted.\n";
}
if (-e $agent || -l $agent) { unlink $agent or die "Cannot remove launch agent: $!\n"; }
open my $lock,'>>',"$base/lock" or die $!;
flock($lock,LOCK_EX|LOCK_NB) or die "Synchronization still running. Run uninstall again.\n";
my $removed=0;
if (validate_destination()) {
    my (@links,@dirs,@errors);
    { local $SIG{__WARN__}=sub {push @errors,@_};
      find({no_chdir=>1,wanted=>sub {
          my $p=$File::Find::name;
          if (-l $p) { my $t=readlink $p; push @links,$p if defined $t && index($t,"$src/")==0; }
          elsif (-d $p) { push @dirs,$p; }
      }},$dst);
    }
    die "Incomplete destination scan: @errors\n" if @errors;
    for my $p (@links) {
        next unless -l $p;
        my $t=readlink $p;
        next unless defined $t && index($t,"$src/")==0;
        unlink $p or die "Cannot remove link $p: $!\n"; $removed++;
    }
    for my $p (sort {length($b)<=>length($a)} @dirs) {
        next if $p eq $dst || -l $p; rmdir $p;
    }
    opendir my $dh,$dst or die $!;
    my @remaining=grep {$_ ne '.' && $_ ne '..' && $_ ne '.djay-virtual-managed'} readdir $dh;
    closedir $dh;
    if (@remaining) { print "Destination retained because it contains other items: $dst\n"; }
    else { unlink $marker or die $!; rmdir $dst or die "Cannot remove empty destination: $!\n"; }
}
for my $name (qw(sync.pl config.json lock)) {
    my $p="$base/$name";
    if (-e $p || -l $p) { unlink $p or die "Cannot remove $p: $!\n"; }
}
close $lock;
rmdir $base;
print "Uninstallation complete. Links removed: $removed. Original music unchanged.\n";
UNINSTALL
  exit 0
fi
if [ "${1:-}" = '--stop' ]; then
  launchctl bootout "$LABEL" 2>/dev/null || true
  rm -f "$AGENT"
  echo 'Automatic synchronization disabled.'; exit 0
fi
if [ "${1:-}" = '--sync' ]; then exec /usr/bin/perl "$BASE/sync.pl"; fi
[ -x /usr/bin/perl ] || { echo 'System Perl is required.'; exit 1; }
printf 'Source music folder [%s]: ' "$HOME/Music"
IFS= read -r SOURCE
SOURCE=${SOURCE:-$HOME/Music}
SOURCE=${SOURCE/#\~/$HOME}
[ -d "$SOURCE" ] || { echo 'Folder does not exist. Enter the path without quotes.'; exit 1; }
SOURCE=$(cd "$SOURCE" && pwd -P)
printf 'Destination [%s]: ' "$HOME/DJAY_VIRTUAL"
IFS= read -r DEST
DEST=${DEST:-$HOME/DJAY_VIRTUAL}
DEST=${DEST/#\~/$HOME}
mkdir -p "$BASE" "$HOME/Library/LaunchAgents"
launchctl bootout "$LABEL" 2>/dev/null || true
cat > "$BASE/sync.pl" <<'PERL'
use strict; use warnings;
use File::Find; use File::Basename qw(dirname basename); use File::Path qw(make_path); use Cwd qw(abs_path); use Fcntl qw(:flock); use JSON::PP;
my $base="$ENV{HOME}/Library/Application Support/DJAY Virtual";
open my $lock, '>>', "$base/lock" or die $!; flock($lock,LOCK_EX|LOCK_NB) or exit 0;
open my $cfg,'<',"$base/config.json" or die $!; my $c=decode_json(do {local $/; <$cfg>}); close $cfg;
my ($src,$dst)=@$c{qw(source destination)};
die "Source unavailable: $src\n" unless -d $src && !-l $src && abs_path($src) eq $src;
die "Unsafe destination\n" if -l $dst || !-d $dst || abs_path($dst) ne $dst;
my $marker="$dst/.djay-virtual-managed";
die "Destination is missing its ownership marker\n" unless -f $marker && !-l $marker;
open my $m,'<',$marker or die $!; my $owner=do {local $/; <$m>}; close $m; die "Destination belongs to another source\n" unless $owner eq $src;
my (@dirs,@files); my @errors;
{ local $SIG{__WARN__}=sub {push @errors,@_};
find({no_chdir=>1,wanted=>sub {my $p=$File::Find::name; return if -l $p; if(-d $p){if($p ne $src && basename($p)=~/^\./){$File::Find::prune=1;return;} die "Folder uses a reserved suffix: $p\n" if basename($p)=~/ - RECURSIVE$/i; push @dirs,$p;} elsif(-f $p && $p=~/\.(mp3|wav|flac|aif|aiff|m4a|aac|alac|ogg|opus|mp4)$/i && basename($p)!~/^\./){push @files,$p;}}},$src); }
die "Incomplete scan: @errors\n" if @errors;
my $root="$dst/".basename($src); my (%valid,%wanted,%existing,@old_dirs,@old_links);
sub safe_dir {my($p)=@_; return if $p eq $dst; safe_dir(dirname($p)); die "Unsafe path: $p\n" if -l $p; if(!-d $p){mkdir $p or die "mkdir $p: $!\n";}}
{ local $SIG{__WARN__}=sub {push @errors,@_};
find({no_chdir=>1,wanted=>sub{my $p=$File::Find::name; if(-l $p){my $t=readlink $p; push @old_links,$p; $existing{dirname($p)}{$t}=$p if defined $t;}elsif(-d $p){push @old_dirs,$p;}}},$dst); }
die "Incomplete destination scan: @errors\n" if @errors;
for my $d(sort @dirs){my $v=$root.substr($d,length($src)); for my $p($v,"$v - RECURSIVE"){safe_dir($p);$valid{$p}=1;}}
my ($new,$kept,$removed)=(0,0,0);
sub link_audio {my($f,$d)=@_;safe_dir($d);my $old=$existing{$d}{$f};if(defined $old && -l $old && readlink($old) eq $f){$wanted{$old}=1;$kept++;return;}my $n=basename($f);my($b,$e)=$n=~/^(.*)(\.[^.]+)$/;my $p="$d/$n";my $i=2;while(-e $p || -l $p){if(-l $p && readlink($p) eq $f){$wanted{$p}=1;$kept++;return;}$p="$d/$b [".$i++. "]$e";}symlink($f,$p) or die "symlink $p: $!\n";$wanted{$p}=1;$new++;}
for my $f(sort @files){my $p=dirname($f);link_audio($f,$root.substr($p,length($src)));while(1){link_audio($f,$root.substr($p,length($src)).' - RECURSIVE');last if $p eq $src;$p=dirname($p);}}
# Only remove links inside the managed destination that point to the source.
for my $p(@old_links){next if $wanted{$p} || !-l $p;my $t=readlink $p;next unless defined $t && index($t,"$src/")==0; $removed++ if unlink $p;}
for my $p(sort {length($b)<=>length($a)} @old_dirs){next if $p eq $dst || $valid{$p} || -l $p;rmdir $p;}
print scalar(localtime)." | Tracks: ".scalar(@files)." | Created: $new | Kept: $kept | Removed: $removed\n";
PERL
/usr/bin/perl -c "$BASE/sync.pl"
/usr/bin/perl - "$SOURCE" "$DEST" "$BASE" <<'PERL'
use strict;use warnings;use Cwd qw(abs_path);use File::Basename qw(dirname basename);use File::Path qw(make_path);use JSON::PP;
my($s,$d,$b)=@ARGV;die "Destination must be an absolute path\n" unless $d=~m{^/};die "Unsafe destination\n" if -l $d || $d eq "/" || basename($d) =~ /^(?:\.|\.\.)$/;my $parent=abs_path(dirname($d));die "Destination parent directory must exist\n" unless defined $parent; $d="$parent/".basename($d);$d=~s{^//}{/};die "Source and destination must be separate\n" if $s eq '/' || $d eq $s || index($d,"$s/")==0 || index($s,"$d/")==0;die "Reserved name\n" if basename($s)=~/ - RECURSIVE$/i;
my $mark="$d/.djay-virtual-managed";
if(-d $d){die "Unmanaged destination; choose another name\n" unless -f $mark && !-l $mark;open my $m,'<',$mark or die $!;my $v=do{local $/;<$m>};close $m;die "Destination associated with another source\n" unless $v eq $s;}else{mkdir $d or die $!;open my $m,'>',$mark or die $!;print $m $s;close $m;}
open my $f,'>',"$b/config.json" or die $!;print $f encode_json({source=>$s,destination=>$d});close $f;
PERL
/usr/bin/perl "$BASE/sync.pl"
cat > "$AGENT" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>com.djay.virtual</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>-c</string><string>exec /usr/bin/perl "$HOME/Library/Application Support/DJAY Virtual/sync.pl"</string></array>
<key>RunAtLoad</key><true/><key>StartInterval</key><integer>60</integer>
</dict></plist>
PLIST
launchctl bootstrap "gui/$(id -u)" "$AGENT"
open "$DEST"
echo 'Installation complete. Press Enter to close.'
read -r _ || true
