#!/usr/bin/perl
# Schreibt die Release-Notizen für eine Version aus GoldFlip/Changelog.lua (dieselben Texte wie im
# Spiel hinter dem Knopf "Neu"). WowUp zeigt sie beim Update an.
# Aufruf: perl release_notes.pl <Changelog.lua> <Version>
use strict;
use utf8;
use warnings;

my ($file, $version) = @ARGV;
die "Aufruf: release_notes.pl <Changelog.lua> <Version>\n" unless $file && $version;
open my $fh, '<:encoding(UTF-8)', $file or die "$file: $!\n";
my $src = do { local $/; <$fh> };
close $fh;
binmode STDOUT, ':encoding(UTF-8)';

# Block { version = "X", items = { ... } } suchen
my $start = index($src, "version = \"$version\"");
die "Version $version steht nicht in $file\n" if $start < 0;
my $open = index($src, "items = {", $start);
die "Keine items für $version\n" if $open < 0;
my $pos = $open + length("items = {");
my ($depth, @items, $cur) = (1);
$cur = '';
while ($depth > 0 && $pos < length($src)) {
    my $c = substr($src, $pos, 1);
    if ($c eq '"') {
        my $end = $pos + 1;
        my $s = '';
        while ($end < length($src)) {
            my $d = substr($src, $end, 1);
            if ($d eq '\\') { $s .= substr($src, $end + 1, 1); $end += 2; next; }
            last if $d eq '"';
            $s .= $d; $end++;
        }
        $cur .= $s;
        $pos = $end + 1;
        next;
    }
    if ($c eq '-' && substr($src, $pos, 2) eq '--') { # Kommentar bis Zeilenende
        my $nl = index($src, "\n", $pos);
        $pos = $nl < 0 ? length($src) : $nl;
        next;
    }
    if ($c eq '{') { $depth++ }
    elsif ($c eq '}') { $depth--; }
    elsif ($c eq ',' && $depth == 1) { push @items, $cur if length $cur; $cur = ''; }
    $pos++;
}
push @items, $cur if length $cur;
die "Keine Einträge für $version gefunden\n" unless @items;

print "## Neu in GoldFlip $version\n\n";
print "- $_\n" for @items;
print "\nInstallation und Updates über WowUp (Install from URL mit der Repo-Adresse).\n";
